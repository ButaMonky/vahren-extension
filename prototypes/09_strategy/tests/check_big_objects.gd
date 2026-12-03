# 広い建物とユニットの前後の試験（画面あり）。
# 横長の建物（長屋 3×2）の手前の角のそばのユニットが隠れないこと、建物の奥のユニットは影絵になることを確かめる。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
var ok := 0
var ng := 0

func check(label: String, cond: bool) -> void:
	if cond: ok += 1
	else:
		ng += 1
		print("NG ", label)

# ユニットの服の青（影絵ではない色）の画素を、足元のまわりで数える
func blue_count(img: Image, at: Vector2) -> int:
	var n := 0
	for y in range(int(at.y) - 90, int(at.y) + 10):
		for x in range(int(at.x) - 40, int(at.x) + 40):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			var c := img.get_pixel(x, y)
			if c.b > 0.6 and c.r < 0.35 and c.g < 0.55 and c.b > c.g + 0.25: n += 1
	return n

func _initialize() -> void:
	var m := BattleMap.blank_dict(30, 30)
	m["objects"] = [{"id": "town_row", "x": 10, "y": 10}, {"id": "town_hall", "x": 18, "y": 18}]
	var path := "res://data/maps/_test_big_objects.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	# 長屋は x 10..12・y 10..11。手前の面は y = 12（南西の面）と x = 13（南東の面）
	var spots := {
		"front_left_end": Vector2(10.2, 12.15),   # 南西の面の左端のすぐ手前（真ん中の奥行きより小さい）
		"behind": Vector2(12.4, 9.7),             # 北の面の右寄りのすぐ奥（真ん中の奥行きより大きい）
		"open": Vector2(5.0, 5.0),                # 何もない所（くらべる見本）
		"hall_behind": Vector2(19.5, 17.3),       # 役所の奥
	}
	var squads: Array = []
	for k in spots:
		squads.append({"team": 0, "leader": "knight", "troops": [], "x": spots[k].x, "y": spots[k].y, "facing": [1, 0]})
	squads.append({"team": 1, "leader": "soldier", "troops": [], "x": 28, "y": 2, "facing": [-1, 0]})
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_big_objects.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var view = main.view
	main.camera.position = view.world(12, 12, view.renderer.ground_at(12, 12))
	main.camera.zoom = Vector2(2, 2)
	for k in 12:
		view.advance(0.0)
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	# 論理座標だけでなく、表示倍率を掛けた画像上の座標で測る。
	var xf: Transform2D = root.get_final_transform() * root.get_canvas_transform()
	var count := {}
	for k in spots:
		var p: Vector2 = spots[k]
		count[k] = blue_count(img, xf * view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y)))
	print("青の画素：", count)
	check("何もない所のユニットは見える", count.open > 40)
	check("横長の建物の手前の角のそばのユニットは隠れない", count.front_left_end >= count.open * 0.8)
	check("横長の建物の奥のユニットは隠れる（影絵）", count.behind < count.open * 0.3)
	check("役所の奥のユニットは隠れる（影絵）", count.hall_behind < count.open * 0.3)
	check("C++ に描く順番を変える関数がある", view.batcher.has_method("set_last_static_order"))
	if OS.get_environment("SHOT") != "": img.save_png("/tmp/big_objects.png")
	print("広い建物の前後の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
