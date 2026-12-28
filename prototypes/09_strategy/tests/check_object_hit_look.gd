# 当たると光る（定義の hit_flash）・壊れかけで揺れる（hit_shake）：当たった知らせ、明かりの層の光、絵のずれ（画面あり）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")

var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _initialize() -> void:
	var m := BattleMap.blank_dict(30, 30)
	m["objects"] = [{"id": "snowman_sample", "x": 12, "y": 12}]
	var path := "res://data/maps/_test_object_hit_look.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var squads := [{"team": 0, "leader": "soldier", "troops": [], "x": 2, "y": 2, "facing": [1, 0], "hold": true},
		{"team": 1, "leader": "soldier", "troops": [], "x": 28, "y": 28, "facing": [-1, 0], "hold": true}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_hit_look.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var view = main.view
	var sim = main.sim
	var ob: Dictionary = sim.map.objects[0]
	ob.def["hit_flash"] = 80
	ob.def["hit_shake"] = 3
	view.rebuild_batch()
	_check(view.object_lights != null, "当たると光る物があると明かりの層を作る")
	# 当たった知らせ：体力が減った刻みに object_hit
	var row: Dictionary = sim.structures.list[0]
	var u: int = row.unit
	sim.view_events.clear()
	sim.structures.step()
	sim._apply_hp_requests([["damage", u, 1.0]], -1, [])
	sim.structures.step()
	var hits: Array = sim.view_events.filter(func(e): return e.type == "object_hit")
	_check(hits.size() == 1 and int(hits[0].index) == 0, "体力が減ると当たった知らせを出す")
	sim._apply_hp_requests([["damage", u, 1.0]], -1, [])
	sim.structures.step()
	_check(sim.view_events.filter(func(e): return e.type == "object_hit").size() == 1, "同じ物は 0.1 秒に 1 回まで")
	# 光る：明かりの層に物の絵を足し算で重ね、すぐ消える
	view.on_object_hit(ob)
	view.advance(0.0)
	var flashes: Array = view.object_lights._flashes
	_check(flashes.size() == 1 and (flashes[0][1] as Sprite2D).texture != null and view.object_lights.visible, "当たると物の絵が光る")
	for i in 12:
		view.advance(0.02)
	_check(view.object_lights._flashes.is_empty(), "光はすぐ消える")
	# 揺れる：ふだんは揺れず、壊れかけで当たると左右にずれて戻る
	view.on_object_hit(ob)
	view.advance(0.03)
	_check(not ob.has("_shake_dx") and view._shakes.is_empty(), "ふだんの姿では揺れない")
	ob["state"] = "damaged"
	view.on_object_hit(ob)
	var moved := false
	for i in 6:
		view.advance(0.02)
		if ob.has("_shake_dx"): moved = true
	_check(moved, "壊れかけで当たると揺れる")
	for i in 20:
		view.advance(0.02)
	_check(not ob.has("_shake_dx") and view._shakes.is_empty(), "揺れは止まって元の位置に戻る")
	ob.def.erase("hit_flash")
	view.on_object_hit(ob)
	_check(view.object_lights._flashes.is_empty(), "hit_flash の無い物は光らない")
	main.queue_free()
	await process_frame
	print("当たると光る・揺れる：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
