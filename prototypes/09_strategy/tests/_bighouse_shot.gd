# 確認用：大きな建物（役所 3×3・長屋 3×2・ビル）のまわりにユニットと木を置き、前後の描き方を画像に書き出す。 -- out=/tmp/h.png
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")

func _initialize() -> void:
	var out := "/tmp/h.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
	var m := BattleMap.blank_dict(30, 30)
	var objs: Array = []
	objs.append({"id": "town_hall", "x": 8, "y": 8})
	objs.append({"id": "town_row", "x": 16, "y": 8})
	objs.append({"id": "town_building", "x": 8, "y": 16})
	objs.append({"id": "tree_round", "x": 7, "y": 12})
	objs.append({"id": "tree_round", "x": 12, "y": 9})
	m["objects"] = objs
	var path := "res://data/maps/_test_bighouse.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var squads: Array = []
	# 役所（8..10, 8..10）のまわり：北・西（奥側）、東・南（手前側）、角
	for p in [[9.5, 7.3], [7.3, 9.5], [11.7, 9.5], [9.5, 11.7], [7.4, 7.4], [11.6, 11.6], [11.6, 7.4], [7.4, 11.6], [17.5, 7.3], [19.6, 9.0], [17.5, 10.6], [9.0, 15.3], [10.6, 17.0]]:
		squads.append({"team": 0, "leader": "knight", "troops": [], "x": p[0], "y": p[1], "facing": [1, 0]})
	squads.append({"team": 1, "leader": "soldier", "troops": [], "x": 27, "y": 27, "facing": [-1, 0]})
	var stage := {"_seed": 1, "id": "test", "name": "大きな建物の確認", "map": "maps/_test_bighouse.json", "squads": squads}
	root.get_node("Bridge").battle_request = {"stage": stage}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	main.view.advance(0.0)
	main.camera.position = main.view.world(12, 12, main.view.renderer.ground_at(12, 12))
	main.camera.zoom = Vector2(2.5, 2.5)
	for k in 20:
		main.view.advance(0.0)
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
