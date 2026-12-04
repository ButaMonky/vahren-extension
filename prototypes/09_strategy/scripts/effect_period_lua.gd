# 周期が来た一人の情報を読み、正常終了したときだけ体力の変化を返す。
extends RefCounted

const SOURCE_LIMIT := 65536

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local scripts = {}
local hp, maximum, stacks, tick, requested
local api = {}

function api.hp() return hp end
function api.max_hp() return maximum end
function api.effect_stacks() return stacks end
function api.battle_tick() return tick end

local function request(amount, sign)
    if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount > 9999 then
        error("回復・ダメージの量は0から9999までの有限の数にしてください", 3)
    end
    if requested ~= nil then
        error("一つの効果の一周期で指定できる体力変化は一つです", 3)
    end
    requested = amount * sign
end

function api.heal(amount) request(amount, 1) end
function api.damage(amount) request(amount, -1) end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("周期Luaでは大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_effect_period(id, source)
    local chunk, problem = load(source, "@周期Lua", "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

function evaluate_effect_period(id, current_hp, max_hp, current_stacks, battle_tick)
    local chunk = scripts[id]
    if not chunk then return {amount = 0, problem = "周期Luaが登録されていません"} end
    hp, maximum, stacks, tick, requested = current_hp, max_hp, current_stacks, battle_tick, nil
    set_environment(chunk, 1, environment)
    limit(function() error("周期Luaの命令数が多すぎます") end, "", 10000)
    local ok, reason = pcall(chunk)
    limit()
    if not ok then return {amount = 0, problem = tostring(reason)} end
    return {amount = requested or 0, problem = ""}
end
"""

var _vm


func compile(id: int, source: String) -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua本文の上限は64 KiBです。"
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Luaを起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 4 * 1024 * 1024
		_vm.bind_libraries(["base", "debug"])
		var status = _vm.do_string(DRIVER)
		if not _vm.function_exists("compile_effect_period"):
			_vm = null
			return _problem(status)
	var result = _vm.call_function("compile_effect_period", [id, source])
	return result if result is String else _problem(result)


func evaluate(id: int, hp: float, maximum: float, stacks: int, tick: int) -> Dictionary:
	if _vm == null:
		return {"amount": 0.0, "problem": "周期Luaが登録されていません。"}
	var result = _vm.call_function("evaluate_effect_period", [id, hp, maximum, stacks, tick])
	return result if result is Dictionary else {"amount": 0.0, "problem": _problem(result)}


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "周期Luaを実行できませんでした。"
