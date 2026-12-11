# 戦闘の命中から呼ぶLua。作者には値の読み取りと、一回分の状態の要求だけを公開する。
#   成長④（#1362）：経験値の読み取りと要求。要求は Lua の中では貯めるだけで、Lua が正常に終わったあと
#   戦闘側（battle_sim）が書いた順に適用する。1回の命中で出せる要求は EXP_REQUEST_LIMIT まで。
extends RefCounted

const SOURCE_LIMIT := 65536
const EXP_REQUEST_LIMIT := 16

const DRIVER := r"""
local limit = debug.sethook
local math_huge = 1 / 0
local EXP_REQUEST_LIMIT = ...
local set_environment = debug.setupvalue
local scripts = {}
local damage, tick, requested, removing
local attacker, target, read, exp_requests
local api = {}

function api.hit_damage() return damage end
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
function api.remove_status(id) request_status(id, true) end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("命中時のLuaでは大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_skill_hit(id, source)
    local chunk, problem = load(source, "@命中時のLua", "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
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
    damage, tick, requested, removing = hit_damage, battle_tick, nil, false
    attacker, target, read, exp_requests = hit_attacker, hit_target, lookup, {}
    set_environment(chunk, 1, environment)
    limit(function() error("命中時のLuaの命令数が多すぎます") end, "", 10000)
    local ok, reason = pcall(chunk)
    limit()
    read = nil
    if not ok then return {effect = "", problem = tostring(reason)} end
    if removing then return {effect = "", remove = requested, problem = "", exp = request_list()} end
    return {effect = requested or "", problem = "", exp = request_list()}
end
"""

var _vm


# 作者の本文を一度だけ組み立て、以後の命中で関数を呼び直す。
func compile(id: String, source: String) -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua 本文の上限は64 KiBです。"
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Lua を起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 4 * 1024 * 1024
		_vm.bind_libraries(["base", "debug"])
		var loaded = _vm.do_string(DRIVER, [EXP_REQUEST_LIMIT])
		if not _vm.function_exists("compile_skill_hit"):
			_vm = null
			return _problem(loaded)
	var result = _vm.call_function("compile_skill_hit", [id, source])
	return result if result is String else _problem(result)


# Luaを正常に終え、有効な効果を一つ要求したときだけ、戦闘側に渡す。
#   attacker・target：命中したユニット番号。lookup(名前, 番号, 文字) は読み取りの係（無ければ nil を返す）。
#   戻り値の exp：経験値の要求の一覧 [[種類, 値...], ...]（書いた順）。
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
	var effect: String = result.get("remove", result.get("effect", ""))
	if not effect.is_empty() and effect not in effects:
		return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % effect.left(120)}
	return result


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
