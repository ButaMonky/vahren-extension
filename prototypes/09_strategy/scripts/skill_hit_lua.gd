# 戦闘の命中から呼ぶLua。作者には値の読み取りと、一回分の状態の要求だけを公開する。
#   成長④（#1362）：経験値の読み取りと要求。要求は Lua の中では貯めるだけで、Lua が正常に終わったあと
#   戦闘側（battle_sim）が書いた順に適用する。1回の命中で出せる要求は EXP_REQUEST_LIMIT まで。
#   成長⑤d（#1383）：select_units{...}（対象選び）・unit_*（ユニットを読む）・status_apply/remove（状態の要求）。
#   どれも刻みの外（命中時・補助の技のかけたとき）だけで動く。状態の要求は1回の実行で STATUS_REQUEST_LIMIT まで。
#   巻き戻し②（#1427）：battle_rewind(seconds)（戻す要求。この刻みの最後に1回だけ）・battle_rewind_ready()・
#   battle_rewind_left()（読むだけ）。発動条件・周期・Luaで選ぶ・ギミックの開始条件の Lua には置かない。
#   ファイル・OS の関数は置かない。置くのは値だけを扱う基本の関数（ipairs など）だけ。
extends RefCounted

const SOURCE_LIMIT := 65536
const EXP_REQUEST_LIMIT := 16
const STATUS_REQUEST_LIMIT := 64

