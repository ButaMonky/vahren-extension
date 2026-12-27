# 物のマスごとの足場（定義の footing）と、触れない物（定義の ghost。煙・湯気など）を地図と戦闘で確かめる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	# 3マスの段々：左から 高さ4の足場・高さ8の足場・通れる（残りは物全体の「通れない」）
	defs.test_steps = {"name": "段々", "cells": [[0, 0], [1, 0], [2, 0], [0, 1]], "height": 6, "passable": false,
		"footing": {"0,0": 4, "1,0": 8, "2,0": "pass"}, "broken": {"passable": true, "height": 0}, "hp": 100}
	defs.test_smoke = {"name": "煙", "cells": [[0, 0]], "ghost": true, "above": true, "passable": false, "hp": 50}
	defs.test_box = {"name": "台", "cells": [[0, 0]], "height": 10, "walkable": true, "passable": false}
	var raw := MapModel.blank_dict(16, 12)
	raw.objects = [
		{"id": "test_steps", "x": 2, "y": 2, "team": 1},
		{"id": "test_steps", "x": 2, "y": 6, "h": 10},
		{"id": "test_box", "x": 8, "y": 2},
		{"id": "test_smoke", "x": 8, "y": 2},
		{"id": "test_smoke", "x": 10, "y": 2},
	]
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var at := func(x: int, y: int) -> Array: return [map.obj_walk[map.idx(Vector2i(x, y))], map.obj_add[map.idx(Vector2i(x, y))], map.blocked[map.idx(Vector2i(x, y))]]
	_check(at.call(2, 2) == [1, 4, 0], "高さ4の足場のマス")
	_check(at.call(3, 2) == [1, 8, 0], "高さ8の足場のマス")
	_check(at.call(4, 2) == [0, 0, 0], "通れるにしたマス")
	_check(at.call(2, 3) == [0, 0, 1], "決めの無いマスは物全体の通れない")
	_check(at.call(2, 6) == [1, 8, 0] and at.call(3, 6) == [1, 12, 0], "置いたときに高さを 6→10 にすると足場も 4 上がる")
	_check(MapModel.has_footing(defs.test_steps) and not MapModel.has_footing(defs.test_smoke), "足場のマスがある物か")
	_check(at.call(10, 2) == [0, 0, 0], "触れない物は通れないと書いても通り道を塞がない")
	var smoke_on_box: Dictionary = map.objects[3]
	_check(int(smoke_on_box.base) == 10 and at.call(8, 2) == [1, 10, 0], "台の上の煙は台の上に立ち、台の足場は変えない")
	_check(MapModel.overlaps_freely(smoke_on_box) and MapModel.is_ghost(smoke_on_box), "触れない物はほかの物と重ねて置ける")
	# 壊れるとマスごとの足場は消え、broken の性質になる
	var steps: Dictionary = map.objects[0]
	steps.state = "broken"
	map.rebuild_objects()
	_check(at.call(2, 2) == [0, 0, 0] and at.call(2, 3) == [0, 0, 0], "壊れた後はマスごとの足場を使わない")
	steps.erase("state")
	map.rebuild_objects()
	# 戦闘：触れない物は体力があっても耐久物・景観物にならない
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	var ids: Array = sim.structures.list.map(func(s: Dictionary) -> String: return String(s.ob.id))
	_check(ids == ["test_steps", "test_steps"], "耐久物は段々だけ（煙は入らない）：%s" % str(ids))
	_check(sim.scenery.list.is_empty(), "煙は景観物にもならない")
	for i in 30: sim.step()
	_check(sim.map.obj_walk[sim.map.idx(Vector2i(3, 2))] == 1, "戦闘を進めても足場のマスは足場のまま")
	print("マスごとの足場と触れない物 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
