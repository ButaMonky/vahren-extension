# 物の表示の確認用の写真を撮る（Windows など手元の環境で目で確かめるため）。試験としても回る。
#   煙の子・夜だけの明かり・縦書きで傾けた看板・冬の姿と冬の壊れた姿を持つ物を「試しの戦場」の地図に並べ、
#   昼・夕方・夜・冬・燃える・壊れる を本物の戦闘画面で撮り、user://object_qa/ に PNG と見どころの一覧を書く。
#   手元での回し方は docs/object-qa.md。
extends SceneTree

const Trial := preload("res://scripts/editor/object_trial.gd")
const Library := preload("res://scripts/library.gd")

const OUT := "user://object_qa"
var passed := 0
var failed := 0
var notes: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var out_abs := ProjectSettings.globalize_path(OUT)
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://library/共通/library.json"))
	var defs: Dictionary = Library.load_objects()
	var house: Dictionary = lib.objects.town_house_red.duplicate(true)
	house["name"] = "確認用の家"
	house["children"] = [
		{"effect": "smoke", "dx": 0.3, "dy": -0.3, "lift": 40, "when": "working"},
		{"id": "street_lamp", "dx": 1.2, "dy": 0.0, "when": "night"}]
	house["sign"] = {"text": "宿屋", "vertical": true, "angle": 12, "offset": [0, -64], "size": 14, "color": "#ffdd00"}
	# 冬の姿・冬の壊れた姿：木の絵を白っぽくした絵を、その場で作る（素材は増やさない）
	var tree: Dictionary = defs.get("tree_round", {})
	var winter_path := out_abs.path_join("_winter_tree.png")
	var broken_path := out_abs.path_join("_winter_fallen.png")
	if tree.get("_img") is Image:
		var w: Image = (tree._img as Image).duplicate()
		for y in w.get_height():
			for x in w.get_width():
				var c := w.get_pixel(x, y)
				if c.a > 0.1: w.set_pixel(x, y, c.lerp(Color(0.95, 0.97, 1.0, c.a), 0.7))
		w.save_png(winter_path)
		var fallen := Image.create_empty(36, 14, false, Image.FORMAT_RGBA8)
		fallen.fill(Color(0.45, 0.3, 0.2))
		fallen.fill_rect(Rect2i(0, 0, 36, 5), Color(0.95, 0.97, 1.0))
		fallen.save_png(broken_path)
	var scenes := [
		["01_昼_看板と煙", {"time": "day", "layout": "many"}, "看板の文字が手前の家に隠れること。煙が煙突から出ること。家が欠けないこと。"],
		["02_夕方", {"time": "evening", "layout": "many"}, "少し暗くなり、明かりはまだ点かないこと。"],
		["03_夜_明かり", {"time": "night", "layout": "many"}, "明かりが点き、重なっても真っ白にならないこと。煙は暗くても見えること。"],
		["04_冬", {"time": "day", "season": "winter", "layout": "many"}, "家は冬の絵が無いのでふだんの絵のまま。木は白い冬の絵。"],
		["05_燃える", {"time": "day", "layout": "many", "damage": "slow"}, "家が燃え、火と煙が出ること。看板は燃えている間は残る。"],
		["06_壊れる", {"time": "day", "season": "winter", "layout": "many", "damage": "fast"}, "家が壊れて瓦礫になり、看板と煙が消えること。左手前の木は冬の壊れた姿（白い雪の乗った丸太）になる。家が一部だけ壊れた途中で周りの家が四角く欠けるのは描画本体の不具合で、#3032 に知らせてある。"],
	]
	var index: Array[String] = ["物の表示の確認写真（%s）" % Time.get_datetime_string_from_system(), ""]
	for scene in scenes:
		var result: Dictionary = await _capture(scene[0], house, scene[1], defs, winter_path, broken_path)
		index.append("%s.png / %s_近く.png：%s" % [scene[0], scene[0], scene[2]])
		index.append("  物 %d・子の煙 %d・状態 %s" % [result.objects, result.effects, str(result.states)])
	index.append("")
	index.append_array(notes)
	var f := FileAccess.open(OUT.path_join("見どころ.txt"), FileAccess.WRITE)
	f.store_string("\n".join(index) + "\n")
	f.close()
	print("写真の場所：", out_abs)
	print("物の表示の確認写真　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _capture(name: String, house: Dictionary, options: Dictionary, defs: Dictionary, winter_path: String, broken_path: String) -> Dictionary:
	var m := Trial.build("town_house_red", house, options, defs, Library.ROOT, "共通")
	# 木（冬の姿つき）を手前の角に足す
	var tree: Dictionary = (defs.get("tree_round", {}) as Dictionary).duplicate()
	for k in tree.keys():
		if String(k).begins_with("_"): tree.erase(k)
	tree["hp"] = 40
	tree["looks"] = {"winter": {"image": winter_path, "foot": tree.get("foot", [16, 37]), "broken": {"image": broken_path, "foot": [18, 10]}}}
	(m[preload("res://scripts/data_loader.gd").PREVIEW_OBJECTS_KEY] as Dictionary)["tree_round"] = tree
	m.objects.append({"id": "tree_round", "x": 1, "y": 16, "team": 1})
	if options.get("damage", "none") != "none":
		# 木も壊す（冬の壊れた姿を見る）
		var dmg: Dictionary = m.gimmick_scripts.trial_damage
		(dmg.tracks as Array).append({"type": "hazard", "dps": 400.0, "shape": "circle", "center": [1.5, 16.5], "radius": 0.6, "t0": 2.0, "t1": 120.0})
	var path := "res://data/maps/_object_qa_capture.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var squads := [{"team": 0, "leader": "soldier", "troops": [], "x": 0, "y": 17, "facing": [1, 0], "hold": true},
		{"team": 1, "leader": "soldier", "troops": [], "x": 21, "y": 0, "facing": [-1, 0], "hold": true}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "qa", "name": "qa", "map": "maps/_object_qa_capture.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var view = main.view
	view.set_collision(false)
	main.camera.position = view.world(11, 9, view.renderer.ground_at(11, 9))
	main.zoom_i = 0   # 全体
	main._apply_zoom()
	# 壊す場面は、壊れるまで進める（速さを上げる）
	var wait := 40
	if options.get("damage", "none") == "fast": wait = 120
	elif options.get("damage", "none") == "slow": wait = 140
	if options.get("damage", "none") != "none": main.speed_i = 3   # ×8
	for k in wait: await process_frame
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT.path_join(name + ".png")))
	main.zoom_i = 2   # 近く（3倍）
	main._apply_zoom()
	main.camera.position = view.world(9, 8, view.renderer.ground_at(9, 8))
	for k in 8: await process_frame
	var near: Image = root.get_viewport().get_texture().get_image()
	near.save_png(ProjectSettings.globalize_path(OUT.path_join(name + "_近く.png")))
	var states := {}
	for ob in view.sim.map.objects: states[String(ob.get("state", "normal"))] = int(states.get(String(ob.get("state", "normal")), 0)) + 1
	var result := {"objects": view.sim.map.objects.size(), "effects": view.sim.map.child_effects.size(), "states": states}
	var houses: int = view.sim.map.objects.filter(func(o: Dictionary) -> bool: return o.id == "town_house_red").size()
	_check(houses >= 12 and int(result.effects) == houses, "%s：家 %d 軒すべてに煙の子" % [name, houses])
	if name.begins_with("01"):
		_check(_count(near, Color(1.0, 0.87, 0.0), 0.15) > 40, "%s：看板の文字が見える" % name)
	if name.begins_with("03"):
		var white := _count(img, Color(1, 1, 1), 0.06)
		_check(white < img.get_width() * img.get_height() / 200, "%s：明かりが重なっても真っ白にならない（白 %d 画素）" % [name, white])
	if name.begins_with("06"):
		_check(int(states.get("broken", 0)) >= 1, "%s：壊れる（%s）" % [name, str(states)])
	main.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return result


func _count(img: Image, want: Color, tol: float) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if absf(c.r - want.r) < tol and absf(c.g - want.g) < tol and absf(c.b - want.b) < tol: n += 1
	return n


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print("OK " if ok else "NG ", label)
