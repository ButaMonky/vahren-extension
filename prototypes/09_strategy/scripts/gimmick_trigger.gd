# 台本の開始を判定する Lua 環境。戦況を読み取る関数だけを公開する。
extends RefCounted

# debug は命令数の上限をかけるために実行係だけが使う。台本へは公開しない。
const PREPARE := r"""
local source, name = ...
local limit = debug.sethook
local area, object, footing, total, tick, seconds, read_person
local function count(values, team)
    if team == nil then return values[1] + values[2] end
    if team == 0 or team == 1 then return values[team + 1] end
    error("勢力は 0 または 1 を指定してください", 2)
end
local api = {}
function api.unit_count(team) return count(total, team) end
function api.units_in_area(team) return count(area, team) end
function api.units_on_object(team) return count(object, team) end
function api.units_on_footing(team) return count(footing, team) end
function api.battle_tick() return tick end
function api.battle_seconds() return seconds end
function api.battle_person_state(id)
    if type(id) ~= "string" or #id == 0 or #id > 256 then
        error("人材IDは1〜256バイトの文字列で指定してください", 2)
    end
    if not read_person then return "absent" end
    return read_person(id)
end
local env = setmetatable({}, {
    __index = api,
    __newindex = function() error("開始条件からゲームの値は変更できません", 2) end,
    __metatable = false
})
local predicate, problem = load(source, "@" .. name, "t", env)
if not predicate then return problem end
function evaluate_gimmick_trigger(a0, a1, o0, o1, f0, f1, use_area, at_tick, at_seconds, person_lookup)
    area, object, footing = {a0, a1}, {o0, o1}, {f0, f1}
    total = use_area and area or object
    tick, seconds, read_person = at_tick, at_seconds, person_lookup
    limit(function() error("開始条件の命令数が多すぎます") end, "", 10000)
    local ok, value = pcall(predicate)
    limit()
    read_person = nil
    if not ok then return tostring(value) end
    if type(value) ~= "boolean" then return "開始条件は true または false を返してください" end
    return value
end
return ""
"""

var _vm
var problem := ""


func prepare(source: String, title: String) -> void:
	if source.to_utf8_buffer().size() > 65536:
		problem = "Lua 本文の上限は64 KiBです"
		return
	_vm = ClassDB.instantiate("LuaAPI") if ClassDB.class_exists("LuaAPI") else null
	if _vm == null:
		problem = "Lua を読み込めませんでした"
		return
	_vm.memory_limit = 4 * 1024 * 1024
	_vm.bind_libraries(["base", "debug"])
	var result = _vm.do_string(PREPARE, [source, title])
	problem = _problem(result) if not result is String else result


func evaluate(area: Vector2i, object: Vector2i, use_area: bool, tick: int, rate: int, footing := Vector2i.ZERO, person_lookup := Callable()) -> bool:
	if not problem.is_empty():
		return false
	var result = _vm.do_string("return evaluate_gimmick_trigger(...)", [
		area.x, area.y, object.x, object.y, footing.x, footing.y, use_area, tick, float(tick) / rate, person_lookup if person_lookup.is_valid() else null])
	if result is bool:
		return result
	problem = result if result is String else _problem(result)
	return false


func _problem(result) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "開始条件を実行できませんでした"
