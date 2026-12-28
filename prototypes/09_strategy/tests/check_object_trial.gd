# 物を作るの「試しの戦場」：地図の作り方・保存前の定義の受け渡し・戦闘で壊れる・当たりの見える化（画面あり）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Trial := preload("res://scripts/editor/object_trial.gd")
const Data := preload("res://scripts/data_loader.gd")
const Library := preload("res://scripts/library.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://library/共通/library.json"))
	var defs: Dictionary = Library.load_objects()
	var house: Dictionary = lib.objects.town_house_red.duplicate(true)
	house["height"] = 9   # 保存前の変更
	house["states"] = {"broken": {"cells": [[0, 0], [1, 0], [0, 1], [1, 1], [2, 1]]}}
	var m := Trial.build("town_house_red", house, {"ground": "steps", "time": "night", "weather": "rain", "layout": "row", "damage": "fast"},
		defs, Library.ROOT, "共通")
	_check(m.objects.size() == 3 and m.objects.all(func(o): return o.id == "town_house_red" and o.team == 1), "三つ並べ、体力のある物は赤の持ち物")
	_check(m.gimmicks.has("trial_night") and m.gimmicks.has("trial_damage") and m.weather == "rain", "夜・被害・雨")
	_check((m.gimmick_scripts.trial_damage.tracks as Array).size() == 3, "被害は物ごと")
	_check(String(m.height[0]).substr(0, 2) == "04" and String(m.height[0]).substr(2 * 21, 2) != "04", "段差の地面")
	var stack := Trial.build("town_house_red", house, {"layout": "stack"}, defs, Library.ROOT, "共通")
	_check(stack.objects.size() == 2 and stack.objects[0].id == Trial.stand_id(defs) and Trial.stand_id(defs) != "", "重ねるときは台を先に置く（%s）" % Trial.stand_id(defs))
	var many := Trial.build("town_house_red", house, {"layout": "many", "time": "evening", "season": "winter"}, defs, Library.ROOT, "共通")
	_check(many.objects.size() >= 12 and many.season == "winter" and many.gimmicks.has("trial_night"), "たくさん並べる・夕方・冬（%d 個）" % many.objects.size())
	var cells := {}
	for o in many.objects:
		for dy in 2:
			for dx in 2: cells[Vector2i(int(o.x) + dx, int(o.y) + dy)] = true
	_check(cells.size() == many.objects.size() * 4, "たくさん並べても物どうしが重ならない")
	var water := Trial.build("town_house_red", house, {"ground": "water"}, defs, Library.ROOT, "共通")
	_check(water.terrain_palette.has("w") and String(water.terrain[8]).contains("w"), "まわりが水")
	# 保存前の定義の受け渡し
	var copy := m.duplicate(true)
	var preview := Data.take_preview_objects(copy)
	_check(preview.has("town_house_red") and int(preview.town_house_red.height) == 9 and preview.town_house_red.world == "共通", "保存前の定義を戦闘で使える形にする")
	_check(not copy.has(Data.PREVIEW_OBJECTS_KEY) and not copy.has("_preview_root"), "地図からは取り除く")
	_check(Data.take_preview_objects({"_preview_objects": "x"}).is_empty(), "形が違えば何もしない")
	# 戦闘：すぐ壊す（定義は保存前のものを使う）
	var data := Data.load_all()
	var objects: Dictionary = data.objects.duplicate()
	objects.merge(preview, true)
	var plain := Trial.build("town_house_red", house, {"damage": "fast"}, defs, Library.ROOT, "共通")
	Data.take_preview_objects(plain)
	var map := BattleMap.new()
	map.setup(plain, data.terrains, data.rules, objects)
	_check(int(map.object_height(map.objects[0])) == 9, "地図は保存前の高さ")
	var gimmicks := Data.load_gimmicks(plain.gimmicks, plain.gimmick_scripts)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 15, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 20, "y": 15, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim = load("res://scripts/battle_sim.gd").new()
	sim.setup(map, stage, data.units, data.rules, 3, gimmicks, data.effects, data.move_types)
	for i in 400:
		sim.step()
		if String(map.objects[0].get("state", "")) == "broken": break
	_check(String(map.objects[0].get("state", "")) == "broken", "すぐ壊すで壊れる")
	_check(map.object_cells(map.objects[0]).size() == 5, "壊れた後の占めるマスも保存前の定義")
	# 画面：当たりの見える化
	plain.erase("gimmick_scripts")
	plain.erase("gimmicks")
	var path := "res://data/maps/_test_object_trial.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(plain))
	f.close()
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_trial.json", "squads": stage.squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var view = main.view
	_check(view.show_collision and view.collision_layer.visible, "試しの戦場では当たりを最初から出す")
	main.camera.position = view.world(11, 9, view.renderer.ground_at(11, 9))
	main.camera.zoom = Vector2(2, 2)
	for k in 6:
		view.advance(0.0)
		await process_frame
	var with_layer := _count(root.get_viewport().get_texture().get_image())
	view.set_collision(false)
	for k in 3:
		view.advance(0.0)
		await process_frame
	var without := _count(root.get_viewport().get_texture().get_image())
	_check(with_layer > without + 40, "当たりの赤と描く順の点が見える（%d → %d）" % [with_layer, without])
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("試しの戦場：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 赤（通れない）と紫（描く順の点）の画素
func _count(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if (c.r > 0.55 and c.g < 0.35 and c.b < 0.35) or (c.r > 0.7 and c.b > 0.8 and c.g < 0.45): n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
