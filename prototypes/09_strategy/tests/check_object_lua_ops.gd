# 戦闘の Lua から置いた物を操作する（#3120）：set_object_state（止める・子を出さない・状態）・break_object・
#   object_unit・object_state。AI の台本と技の Lua の両方から使え、壊れたことを on_unit_down で受け取れ、途中保存に印が残る。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Hit := preload("res://scripts/skill_hit_lua.gd")
const ObjectChildren := preload("res://scripts/object_children.gd")

const AI_SOURCE := """
function on_start(ai)
    ai.memo.gate = object_unit("門")
    ai.memo.tower = object_unit("塔")
    ai.log("unit", tostring(ai.memo.gate ~= nil), tostring(object_unit("煙突")), tostring(object_unit("無い物")))
    ai.log("state", object_state("門"), object_state("煙突"), tostring(object_state("無い物")))
    set_object_state("煙突", "stopped", true)
    set_object_state("池", "state", "drained")
    set_object_state("門", "state", "open")
    set_object_state("無い物", "stopped", true)
end
function on_unit_down(ai, u)
    if u == ai.memo.tower then ai.log("tower_down") end
end
"""

var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	data = Data.load_all()
	var sim := _fixture()
	var chimney: Dictionary = sim.map.object_by_event_name("煙突")
	var pond: Dictionary = sim.map.object_by_event_name("池")
	var gate_row: Dictionary = sim.structures.list[0]
	var smoke: Variant = _child_of(sim, chimney)
	_check(smoke != null and ObjectChildren.visible(smoke, 0.0), "始めは煙突の煙（動いている間の子）が出ている")
	var events: Array = []
	_steps(sim, 2, events)
	_check(sim.ai_scripts.problems.is_empty(), "AI の台本から物の関数を呼べる（%s）" % [sim.ai_scripts.problems])
	_check(_logged(sim, "unit") == ["unit true nil nil"], "object_unit：体力のある物だけ番号、無い物は nil（%s）" % [_logged(sim, "unit")])
	_check(_logged(sim, "state") == ["state normal normal nil"], "object_state：今の状態の名前（%s）" % [_logged(sim, "state")])
	_check(bool(chimney.get("stopped", false)) and not ObjectChildren.visible(smoke, 0.0), "stopped で煙突を止めると煙が消える")
	_check(events.any(func(e): return e.type == "object_flags" and is_same(e.ob, chimney)), "止めたことを画面に知らせる（object_flags）")
	var pond_cell := Vector2i(3, 3)
	_check(String(pond.get("state", "")) == "drained" and sim.map.blocked[sim.map.idx(pond_cell)] == 0, "体力の無い物の足せる状態を付け、形（通れる）も変わる")
	_check(String(gate_row.state) == "open" and sim.map.blocked[sim.map.idx(Vector2i(8, 5))] == 0, "体力のある門の足せる状態 open を付けて通れる")
	# 天気が変わっても、イベントで変えた状態は戻らない
	sim.change_weather("snow", 0.0)
	_steps(sim, 2, events)
	_check(String(pond.get("state", "")) == "drained" and String(gate_row.state) == "open", "天気が変わってもイベントの状態はそのまま")
	# 途中保存の印
	var rows: Array = sim.structures.lua_flag_rows()
	_check(rows.size() == 3, "変えた物だけ途中保存の行になる（%s）" % [rows])
	# 技の Lua から（tidy → 適用の道）
	var problem := _hit(sim, 'set_object_state("煙突", "stopped", false)\nset_object_state("煙突", "hide_children", true)\nset_object_state("門", "state", "normal")')
	_check(problem.is_empty(), "技の Lua からも呼べる（%s）" % problem)
	_check(not chimney.has("stopped") and bool(chimney.get("hide_children", false)) and not ObjectChildren.visible(smoke, 0.0), "hide_children で子を出さない")
	_steps(sim, 2, events)
	_check(String(gate_row.state) == "normal" and sim.map.blocked[sim.map.idx(Vector2i(8, 5))] == 1, "state normal でイベントの状態を戻す")
	# 途中保存から戻す：保存した印に戻る
	sim.structures.restore_lua_flags(rows)
	_check(bool(chimney.get("stopped", false)) and not chimney.has("hide_children"), "途中保存の印に戻せる（止めている・子を出す）")
	sim.structures.restore_lua_flags([[999, 1], ["x", 2], [0]])
	_check(not chimney.has("stopped") and not chimney.has("hide_children"), "形の崩れた行は捨て、変える前の印に戻る")
	# 体力の状態（壊れかけ・燃える）
	_hit(sim, 'set_object_state("門", "state", "damaged")')
	_steps(sim, 2, events)
	_check(String(gate_row.state) == "damaged", "state damaged で体力を減らして壊れかけにする（%s）" % gate_row.state)
	_hit(sim, 'set_object_state("門", "state", "burning")')
	_steps(sim, 2, events)
	_check(String(gate_row.state) == "burning", "state burning で燃やす（%s）" % gate_row.state)
	# 景観物
	_hit(sim, 'set_object_state("木", "state", "burning")')
	_steps(sim, 2, events)
	_check(sim.scenery.life_state(0) == "burning", "景観物にも火を付けられる")
	_hit(sim, 'break_object("木")')
	_steps(sim, 2, events)
	_check(sim.scenery.life_state(0) == "broken", "景観物を壊せる")
	# 壊す：合図・on_unit_down
	_hit(sim, 'break_object("門")')
	_steps(sim, 3, events)
	_check(String(gate_row.state) == "broken" and sim.map.blocked[sim.map.idx(Vector2i(8, 5))] == 0, "break_object で門が壊れて通れる")
	_check(sim.battle_signals().has("GATE_DOWN"), "壊れたときの合図が戦果に入る")
	# 戦闘で壊れた物は、台本の on_unit_down で object_unit の番号と比べて受け取れる
	var tower: Dictionary = sim.structures.list[1]
	var center := Vector2(12.5, 3.5)
	sim.native.add_hazard({"shape": "circle", "center": center, "radius": 0.7, "t0": int(sim.tick), "t1": int(sim.tick) + 10, "dps": 99999.0})
	_steps(sim, 4, events)
	_check(String(tower.state) == "broken" and _logged(sim, "tower_down") == ["tower_down"], "壊れた塔を台本の on_unit_down で受け取れる（%s・%s）" % [tower.state, _logged(sim, "tower_down")])
	# 誤り
	_check(_hit(sim, 'set_object_state("門", "color", 1)').contains("知らない欄"), "知らない欄は誤り")
	_check(_hit(sim, 'set_object_state("門", "stopped", 1)').contains("true か false"), "stopped に真偽でない値は誤り")
	_check(_hit(sim, 'break_object(3)').contains("物の名前"), "名前が文字でなければ誤り")
	_check(not _hit(sim, 'for i = 1, 33 do break_object("門") end').is_empty(), "1回の実行で33件目の要求は誤り")
	print("物の Lua の操作：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _fixture() -> Sim:
	var defs: Dictionary = data.objects.duplicate()
	defs.test_chimney = {"name": "煙突", "cells": [[0, 0]], "passable": false, "children": [{"effect": "smoke", "when": "working"}]}
	defs.test_pond = {"name": "池", "cells": [[0, 0]], "passable": false,
		"custom_states": [{"id": "drained", "name": "水を抜く", "when": "event"}], "states": {"drained": {"passable": true}}}
	defs.test_gate = {"name": "門", "cells": [[0, 0]], "passable": false, "hp": 100, "burnable": true, "break_signal": "GATE_DOWN",
		"custom_states": [{"id": "open", "name": "開く", "when": "event"}], "states": {"open": {"passable": true}}}
	defs.test_tree = {"name": "木", "cells": [[0, 0]], "scenery": true, "hp": 50, "burnable": true}
	var raw := BattleMap.blank_dict(16, 12)
	defs.test_tower = {"name": "塔", "cells": [[0, 0]], "passable": false, "hp": 100}
	raw.objects = [{"id": "test_gate", "x": 8, "y": 5, "event_name": "門"}, {"id": "test_tower", "x": 12, "y": 3, "event_name": "塔"}, {"id": "test_chimney", "x": 5, "y": 8, "event_name": "煙突"},
		{"id": "test_pond", "x": 3, "y": 3, "event_name": "池"}, {"id": "test_tree", "x": 11, "y": 8, "event_name": "木"}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	], "ai_scripts": {"1": {"source": AI_SOURCE}}}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 5, [], data.effects, data.move_types)
	return sim


func _steps(sim: Sim, count: int, events: Array) -> void:
	for i in count:
		sim.step()
		events.append_array(sim.view_events)
		sim.view_events.clear()


# 技の Lua として動かし、要求を戦闘に入れる。誤りの文を返す（無ければ空）
func _hit(sim: Sim, source: String) -> String:
	var hit := Hit.new()
	var compiled := hit.compile("ops", source)
	if not compiled.is_empty(): return compiled
	var result: Dictionary = hit.evaluate("ops", 0.0, int(sim.tick), [], -1, -1, sim._hit_lua_read)
	if not String(result.problem).is_empty(): return String(result.problem)
	sim._apply_lua_result(result, -1, -1, -1, [])
	return ""


func _child_of(sim: Sim, parent: Dictionary) -> Variant:
	for child: Dictionary in sim.map.child_effects:
		if is_same(child._parent, parent): return child
	return null


func _logged(sim: Sim, text: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in sim.ai_scripts.logs:
		var body := line.get_slice("] ", 1)
		if body.begins_with(text):
			out.append(body)
	return out


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("OK " if ok else "NG ") + label)
