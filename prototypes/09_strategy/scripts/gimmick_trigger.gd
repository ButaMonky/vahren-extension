# 台本の開始を判定する Lua 環境。戦況を読み取る関数だけを公開する。
extends RefCounted

# debug は命令数の上限をかけるために実行係だけが使う。台本へは公開しない。
const PREPARE := r"""
local source, name = ...
local limit = debug.sethook
local area, object, footing, total, tick, seconds, read_person, read_person_area, read_chapter_value, read_growth, read_destruction
local function count(values, team)
    if team == nil then return values[1] + values[2] end
    if team == 0 or team == 1 then return values[team + 1] end
    error("勢力は 0 または 1 を指定してください", 2)
end
local api = {}
function api.unit_count(team) return count(total, team) end
function api.units_in_area(team) return count(area, team) end
function api.units_on_object(team) return count(object, team) end
function api.object_destroyed() return read_destruction ~= nil and read_destruction() end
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
function api.battle_person_in_area(id, area_id)
    if type(id) ~= "string" or #id == 0 or #id > 256 or
       type(area_id) ~= "string" or #area_id == 0 or #area_id > 256 then
        error("人材と区域は1〜256バイトの名前で指定してください", 2)
    end
    return read_person_area ~= nil and read_person_area(id, area_id)
end
local function person_growth(id, what)
    if type(id) ~= "string" or #id == 0 or #id > 256 then
        error("人材IDは1〜256バイトの文字列で指定してください", 3)
    end
    if not read_growth then return 0 end
    return read_growth(id, what)
end
function api.battle_person_level(id) return person_growth(id, "level") end
function api.battle_person_exp_earned(id) return person_growth(id, "earned") end
function api.chapter_value(id)
    if type(id) ~= "string" or #id == 0 or #id > 64 then
        error("記録の名前は1〜64バイトの文字列で指定してください", 2)
    end
    if not read_chapter_value then return nil end
    return read_chapter_value(id)
end
local env = setmetatable({}, {
    __index = api,
    __newindex = function() error("開始条件からゲームの値は変更できません", 2) end,
    __metatable = false
})
local predicate, problem = load(source, "@" .. name, "t", env)
if not predicate then return problem end
function evaluate_gimmick_trigger(a0, a1, o0, o1, f0, f1, use_area, at_tick, at_seconds, person_lookup, person_area_lookup, chapter_value_lookup, growth_lookup, destruction_lookup)
    area, object, footing = {a0, a1}, {o0, o1}, {f0, f1}
    total = use_area and area or object
    tick, seconds, read_person, read_person_area, read_chapter_value = at_tick, at_seconds, person_lookup, person_area_lookup, chapter_value_lookup
    read_growth = growth_lookup
    read_destruction = destruction_lookup
    limit(function() error("開始条件の命令数が多すぎます") end, "", 10000)
    local ok, value = pcall(predicate)
    limit()
    read_person, read_person_area, read_chapter_value, read_growth, read_destruction = nil, nil, nil, nil, nil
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


func evaluate(area: Vector2i, object: Vector2i, use_area: bool, tick: int, rate: int,
		footing := Vector2i.ZERO, person_lookup := Callable(), person_area_lookup := Callable(),
		chapter_value_lookup := Callable(), growth_lookup := Callable(), destruction_lookup := Callable()) -> bool:
	if not problem.is_empty():
		return false
	var result = _vm.do_string("return evaluate_gimmick_trigger(...)", [
		area.x, area.y, object.x, object.y, footing.x, footing.y, use_area, tick, float(tick) / rate, person_lookup if person_lookup.is_valid() else null,
		person_area_lookup if person_area_lookup.is_valid() else null,
		chapter_value_lookup if chapter_value_lookup.is_valid() else null,
		growth_lookup if growth_lookup.is_valid() else null,
		destruction_lookup if destruction_lookup.is_valid() else null])
	if result is bool:
		return result
	problem = result if result is String else _problem(result)
	return false


func _problem(result) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "開始条件を実行できませんでした"
