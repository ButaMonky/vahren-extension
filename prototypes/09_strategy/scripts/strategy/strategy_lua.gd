# 戦略の Lua の入れ物（#1537 段階Q2）。VM を1つ持ち、配列の小関数（lua_list_lib）・find_persons・person_get を入れる。
#   読むだけ。書き換える関数は置かない。呼び所（人材登用の一覧など）へつなぐのは段階Q3以降で、画面・CPU にはまだつながない。
#   命令数の上限は INSTRUCTION_LIMIT（一覧を回すため。章の Lua の 10000 は変えない）、本文は 64 KiB まで、メモリは 4 MiB まで。
#   同じ本文はコンパイルを覚えて使い回す（覚えるのは CACHE_LIMIT 本まで、16KiB 以下の本文だけ）。
#   乱数：core.rng は進めない。実行のたびに使い捨ての乱数を作り、種は
#   hash([core.seed_value, core.round_no, core.turn_index, 呼び所, 相手, 同じ実行の中で何回目か]) にする。
#   同じ手番・呼び所・相手なら何度動かしても同じ結果。
extends RefCounted

const Lib := preload("res://scripts/lua_list_lib.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

const INSTRUCTION_LIMIT := 100000
const SOURCE_LIMIT := 65536
const MEMORY_LIMIT := 4 * 1024 * 1024
const CACHE_LIMIT := 64

const DRIVER := r"""
local lib_source, sort_order, rand_index, query_filter, query_sort, query_get, warn, list_get = ...
local type, next, error, pcall, load, setmetatable = type, next, error, pcall, load, setmetatable
local sethook = debug.sethook
local RESULT_LIMIT, CACHE_LIMIT, CACHE_SOURCE_LIMIT = 4096, 64, 16384
local api = {}
for _, name in ipairs({"ipairs", "pairs", "next", "type", "tostring", "tonumber"}) do api[name] = _G[name] end

local lib_chunk, lib_problem = load(lib_source, "@lua_list_lib", "t")
if not lib_chunk then error(lib_problem) end
lib_chunk(api, sort_order, rand_index)

function api.find_persons(spec)
    if type(spec) ~= "table" then error("find_persons には表 {...} を渡してください", 2) end
    local where, sort, limit = spec.where, spec.sort, spec.limit
    local plain = {}
    for k, v in next, spec do
        if k ~= "where" and k ~= "sort" and k ~= "limit" then plain[k] = v end
    end
    local ids = query_filter(plain)
    if type(ids) ~= "table" then error(ids, 2) end
    local n = #ids
    if where ~= nil then
        if type(where) ~= "function" then error("find_persons の where は関数で指定してください", 2) end
        local kept, m = {}, 0
        for i = 1, n do
            local id = ids[i]
            if where(id) then
                m = m + 1
                kept[m] = id
            end
        end
        ids, n = kept, m
    end
    if sort ~= nil and n > 0 then
        if type(sort) == "string" then
            ids = query_sort(ids, sort)
            if type(ids) ~= "table" then error(ids, 2) end
        elseif type(sort) == "function" then
            local keys = {}
            for i = 1, n do keys[i] = sort(ids[i]) end
            local ranks = sort_order(keys, false)
            if type(ranks) ~= "table" then error(ranks, 2) end
            if ranks[n] == nil or ranks[n + 1] ~= nil then
                error("find_persons の sort の関数は数か文字を返してください", 2)
            end
            local sorted = {}
            for i = 1, n do sorted[i] = ids[ranks[i]] end
            ids = sorted
        else
            error("find_persons の sort は文字か関数で指定してください", 2)
        end
    elseif sort ~= nil then
        -- 0件でも sort の値の違いは誤りにする
        if type(sort) == "string" then
            local checked = query_sort(ids, sort)
            if type(checked) ~= "table" then error(checked, 2) end
        elseif type(sort) ~= "function" then
            error("find_persons の sort は文字か関数で指定してください", 2)
        end
    end
    if limit ~= nil then
        if type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > RESULT_LIMIT then
            error("find_persons の limit は1〜4096の整数で指定してください", 2)
        end
        if limit < n then
            local head = {}
            for i = 1, limit do head[i] = ids[i] end
            ids, n = head, limit
        end
    end
    if n > RESULT_LIMIT then
        warn("find_persons の結果が4096件を越えたので、先頭の4096件だけにしました。")
        local head = {}
        for i = 1, RESULT_LIMIT do head[i] = ids[i] end
        ids = head
    end
    return ids
end

function api.person_get(id, key)
    if type(id) ~= "string" then error("person_get の id は人材 ID（文字）で指定してください", 2) end
    local r = query_get(id, key)
    if r[1] ~= "ok" then error(r[2], 2) end
    return r[2]
end

-- 一覧の決まり（段階Q3）の呼び所の関数。呼び所に当てはまらないものは nil。
function api.list_candidates() return list_get("candidates") end
function api.list_base() return list_get("base") end
function api.list_faction() return list_get("faction") end
function api.list_person() return list_get("person") end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("戦略のLuaでは大域変数を変更できません", 2) end,
    __metatable = false
})

local compiled, compiled_count = {}, 0
-- 返す値は値だけ（表は入れ子の値だけ）。関数などは誤り。
local function plain(v, depth)
    local t = type(v)
    if t == "nil" or t == "boolean" or t == "number" or t == "string" then return v end
    if t ~= "table" or depth > 8 then error("返せない値です（数・文字・真偽・表だけ返せます）") end
    local out = {}
    for k, x in next, v do out[k] = plain(x, depth + 1) end
    return out
end

function check_strategy_syntax(source)
    local chunk, problem = load(source, "@戦略のLua", "t", environment)
    if not chunk then return tostring(problem) end
    return ""
end

function evaluate_strategy(source, limit)
    local chunk = compiled[source]
    if not chunk then
        local problem
        chunk, problem = load(source, "@戦略のLua", "t", environment)
        if not chunk then return {error = tostring(problem)} end
        -- 覚えるのは短い本文だけ（64本×16KiB＝1MiB でメモリ上限4MiBに収める）
        if #source <= CACHE_SOURCE_LIMIT then
            if compiled_count >= CACHE_LIMIT then compiled, compiled_count = {}, 0 end
            compiled[source] = chunk
            compiled_count = compiled_count + 1
        end
    end
    sethook(function() error("戦略のLuaの命令数が多すぎます") end, "", limit)
    local ok, result = pcall(chunk)
    sethook()
    if not ok then return {error = tostring(result)} end
    local good, value = pcall(plain, result, 0)
    if not good then return {error = tostring(value)} end
    return {value = value}
end
"""

# 4 つの Lua 関数が使う、今の実行の状態。
var _vm
var _persons: Array = []
var _by_id := {}
var _context := {}
var _seed_parts: Array = []
var _draws := 0
var _warned := {}
var _list := {}     # 呼び所の値（candidates・base・faction・person）。extra["list"] から入る
# この実行で出た警告（同じ文は1回だけ）。run のたびに空にする。
var warnings: Array[String] = []


func run(core: Variant, source: String, place: String, subject: String, extra: Dictionary = {}) -> Variant:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return {"error": "Lua 本文の上限は64 KiBです。"}
	var started := _start()
	if started != "":
		return {"error": started}
	_persons = []
	_by_id = {}
	var leaders := {}
	for f: Dictionary in core.factions:
		var leader := String(f.get("leader_person", ""))
		if not leader.is_empty():
			leaders[leader] = true
	for id: String in core.person_order:
		var p: Dictionary = core.persons[id]
		_persons.append(p)
		_by_id[id] = p
	_context = {"in_battle": extra.get("in_battle", {}), "leaders": leaders,
		"max_troops": Callable(core, "max_troops"), "round": int(core.round_no)}
	_seed_parts = [int(core.seed_value), int(core.round_no), int(core.turn_index), place, subject]
	_draws = 0
	_warned = {}
	_list = extra.get("list", {})
	warnings = []
	var result: Variant = _vm.call_function("evaluate_strategy", [source, INSTRUCTION_LIMIT])
	_persons = []
	_by_id = {}
	if not result is Dictionary:
		return {"error": _problem(result)}
	if result.has("error"):
		return {"error": String(result["error"])}
	return _plain(result.get("value"))


func _start() -> String:
	if _vm != null:
		return ""
	if not ClassDB.class_exists("LuaAPI"):
		return "Lua を起動できません。"
	var vm: Object = ClassDB.instantiate("LuaAPI")
	vm.memory_limit = MEMORY_LIMIT
	vm.bind_libraries(["base", "debug"])
	var loaded: Variant = vm.do_string(DRIVER, [Lib.SOURCE, Callable(Lib, "sort_order"), Callable(self, "_rand_index"),
		Callable(self, "_query_filter"), Callable(self, "_query_sort"), Callable(self, "_query_get"), Callable(self, "_warn"), Callable(self, "_list_get")])
	if not vm.function_exists("evaluate_strategy"):
		return _problem(loaded)
	_vm = vm
	return ""


# 文法の誤りだけを調べる（走らせない）。Lua を起動できないときは調べられないので "" を返す。
func syntax_problem(source: String) -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua 本文の上限は64 KiBです。"
	if _start() != "":
		return ""
	return String(_vm.call_function("check_strategy_syntax", [source]))


func _list_get(name: String) -> Variant:
	var v: Variant = _list.get(name)
	return v.duplicate() if v is Array else v


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "戦略のLuaを実行できませんでした。"


# Lua の表（番号の辞書）は配列に、そのほかの辞書は中まで直す。整数の値の小数（Lua の数）は整数にする。
# 空の表は Lua では配列と辞書の区別がつかないので、空の配列で返る。
static func _plain(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
		return int(value)
	if value is Array:
		var items: Array = []
		for v: Variant in value:
			items.append(_plain(v))
		return items
	if value is Dictionary:
		var list: Variant = PersonQuery.as_list(value)
		if list != null:
			var out: Array = []
			for v: Variant in list:
				out.append(_plain(v))
			return out
		var table := {}
		for k: Variant in value:
			table[k] = _plain(value[k])
		return table
	return value


func _rand_index(count: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_seed_parts + [_draws])
	_draws += 1
	return rng.randi_range(0, maxi(1, count) - 1)


func _query_filter(spec: Variant) -> Variant:
	if not spec is Dictionary:
		return "find_persons には表 {...} を渡してください"
	return PersonQuery.filter(_persons, spec, _context)


func _query_sort(ids: Variant, key: Variant) -> Variant:
	var list: Variant = PersonQuery.as_list(ids)
	if list == null or not key is String:
		return "find_persons の sort の指定が正しくありません"
	return PersonQuery.sort_ids(list, key, _by_id)


func _query_get(id: Variant, key: Variant) -> Array:
	if not PersonQuery.known_field(key):
		return ["err", "person_get に知らない欄 %s があります" % str(key)]
	if not _by_id.has(id):
		return ["ok", null]
	return ["ok", PersonQuery.read(_by_id[id], key, _context)]


func _warn(message: String) -> void:
	if not _warned.has(message):
		_warned[message] = true
		warnings.append(message)
