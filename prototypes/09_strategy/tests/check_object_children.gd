# 物に付ける子の物とエフェクト（定義の children）：作り方・位置と向き・出す条件・地図に保存しない・画面に出る（画面あり）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Children := preload("res://scripts/object_children.gd")
const Data := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_house = {"name": "家", "cells": [[0, 0], [1, 0], [0, 1], [1, 1]], "anchor": [1.0, 1.0], "height": 10, "passable": false,
		"hp": 300, "burnable": true, "image": defs.tent_red.image, "foot": defs.tent_red.foot,
		"children": [
			{"id": "street_lamp", "dx": 1.0, "dy": 0.0, "when": "night"},
			{"id": "flag_blue", "dx": 0.0, "dy": -1.0, "lift": 10, "keep_on_break": true},
			{"effect": "smoke", "dx": 0.5, "dy": 0.0, "lift": 20, "when": "burning"},
			{"id": "test_house"},
			{"id": "nothing_here"}]}
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = [{"id": "test_house", "x": 6, "y": 4, "team": 1}, {"id": "test_house", "x": 2, "y": 8, "dir": 1}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	_check(map.child_objects.size() == 4 and map.child_effects.size() == 2, "子の物 2×2・粒 1×2（自分自身と無い物は作らない）")
	var lamp: Dictionary = map.child_objects[0]
	_check(lamp.id == "street_lamp" and is_same(lamp._parent, map.objects[0]), "子は親を覚える")
	var lamp_anchor := Vector2(float(lamp.x) + 0.5 + float(lamp.dx), float(lamp.y) + 0.5 + float(lamp.dy))
	_check(lamp_anchor.is_equal_approx(Vector2(6 + 1.0 + 1.0, 4 + 1.0)), "子の置き位置は親の置き位置＋ずれ %s" % str(lamp_anchor))
	var turned: Dictionary = map.child_objects[2]
	var t_anchor := Vector2(float(turned.x) + 0.5 + float(turned.dx), float(turned.y) + 0.5 + float(turned.dy))
	_check(t_anchor.is_equal_approx(Vector2(2 + 1.0, 8 + 1.0 + 1.0)) and int(turned.dir) == 1, "向き 1 の親では、ずれも回る %s" % str(t_anchor))
	var flag: Dictionary = map.child_objects[1]
	_check(map.object_lift(flag) == 10, "持ち上げ")
	_check(map.blocked[map.idx(Vector2i(8, 4))] == 0, "子は通り方に効かない")
	_check(not Children.visible(lamp, 0.0) and Children.visible(lamp, 0.8), "夜だけの明かり")
	_check(Children.visible(flag, 0.0), "いつもの旗")
	var smoke: Dictionary = map.child_effects[0]
	_check(not Children.visible(smoke, 0.0), "燃えていない間は煙を出さない")
	map.objects[0].state = "burning"
	_check(Children.visible(smoke, 0.0), "燃えている間は煙")
	map.objects[0].state = "broken"
	map.rebuild_objects()
	_check(not Children.visible(lamp, 0.8) and Children.visible(flag, 0.0), "壊れると消える（残す指定の旗は残る）")
	_check(is_same(map.child_objects[1], flag), "作り直しても同じ子を使う")
	map.objects[0].erase("state")
	map.rebuild_objects()
	var saved: Dictionary = map.to_dict()
	_check(saved.objects.size() == 2 and not JSON.stringify(saved).contains("street_lamp"), "地図には子を保存しない")
	# 動いている間だけの子・置いた物ごとに子を出さない
	defs.test_factory = {"name": "工場", "cells": [[0, 0]], "height": 10, "image": defs.tent_red.image, "foot": defs.tent_red.foot,
		"children": [{"effect": "smoke", "when": "working"}, {"id": "flag_blue", "when": "always"}]}
	var raw2 := BattleMap.blank_dict(8, 8)
	raw2.objects = [{"id": "test_factory", "x": 2, "y": 2}, {"id": "test_factory", "x": 5, "y": 5, "stopped": true, "hide_children": true}]
	var map2 := BattleMap.new()
	map2.setup(raw2, data.terrains, data.rules, defs)
	_check(Children.has_working(defs.test_factory) and not Children.has_working(defs.street_lamp), "動いている間の子を持つかが分かる")
	_check(Children.visible(map2.child_effects[0], 0.0), "動いている工場の煙は出る")
	map2.objects[0].stopped = true
	_check(not Children.visible(map2.child_effects[0], 0.0) and Children.visible(map2.child_objects[0], 0.0), "止めると煙だけ消え、いつもの旗は残る")
	_check(not Children.visible(map2.child_objects[1], 0.0), "子を出さない指定の物は、旗も出さない")
	var saved2: Dictionary = map2.to_dict()
	_check(saved2.objects[1].get("stopped") == true and saved2.objects[1].get("hide_children") == true and not saved2.objects[0].has("hide_children"), "止めている・子を出さないを地図に保存する")
	defs.erase("test_factory")
	# 画面：夜に明かりの子が出る
	var path := "res://data/maps/_test_object_children.json"
	defs.erase("test_house")
	var lib_def := {"name": "家", "cells": [[0, 0]], "height": 6, "passable": false, "image": "res://library/共通/objects/street_lamp.png", "foot": [8, 60],
		"children": [{"id": "tent_red", "dx": 0.0, "dy": 0.0, "lift": 30}]}
	raw.objects = [{"id": "street_lamp", "x": 7, "y": 6}]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var squads := [{"team": 0, "leader": "soldier", "troops": [], "x": 1, "y": 1, "facing": [1, 0]},
		{"team": 1, "leader": "soldier", "troops": [], "x": 14, "y": 1, "facing": [-1, 0]}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_children.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var view = main.view
	var before: int = view.sim.map.child_objects.size()
	var ob: Dictionary = view.sim.map.objects[0]
	ob.def = ob.def.duplicate()
	ob.def["children"] = lib_def.children
	view.sim.map.rebuild_objects()
	view.rebuild_batch()
	_check(before == 0 and view.sim.map.child_objects.size() == 1 and view.batch_has_all_objects(), "子の絵もまとめ絵に入る")
	main.camera.position = view.world(7.5, 6.5, view.renderer.ground_at(7.5, 6.5))
	main.camera.zoom = Vector2(3, 3)
	for k in 6:
		view.advance(0.0)
		await process_frame
	var with_child := _red(root.get_viewport().get_texture().get_image())
	ob.def["children"] = [{"id": "tent_red", "when": "night", "lift": 30}]
	view.sim.map.rebuild_objects()
	view.rebuild_batch()
	for k in 4:
		view.advance(0.0)
		await process_frame
	var hidden_day := _red(root.get_viewport().get_texture().get_image())
	_check(with_child > hidden_day + 20, "天幕の子が見え、夜だけの子は昼に出ない（赤 %d → %d）" % [with_child, hidden_day])
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("物の子とエフェクト 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _red(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.55 and c.g < 0.45 and c.b < 0.45 and c.r > c.g + 0.25: n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