const DRIVER := r"""
local limit = debug.sethook
local math_huge = 1 / 0
local EXP_REQUEST_LIMIT, STATUS_REQUEST_LIMIT = ...
local set_environment = debug.setupvalue
local scripts = {}
local damage, tick, requested, removing, rewind_seconds
local attacker, target, read, exp_requests, status_requests
local api = {}
-- 値だけを扱う基本の関数（ファイル・OS・pcall は置かない）。
for _, name in ipairs({"ipairs", "pairs", "next", "type", "tostring", "tonumber"}) do api[name] = _G[name] end

function api.hit_damage() return damage end
-- 物語の時計（巻き戻しても戻らない）。発動条件の Lua の battle_tick() は C++ の刻み（戻る）。
function api.battle_tick() return tick end
function api.hit_attacker() return attacker end
function api.hit_target() return target end

local function unit_number(u)
    if type(u) ~= "number" or u % 1 ~= 0 or u < 0 then
        error("ユニット番号は0以上の整数で指定してください", 3)
    end
    return u
end
local function finite(n, what)
    if type(n) ~= "number" or n ~= n or n == math_huge or n == -math_huge then
        error(what .. "は数で指定してください", 3)
    end
    return n
end
local function rate_name(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("倍率の名前は1〜64バイトの文字で指定してください", 3)
    end
    return name
end
local function reader(what)
    return function(u)
        u = unit_number(u)
        if read == nil then return nil end
        return read(what, u, "")
    end
end
for _, what in ipairs({"exp_get", "exp_total", "exp_next", "exp_need", "exp_earned", "level_get",
        "level_start", "level_max", "exp_rate_get", "is_alive", "summon_root"}) do
    api[what] = reader(what)
end
function api.exp_earned_by(u, kind)
    u = unit_number(u)
    if type(kind) ~= "string" then error("場面は文字で指定してください", 2) end
    if read == nil then return nil end
    return read("exp_earned", u, kind)
end
function api.same_side(u1, u2)
    u1, u2 = unit_number(u1), unit_number(u2)
    if read == nil then return false end
    return read("same_side", u1, u2)
end
local function request(...)
    if #exp_requests >= EXP_REQUEST_LIMIT then
        error("一度の命中で出せる経験値の要求は" .. EXP_REQUEST_LIMIT .. "までです", 3)
    end
    exp_requests[#exp_requests + 1] = {...}
end
function api.exp_add(u, n) request("add", unit_number(u), finite(n, "経験値の量")) end
function api.exp_scale(u, rate) request("scale", unit_number(u), finite(rate, "倍率")) end
function api.exp_take(from, to, n) request("take", unit_number(from), unit_number(to), finite(n, "経験値の量")) end
function api.exp_rate_set(u, name, rate, seconds)
    request("rate_set", unit_number(u), rate_name(name), finite(rate, "倍率"), finite(seconds, "秒"))
end
function api.exp_rate_clear(u, name) request("rate_clear", unit_number(u), rate_name(name)) end
local function request_status(id, remove)
    if type(id) ~= "string" or #id == 0 then
        error("効果のIDを文字で指定してください", 2)
    end
    if requested ~= nil then
        error("一度の命中で指定できる状態は一つです", 2)
    end
    requested, removing = id, remove
end
function api.apply_status(id) request_status(id, false) end

-- 巻き戻し（#1427 ②）。要求は Lua が正常に終わったあと戦闘側へ渡し、その刻みの最後に1回だけ戻す。
function api.battle_rewind(seconds)
    if type(seconds) ~= "number" or seconds ~= seconds or seconds == math_huge or seconds == -math_huge then
        error("戻す秒数は数で指定してください", 2)
    end
    seconds = seconds - seconds % 1
    if seconds < 1 then error("戻す秒数は1以上の整数で指定してください", 2) end
    if seconds > 3600 then seconds = 3600 end
    if rewind_seconds == nil then rewind_seconds = seconds end
end
local function rewind_value(what)
    return function()
        if read == nil then return 0 end
        local value = read(what, -1, "")
        if type(value) ~= "number" then return 0 end
        return value
    end
end
api.battle_rewind_ready = rewind_value("rewind_ready")
api.battle_rewind_left = rewind_value("rewind_left")
function api.remove_status(id) request_status(id, true) end

-- ユニットを読む（#1383 ⑤d）。範囲外の番号・倒れた人は nil（真偽の関数は false）。
local function unit_value(what, empty)
    return function(u)
        u = unit_number(u)
        if read == nil then return empty end
        local value = read(what, u, "")
        if value == nil then return empty end
        return value
    end
end
for _, what in ipairs({"unit_hp", "unit_max_hp", "unit_side", "unit_person", "unit_type"}) do
    api[what] = unit_value(what, nil)
end
for _, what in ipairs({"unit_alive", "unit_is_leader", "unit_is_building"}) do
    api[what] = unit_value(what, false)
end
function api.unit_pos(u)
    u = unit_number(u)
    if read == nil then return nil end
    local p = read("unit_pos", u, "")
    if type(p) ~= "table" then return nil end
    return p[1], p[2]
end
function api.unit_distance(a, b)
    a, b = unit_number(a), unit_number(b)
    if read == nil then return nil end
    return read("unit_distance", a, b)
end
function api.unit_has_status(u, id)
    u = unit_number(u)
    if type(id) ~= "string" or #id == 0 then error("状態のIDを文字で指定してください", 2) end
    if read == nil then return false end
    return read("unit_has_status", u, id) == true
end

-- 状態の要求（#1383 ⑤d）。Lua の後に、書いた順に戦闘へかける・外す。
local function request_unit_status(kind, u, id, stacks)
    if type(id) ~= "string" or #id == 0 then error("状態のIDを文字で指定してください", 3) end
    if #status_requests >= STATUS_REQUEST_LIMIT then
        error("一度に出せる状態の要求は" .. STATUS_REQUEST_LIMIT .. "件までです", 3)
    end
    status_requests[#status_requests + 1] = {kind, u, id, stacks}
end
function api.status_apply(u, id, stacks)
    u = unit_number(u)
    if stacks == nil then stacks = 1 end
    if type(stacks) ~= "number" or stacks ~= stacks or stacks % 1 ~= 0 or stacks < 1 or stacks > 16 then
        error("重ね数は1〜16の整数で指定してください", 2)
    end
    request_unit_status("apply", u, id, stacks)
end
function api.status_remove(u, id) request_unit_status("remove", unit_number(u), id, 0) end

-- 対象を選ぶ（#1383 ⑤d）。欄は技の target と同じ。基準 self は hit_attacker()。返り値はユニット番号の配列。
local SELECT_KEYS = {base = "string", base_person = "string", base_mark = "string", shape = "string",
    area = "string", side = "string", in_area = "string", with_status = "string", without_status = "string",
    pick = "string", radius = "number", angle = "number", length = "number", width = "number",
    hp_below = "number", count = "number", include_self = "boolean", skip_affected = "boolean",
    roles = "list", persons = "list", unit_types = "list"}
local function select_spec(spec)
    if type(spec) ~= "table" then error("select_units には表 {...} を渡してください", 3) end
    if spec.pick == "lua" then error("select_units では pick = \"lua\" は使えません", 3) end
    local out = {}
    for key, value in pairs(spec) do
        local kind = SELECT_KEYS[key]
        if kind == nil then error("select_units に知らない欄 " .. tostring(key) .. " があります", 3) end
        if kind == "list" then
            if type(value) ~= "table" or #value > 256 then
                error(key .. " は名前の配列 {\"...\"} で書いてください", 3)
            end
            local list = {}
            for i = 1, #value do
                if type(value[i]) ~= "string" then error(key .. " は名前の配列です", 3) end
                list[i] = value[i]
            end
            out[key] = list
        elseif type(value) ~= kind then
            error("select_units の " .. key .. " の値の種類が違います", 3)
        else
            out[key] = value
        end
    end
    return out
end
function api.select_units(spec)
    spec = select_spec(spec)
    if read == nil or attacker == nil then return {} end
    local result = read("select_units", attacker, spec)
    if type(result) == "string" then error(result, 2) end
    if type(result) ~= "table" then return {} end
    return result
end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("命中時のLuaでは大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_skill_hit(id, source, label)
    local chunk, problem = load(source, "@" .. (label or "命中時のLua"), "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

local function status_list()
    local rows = {}
    for i, row in ipairs(status_requests) do rows[i] = {row[1], row[2], row[3], row[4]} end
    return rows
end

local function request_list()
    local rows = {}
    for i, row in ipairs(exp_requests) do
        local values = {}
        for k = 1, 5 do values[k] = row[k] == nil and "" or row[k] end
        rows[i] = values
    end
    return rows
end

function evaluate_skill_hit(id, hit_damage, battle_tick, hit_attacker, hit_target, lookup)
    local chunk = scripts[id]
    if not chunk then return {effect = "", problem = "命中時のLuaが登録されていません"} end
    damage, tick, requested, removing, rewind_seconds = hit_damage, battle_tick, nil, false, nil
    attacker, target, read, exp_requests, status_requests = hit_attacker, hit_target, lookup, {}, {}
    set_environment(chunk, 1, environment)
    limit(function() error("命中時のLuaの命令数が多すぎます") end, "", 10000)
    local ok, reason = pcall(chunk)
    limit()
    read = nil
    if not ok then return {effect = "", problem = tostring(reason)} end
    local rewind = rewind_seconds and {seconds = rewind_seconds} or nil
    if removing then
        return {effect = "", remove = requested, problem = "", exp = request_list(), status = status_list(), rewind = rewind}
    end
    return {effect = requested or "", problem = "", exp = request_list(), status = status_list(), rewind = rewind}
end
"""

