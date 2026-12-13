# 技を使う直前の値だけを読み、真偽値を返す作者のLuaを実行する。
#   召喚の限度数（BATTLE-SUMMON-SKILLS §1.4 B、段階 S2b）：summon_count{...} で召喚の数を読める（読むだけ）。
extends RefCounted

const SOURCE_LIMIT := 65536

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local scripts = {}
local tick, hp, maximum, other_hp, other_maximum
local read, caster, skill_type
local api = {}

function api.battle_tick() return tick end
function api.caster_hp() return hp end
function api.caster_max_hp() return maximum end
function api.has_target() return other_maximum ~= nil end
function api.target_hp() return other_hp end
function api.target_max_hp() return other_maximum end
local SUMMON_COUNT_KEYS = {what = true, by = true, span = true, unit = true, skill = true}
function api.summon_count(spec)
    if type(spec) ~= "table" then error("summon_count には欄の表 {...} を渡してください", 2) end
    local out = {}
    for key, value in pairs(spec) do
        if type(key) ~= "string" or not SUMMON_COUNT_KEYS[key] then
            error("summon_count に知らない欄 " .. tostring(key) .. " があります", 2)
        end
        if type(value) == "table" then error("summon_count の欄に表は書けません", 2) end
        out[key] = value
    end
    if read == nil or caster == nil then return 0 end
    out.skill_type = skill_type
    local result = read("summon_count", caster, out)
    if type(result) == "string" then error(result, 2) end
    return type(result) == "number" and result or 0
end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("発動条件のLuaでは大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_skill_cast(id, source)
    local chunk, problem = load(source, "@発動条件のLua", "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

function evaluate_skill_cast(id, at_tick, caster_hp, caster_max, target_hp, target_max, lookup, caster_unit, type_number)
    local chunk = scripts[id]
    if not chunk then return {allowed = false, problem = "発動条件のLuaが登録されていません"} end
    tick, hp, maximum, other_hp, other_maximum = at_tick, caster_hp, caster_max, target_hp, target_max
    read, caster, skill_type = lookup, caster_unit, type_number
    set_environment(chunk, 1, environment)
    limit(function() error("発動条件のLuaの命令数が多すぎます") end, "", 10000)
    local ok, result = pcall(chunk)
    limit()
    read = nil
    if not ok then return {allowed = false, problem = tostring(result)} end
    if type(result) ~= "boolean" then
        return {allowed = false, problem = "発動条件は true または false を返してください"}
    end
    return {allowed = result, problem = ""}
end
"""

var _vm


# 本文を組み立てて保管し、発動のたびに読み直さない。
func compile(id: String, source: String) -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua本文の上限は64 KiBです。"
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Luaを起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 4 * 1024 * 1024
		_vm.bind_libraries(["base", "debug"])
		var loaded = _vm.do_string(DRIVER)
		if not _vm.function_exists("compile_skill_cast"):
			_vm = null
			return _problem(loaded)
	var result = _vm.call_function("compile_skill_cast", [id, source])
	return result if result is String else _problem(result)


# 発動を許すのは、Luaを正常に終えて true を返したとき。
#   lookup・caster・type_number は戦闘の読み取り（summon_count）。省略すると summon_count は 0 を返す。
func evaluate(id: String, tick: int, hp: float, maximum: float, other_hp: Variant, other_maximum: Variant,
		lookup := Callable(), caster := -1, type_number := -1) -> Dictionary:
	if _vm == null:
		return {"allowed": false, "problem": "発動条件のLuaが登録されていません。"}
	var result = _vm.call_function("evaluate_skill_cast", [id, tick, hp, maximum, other_hp, other_maximum,
		lookup if lookup.is_valid() else null, caster if caster >= 0 else null, type_number if type_number >= 0 else null])
	return result if result is Dictionary else {"allowed": false, "problem": _problem(result)}


# Luaライブラリのエラーに本文の行番号があれば、そのまま返す。
func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "発動条件のLuaを実行できませんでした。"
