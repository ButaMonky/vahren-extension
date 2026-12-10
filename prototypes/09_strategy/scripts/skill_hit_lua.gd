# 戦闘の命中から呼ぶLua。作者には値の読み取りと、一回分の状態の要求だけを公開する。
extends RefCounted

const SOURCE_LIMIT := 65536

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local scripts = {}
local damage, tick, requested, removing
local api = {}

function api.hit_damage() return damage end
function api.battle_tick() return tick end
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

function evaluate_skill_hit(id, hit_damage, battle_tick)
    local chunk = scripts[id]
    if not chunk then return {effect = "", problem = "命中時のLuaが登録されていません"} end
    damage, tick, requested, removing = hit_damage, battle_tick, nil, false
    set_environment(chunk, 1, environment)
    limit(function() error("命中時のLuaの命令数が多すぎます") end, "", 10000)
    local ok, reason = pcall(chunk)
    limit()
    if not ok then return {effect = "", problem = tostring(reason)} end
    if removing then return {effect = "", remove = requested, problem = ""} end
    return {effect = requested or "", problem = ""}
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
		var loaded = _vm.do_string(DRIVER)
		if not _vm.function_exists("compile_skill_hit"):
			_vm = null
			return _problem(loaded)
	var result = _vm.call_function("compile_skill_hit", [id, source])
	return result if result is String else _problem(result)


# Luaを正常に終え、有効な効果を一つ要求したときだけ、戦闘側に渡す。
func evaluate(id: String, damage: float, tick: int, effects: Array) -> Dictionary:
	if _vm == null:
		return {"effect": "", "problem": "命中時のLuaが登録されていません。"}
	var result = _vm.call_function("evaluate_skill_hit", [id, damage, tick])
	if not result is Dictionary:
		return {"effect": "", "problem": _problem(result)}
	var effect: String = result.get("remove", result.get("effect", ""))
	if not effect.is_empty() and effect not in effects:
		return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % effect.left(120)}
	return result


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "命中時のLuaを実行できませんでした。"