var _vm


# 作者の本文を一度だけ組み立て、以後の命中で関数を呼び直す。label は誤りの文の頭（補助の技は「かけたときのLua」）。
func compile(id: String, source: String, label := "命中時のLua") -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua 本文の上限は64 KiBです。"
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Lua を起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 4 * 1024 * 1024
		_vm.bind_libraries(["base", "debug"])
		var loaded = _vm.do_string(DRIVER, [EXP_REQUEST_LIMIT, STATUS_REQUEST_LIMIT])
		if not _vm.function_exists("compile_skill_hit"):
			_vm = null
			return _problem(loaded)
	var result = _vm.call_function("compile_skill_hit", [id, source, label])
	return result if result is String else _problem(result)


# Luaを正常に終え、有効な効果を一つ要求したときだけ、戦闘側に渡す。
#   attacker・target：命中したユニット番号。lookup(名前, 番号, 文字) は読み取りの係（無ければ nil を返す）。
#   戻り値の exp：経験値の要求の一覧 [[種類, 値...], ...]（書いた順）。
#   戻り値の status：状態の要求の一覧 [["apply" か "remove", 番号, 状態ID, 重ね数], ...]（書いた順。無ければ欄なし）。
#   戻り値の rewind：battle_rewind の要求 {"seconds": int}（1回の実行で最初の1つだけ。無ければ欄なし）。
func evaluate(id: String, damage: float, tick: int, effects: Array, attacker := -1, target := -1,
		lookup := Callable()) -> Dictionary:
	if _vm == null:
		return {"effect": "", "problem": "命中時のLuaが登録されていません。"}
	var result = _vm.call_function("evaluate_skill_hit", [id, damage, tick,
		attacker if attacker >= 0 else null, target if target >= 0 else null, lookup if lookup.is_valid() else null])
	if not result is Dictionary:
		return {"effect": "", "problem": _problem(result)}
	# 経験値の要求が無いときは欄を付けない（従来の戻り値と同じ形）。
	var requests := _requests(result.get("exp"))
	result.erase("exp")
	if not requests.is_empty():
		result["exp"] = requests
	var statuses := _status_rows(result.get("status"))
	result.erase("status")
	if not statuses.is_empty():
		result["status"] = statuses
	var rewind: Variant = result.get("rewind")
	result.erase("rewind")
	if rewind is Dictionary and (rewind.get("seconds") is int or rewind.get("seconds") is float):
		result["rewind"] = {"seconds": int(rewind.seconds)}
	var effect: String = result.get("remove", result.get("effect", ""))
	if not effect.is_empty() and effect not in effects:
		return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % effect.left(120)}
	for row: Array in statuses:
		if not row[2] in effects:
			return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % String(row[2]).left(120)}
	return result


# 状態の要求を [種類, 番号, 状態ID, 重ね数] の配列に直す（形の崩れた行は捨てる）。
static func _status_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() == 4 and row[0] in ["apply", "remove"] and (row[1] is int or row[1] is float) \
				and row[2] is String and (row[3] is int or row[3] is float):
			rows.append([row[0], int(row[1]), row[2], int(row[3])])
	return rows


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "命中時のLuaを実行できませんでした。"


# Lua の表（1 から始まる番号の辞書になることもある）を、書いた順の配列に直す。
static func _requests(value: Variant) -> Array:
	var rows: Array = []
	var items: Array = []
	if value is Array:
		items = value
	elif value is Dictionary:
		for i in range(1, value.size() + 1):
			items.append(value.get(i, value.get(float(i))))
	for item: Variant in items:
		var row: Array = []
		var cells: Array = item if item is Array else []
		if item is Dictionary:
			for k in range(1, 6):
				cells.append(item.get(k, item.get(float(k), "")))
		for cell: Variant in cells:
			if not (cell is String and cell.is_empty()):
				row.append(cell)
		if not row.is_empty():
			rows.append(row)
	return rows
