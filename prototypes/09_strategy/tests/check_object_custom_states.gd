# 足せる状態（#3121。定義の custom_states）：読み方・体力の割合・天気・季節で移る・形が変わる・途中保存で読める、と「止めている」で消える明かり。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Lights := preload("res://scripts/object_lights.gd")
const Check := preload("res://scripts/editor/object_maker_check.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var tree := {"name": "大木", "cells": [[0, 0]], "passable": false, "hp": 100, "damaged_at": 60,
		"custom_states": [{"id": "fallen", "name": "倒木", "when": "hp", "below": 30}, {"id": "BAD"}, {"id": "broken", "when": "hp"},
			{"id": "snowy", "name": "雪をかぶる", "when": "weather", "weather": "snow"}],
		"states": {"fallen": {"cells": [[0, 0], [1, 0]], "passable": false, "height": 4}}}
	var cs := ObjectStates.custom_states(tree)
	_check(cs.size() == 2 and cs[0].id == "fallen" and cs[1].id == "snowy", "形の正しい足せる状態だけ読む（大文字・決まった状態の名前は外す）")
	_check(ObjectStates.name_of(tree, "fallen") == "倒木" and ObjectStates.name_of(tree, "damaged") == "壊れかけ", "状態の名前")
	_check(ObjectStates.known_state(tree, "fallen") and not ObjectStates.known_state(tree, "melted") and ObjectStates.known_state(tree, "broken"), "保存で読んでよい状態")
	_check(ObjectStates.hp_state(tree, 0.5, "damaged", 0.6) == "damaged", "壊れかけの割合なら壊れかけ")
	_check(ObjectStates.hp_state(tree, 0.2, "damaged", 0.6) == "fallen", "倒木の割合より下なら倒木（壊れかけより低い割合が先）")
	_check(ObjectStates.hp_state(tree, 0.2, "burning", 0.6) == "burning", "燃えるが勝つ")
	_check(ObjectStates.env_state(tree, "snow", "") == "snowy" and ObjectStates.env_state(tree, "rain", "") == "", "天気で決まる状態")
	_check(ObjectStates.changes_shape(tree, "fallen") and ObjectStates.props(tree, "fallen").cells.size() == 2, "足せる状態の形（占めるマス）")
	# 戦闘
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_tree = tree
	defs.test_pond = {"name": "池", "cells": [[0, 0], [1, 0]], "passable": false,
		"custom_states": [{"id": "frozen", "name": "凍る", "when": "weather", "weather": "snow"}, {"id": "dry", "name": "干上がる", "when": "season", "season": "summer"}],
		"states": {"frozen": {"passable": true, "walkable": true, "height": 0}}}
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = [{"id": "test_tree", "x": 6, "y": 5, "team": 1}, {"id": "test_pond", "x": 3, "y": 3}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"weather": "snow", "squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 5, [], data.effects, data.move_types)
	var pond: Dictionary = sim.map.objects[1]
	var tree_row: Dictionary = sim.structures.list[0]
	_check(map.blocked[map.idx(Vector2i(3, 3))] == 1, "始めは池を通れない")
	var events: Array = []
	sim.step()
	events.append_array(sim.view_events)
	sim.view_events.clear()
	_check(String(pond.get("state", "")) == "frozen" and map.obj_walk[map.idx(Vector2i(3, 3))] == 1, "雪の戦場では池が凍って上を歩ける")
	_check(String(tree_row.state) == "snowy", "体力のある木も、体力の状態が通常なら天気の状態")
	_check(events.any(func(e): return e.type == "object_state" and e.get("ob") == pond and e.state == "frozen"), "凍ったことを画面に知らせる")
	sim.change_weather("", 0.0)
	for i in 3: sim.step()
	_check(not pond.has("state") and map.blocked[map.idx(Vector2i(3, 3))] == 1, "晴れると池は元に戻る")
	sim.native.adjust_unit_hp(tree_row.unit, -50.0)
	for i in 2: sim.step()   # 体力は刻みの終わりに読むので、次の刻みで状態が変わる
	_check(String(tree_row.state) == "damaged", "体力 50%% で壊れかけ（%s）" % tree_row.state)
	sim.native.adjust_unit_hp(tree_row.unit, -30.0)
	for i in 2: sim.step()
	_check(String(tree_row.state) == "fallen" and map.object_cells(tree_row.ob).size() == 2 and map.blocked[map.idx(Vector2i(7, 5))] == 1, "体力 20% で倒木になり、隣のマスもふさぐ")
	# 途中保存：足せる状態の名前を読める
	var rows: Array = sim.structures.checkpoint_state()
	_check(sim.structures.checkpoint_valid(rows), "途中保存の足せる状態を読める %s" % str(rows))
	var rewind: Array = sim.structures.rewind_states()
	_check(rewind == ["fallen"], "巻き戻しの記録に足せる状態")
	# 検査
	var list := Check.problems({"name": "x", "cells": [[0, 0]], "image": "x.png", "custom_states": [{"id": "open", "when": "event"}, {"id": "Bad!"}, {"id": "cut", "when": "hp"}]}, "x", {}, {})
	_check(list.any(func(p): return String(p.text).contains("イベントから変える")), "イベントの状態は記録だけと知らせる")
	_check(list.any(func(p): return String(p.text).contains("Bad!")), "読めない足せる状態を知らせる")
	_check(list.any(func(p): return String(p.text).contains("体力が0")), "体力の無い物の体力の状態を知らせる")
	_check(not list.any(func(p): return String(p.text).contains("戦闘では起きません")), "足せる状態の姿は「起きません」と言わない")
	# 明かり：止めているで消す
	_check(Lights.light_of({"light": {"off_when_stopped": true}}).off_when_stopped and not Lights.light_of({"light": {}}).off_when_stopped, "明かりの「止めているで消す」を読む")
	_check(Lights.stoppable({"light": {"off_when_stopped": true}}) and not Lights.stoppable({"light": {}}), "地図で止められる明かり")
	print("足せる状態：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("OK " if ok else "NG ") + label)
