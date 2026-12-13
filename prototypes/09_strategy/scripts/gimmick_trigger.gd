# 台本の開始を判定する Lua 環境。戦況を読み取る関数だけを公開する。
#   #1762 段階Q5（LUA-QUERY-FUNCTIONS §7）：配列の小関数（乱数なし）・find_persons・person_get・person_units・
#   unit_hp・unit_max_hp・unit_alive・unit_side・unit_distance・unit_distance_to・battle_time_left も読める。
#   #1558：battle_weather()（天気の id。晴れは "clear"）・weather_strength()（強さ 0〜1）も読める。
#   開始条件は何度も評価されるので、乱数（pick_random の選ぶ呼び方・random_int）は誤り「ここでは乱数を使えません」。
extends RefCounted

const ListLib := preload("res://scripts/lua_list_lib.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

# debug は命令数の上限をかけるために実行係だけが使う。台本へは公開しない。
const PREPARE := r"""
local source, name, LIB_SOURCE, SORT_ORDER, FIND_SOURCE = ...
local limit = debug.sethook
local math_huge = 1 / 0
local area, object, footing, total, tick, seconds, read_person, read_person_area, read_chapter_value, read_growth, read_destruction
-- 戦闘の読み取り（#1762 段階Q5）。read_query(名前, ユニット番号, 補足)。評価の間だけ入る。
local read_query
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
-- ユニットを読む（#1762 段階Q5。技の Lua と同じ名前と決まり）。倒れた人は nil（unit_alive は false）。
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
for _, what in ipairs({"unit_hp", "unit_max_hp", "unit_side"}) do
    api[what] = function(u)
        u = unit_number(u)
        if read_query == nil then return nil end
        return read_query(what, u, "")
    end
end
function api.unit_alive(u)
    u = unit_number(u)
    return read_query ~= nil and read_query("unit_alive", u, "") == true
end
function api.unit_distance(a, b)
    a, b = unit_number(a), unit_number(b)
    if read_query == nil then return nil end
    return read_query("unit_distance", a, b)
end
function api.unit_distance_to(u, x, y)
    u = unit_number(u)
    x, y = finite(x, "x"), finite(y, "y")
    if read_query == nil then return nil end
    return read_query("unit_distance_to", u, {x, y})
end
-- 残り秒。制限が無ければ nil。
function api.battle_time_left()
    if read_query == nil then return nil end
    return read_query("battle_time_left", 0, "")
end
-- 天気（#1558）。いまの種類の id（晴れは "clear"）と強さ 0〜1。戦闘の計算の状態を読む（表示の雨粒ではない）。
function api.battle_weather()
    if read_query == nil then return "clear" end
    return read_query("battle_weather", 0, "")
end
function api.weather_strength()
    if read_query == nil then return 0 end
    return read_query("weather_strength", 0, "")
end
-- 人材を探す・読む（技の Lua と同じ。人材は戦闘へ渡した写し）。戦闘につながっていなければ空・nil。
local function query_filter(spec)
    if read_query == nil then return {} end
    return read_query("person_filter", 0, spec)
end
local function query_sort(ids, key)
    if read_query == nil then return ids end
    return read_query("person_sort", 0, {ids = ids, key = key})
end
local function query_get(id, key)
    if read_query == nil then return {"ok", nil} end
    return read_query("person_get", 0, {id = id, key = key})
end
local function query_warn(message)
    if read_query ~= nil then read_query("person_warn", 0, message) end
end
function api.person_units(id)
    if type(id) ~= "string" then error("person_units の id は人材 ID（文字）で指定してください", 2) end
    if read_query == nil then return {} end
    local result = read_query("person_units", 0, id)
    if type(result) ~= "table" then return {} end
    return result
end
do
    -- 乱数は渡さない（nil）。pick_random の選ぶ呼び方と random_int は「ここでは乱数を使えません」。
    local lib_chunk, lib_problem = load(LIB_SOURCE, "@lua_list_lib", "t")
    if not lib_chunk then return lib_problem end
    lib_chunk(api, SORT_ORDER, nil)
    local find_chunk, find_problem = load(FIND_SOURCE, "@person_query", "t")
    if not find_chunk then return find_problem end
    find_chunk(api, query_filter, query_sort, query_get, SORT_ORDER, query_warn)
end
local env = setmetatable({}, {
    __index = api,
    __newindex = function() error("開始条件からゲームの値は変更できません", 2) end,
    __metatable = false
})
local predicate, problem = load(source, "@" .. name, "t", env)
if not predicate then return problem end
function evaluate_gimmick_trigger(a0, a1, o0, o1, f0, f1, use_area, at_tick, at_seconds, person_lookup, person_area_lookup, chapter_value_lookup, growth_lookup, destruction_lookup, query_lookup)
    area, object, footing = {a0, a1}, {o0, o1}, {f0, f1}
    total = use_area and area or object
    tick, seconds, read_person, read_person_area, read_chapter_value = at_tick, at_seconds, person_lookup, person_area_lookup, chapter_value_lookup
    read_growth = growth_lookup
    read_destruction = destruction_lookup
    read_query = query_lookup
    limit(function() error("開始条件の命令数が多すぎます") end, "", 10000)
    local ok, value = pcall(predicate)
    limit()
    read_person, read_person_area, read_chapter_value, read_growth, read_destruction = nil, nil, nil, nil, nil
    read_query = nil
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
	var result = _vm.do_string(PREPARE, [source, title, ListLib.SOURCE, Callable(ListLib, "sort_order"), PersonQuery.FIND_SOURCE])
	problem = _problem(result) if not result is String else result


func evaluate(area: Vector2i, object: Vector2i, use_area: bool, tick: int, rate: int,
		footing := Vector2i.ZERO, person_lookup := Callable(), person_area_lookup := Callable(),
		chapter_value_lookup := Callable(), growth_lookup := Callable(), destruction_lookup := Callable(),
		query_lookup := Callable()) -> bool:
	if not problem.is_empty():
		return false
	var result = _vm.do_string("return evaluate_gimmick_trigger(...)", [
		area.x, area.y, object.x, object.y, footing.x, footing.y, use_area, tick, float(tick) / rate, person_lookup if person_lookup.is_valid() else null,
		person_area_lookup if person_area_lookup.is_valid() else null,
		chapter_value_lookup if chapter_value_lookup.is_valid() else null,
		growth_lookup if growth_lookup.is_valid() else null,
		destruction_lookup if destruction_lookup.is_valid() else null,
		query_lookup if query_lookup.is_valid() else null])
	if result is bool:
		return result
	problem = result if result is String else _problem(result)
	return false


func _problem(result) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "開始条件を実行できませんでした"
