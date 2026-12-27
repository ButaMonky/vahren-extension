# 物の季節・時間・天気ごとの見た目（定義の looks）：選ぶ順・地図の季節の保存・戦闘画面で天気と季節が変わると絵が替わる（画面あり）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const ObjectStates := preload("res://scripts/object_states.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var def := {"looks": {"night": {}, "rain": {}, "winter": {}}}
	_check(ObjectStates.look_of(def, "rain", true, "winter") == "rain", "天気がいちばん強い")
	_check(ObjectStates.look_of(def, "storm", false, "") == "rain", "嵐の絵が無ければ雨の絵")
	_check(ObjectStates.look_of(def, "clear", true, "winter") == "night", "晴れの夜は夜の絵")
	_check(ObjectStates.look_of(def, "", false, "winter") == "winter", "昼の冬は冬の絵")
	_check(ObjectStates.look_of(def, "snow", false, "summer") == "", "どれも無ければふだんの絵")
	_check(ObjectStates.look_of({}, "rain", true, "winter") == "", "見た目の無い物")
	var eve := {"looks": {"evening": {"image": "e.png"}, "night": {"image": "n.png"}, "winter": {"image": "w.png"}}}
	_check(ObjectStates.look_of(eve, "", false, "winter", true) == "evening", "夕方は季節より強い")
	_check(ObjectStates.look_of(eve, "", true, "winter", true) == "night", "夜は夕方より強い")
	_check(ObjectStates.look_of({"looks": {"winter": {}}}, "", false, "winter", true) == "winter", "夕方の絵が無ければ季節の絵")
	var raw := BattleMap.blank_dict(8, 8)
	raw["season"] = "autumn"
	var map := BattleMap.new()
	# 地図の季節は保存して読み直せる
	var data: Dictionary = load("res://scripts/data_loader.gd").load_all()
	map.setup(raw, data.terrains, data.rules, data.objects)
	_check(map.season == "autumn" and map.to_dict().get("season") == "autumn", "地図の季節を読み書きする")
	# 画面
	var path := "res://data/maps/_test_object_looks.json"
	raw.erase("season")
	raw.objects = [{"id": "street_lamp", "x": 4, "y": 4}]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var squads := [{"team": 0, "leader": "soldier", "troops": [], "x": 0, "y": 7, "facing": [1, 0]},
		{"team": 1, "leader": "soldier", "troops": [], "x": 7, "y": 0, "facing": [-1, 0]}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_looks.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var view = main.view
	var ob: Dictionary = view.sim.map.objects[0]
	var purple := Image.create_empty(24, 48, false, Image.FORMAT_RGBA8)
	purple.fill(Color(0.6, 0.1, 0.9))
	var orange := Image.create_empty(24, 48, false, Image.FORMAT_RGBA8)
	orange.fill(Color(1.0, 0.55, 0.0))
	ob.def = ob.def.duplicate()
	ob.def["looks"] = {"rain": {"_img": purple, "foot": [12, 46]}, "winter": {"_img": orange, "foot": [12, 46]}}
	view.rebuild_batch()
	main.camera.position = view.world(4.5, 4.5, view.renderer.ground_at(4.5, 4.5))
	var counts := []
	for step in [["", "clear"], ["winter", "clear"], ["winter", "rain"]]:
		view.sim.season = step[0]
		view.sim.weather.kind = step[1]
		for k in 4:
			view.advance(0.0)
			await process_frame
		var img: Image = root.get_viewport().get_texture().get_image()
		counts.append([_count(img, Color(0.6, 0.1, 0.9)), _count(img, Color(1.0, 0.55, 0.0))])
	_check(counts[0][0] < 10 and counts[0][1] < 10, "ふだんは元の絵 %s" % str(counts[0]))
	_check(counts[1][1] > 40 and counts[1][0] < 10, "冬になると冬の絵 %s" % str(counts[1]))
	_check(counts[2][0] > 40 and counts[2][1] < 10, "冬でも雨なら雨の絵 %s" % str(counts[2]))
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("物の季節・時間・天気の見た目 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _count(img: Image, want: Color) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if absf(c.r - want.r) < 0.12 and absf(c.g - want.g) < 0.12 and absf(c.b - want.b) < 0.12: n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
