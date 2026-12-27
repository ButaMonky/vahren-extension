# 物の進む重さ（定義の move_cost。茂み・瓦礫など）と、置ける場所の決まり（place_on・max_slope）を地図・戦闘・検査で確かめる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const PlaceRules := preload("res://scripts/object_place_rules.gd")
const MapCheck := preload("res://scripts/map_check.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_bush = {"name": "茂み", "cells": [[0, 0], [0, 1], [0, 2]], "move_cost": 60}
	defs.test_wall = {"name": "壁", "cells": [[0, 0]], "passable": false, "height": 8, "move_cost": 60}
	defs.test_deck = {"name": "台", "cells": [[0, 0]], "walkable": true, "passable": false, "height": 4, "move_cost": 25}
	defs.test_boat = {"name": "舟", "cells": [[0, 0]], "place_on": "water"}
	defs.test_hut = {"name": "小屋", "cells": [[0, 0], [1, 0]], "place_on": "land", "max_slope": 2}
	var raw := MapModel.blank_dict(16, 12)
	raw.terrain_palette["w"] = "water"
	var row: String = raw.terrain[9]
	raw.terrain[9] = row.substr(0, 10) + "ww" + row.substr(12)
	var hrow: String = raw.height[10]
	raw.height[10] = hrow.substr(0, 2 * 12) + "0a" + hrow.substr(2 * 13)
	raw.objects = [
		{"id": "test_bush", "x": 5, "y": 1},
		{"id": "test_wall", "x": 8, "y": 1},
		{"id": "test_deck", "x": 8, "y": 3},
		{"id": "test_boat", "x": 3, "y": 9},   # 陸に置いた舟（検査で知らせる）
	]
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var cost := func(x: int, y: int) -> int: return map.obj_cost[map.idx(Vector2i(x, y))]
	_check(cost.call(5, 1) == 60 and cost.call(5, 3) == 60, "茂みのマスに重さが入る")
	_check(cost.call(6, 1) == 0, "茂みの外は 0")
	_check(cost.call(8, 1) == 0 and map.blocked[map.idx(Vector2i(8, 1))] == 1, "通れない壁には重さを入れない（通れないまま）")
	_check(cost.call(8, 3) == 25 and map.obj_walk[map.idx(Vector2i(8, 3))] == 1, "足場の物の上にも重さが効く")
	_check(map.step_cost(Vector2i(4, 2), Vector2i(5, 2), "foot", false) == 60, "茂みへ進む重さは 60")
	_check(map.step_cost(Vector2i(4, 7), Vector2i(5, 7), "foot", false) == 10, "茂みの外は地形の重さ")
	_check(map.step_cost(Vector2i(4, 2), Vector2i(5, 2), "fly", false) == 10, "飛ぶユニットには効かない")
	var path: PackedVector2Array = map.find_path(Vector2i(3, 2), Vector2i(7, 2), "foot")
	var through := false
	for p in path:
		var c := Vector2i(int(floor(p.x)), int(floor(p.y)))
		if c.x == 5 and c.y >= 1 and c.y <= 3: through = true
	_check(not path.is_empty() and not through, "道探しは重い茂みを避けて回り込む %s" % str(path))
	# 壊れて通れる性質になったら？ ここでは物を消して重さが消えるのを確かめる
	var bush: Dictionary = map.objects[0]
	map.objects.remove_at(0)
	map.rebuild_objects()
	_check(cost.call(5, 1) == 0, "物を取ると重さも消える")
	map.objects.insert(0, bush)
	map.rebuild_objects()
	# 戦闘：C++ に渡すマスの重さ
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 7, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 7, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	_check(int(sim.cell_props(map.idx(Vector2i(5, 3)))[1]) == 60, "戦闘のマスの重さも 60")
	_check(int(sim.cell_props(map.idx(Vector2i(8, 3)))[1]) == 25, "足場の上は物の重さ")
	_check(int(sim.cell_props(map.idx(Vector2i(6, 3)))[1]) == 10, "物の無いマスは地形のまま")
	for i in 20: sim.step()
	# 置ける場所の決まり
	_check(PlaceRules.is_water(map.terrain_def(Vector2i(10, 9))) and not PlaceRules.is_water(map.terrain_def(Vector2i(3, 9))), "水の地形を見分ける")
	_check(PlaceRules.reason(map, defs.test_boat, [Vector2i(10, 9)]) == "", "舟は水の上に置ける")
	_check(PlaceRules.reason(map, defs.test_boat, [Vector2i(3, 9)]) != "", "舟は陸に置けない")
	_check(PlaceRules.reason(map, defs.test_hut, [Vector2i(10, 9), Vector2i(11, 9)]) != "", "陸だけの小屋は水の上に置けない")
	_check(PlaceRules.reason(map, defs.test_hut, [Vector2i(3, 3), Vector2i(4, 3)]) == "", "小屋は平らな陸に置ける")
	_check(PlaceRules.reason(map, defs.test_hut, [Vector2i(11, 10), Vector2i(12, 10)]).contains("傾き"), "高さの差が大きいと置けない")
	_check(not PlaceRules.has_rules(defs.test_bush), "決まりの無い物は調べない")
	var kinds: Array = MapCheck.run(map).map(func(r: Dictionary) -> String: return String(r.kind))
	_check(kinds.has("object_place"), "地図の検査で、陸に置いた舟を知らせる")
	print("物の進む重さと置ける場所 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
