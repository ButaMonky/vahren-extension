# 定義の above（ユニットや物より手前に描く物。立ちのぼる煙など）と ghost の描き方を画面で確かめる（画面あり）。
# 枯れ木のすぐ手前に立つユニットは、ふだんは木より手前に見え、above の木なら木に隠れる。
extends SceneTree
const BattleMap := preload("res://scripts/battle_map.gd")
func blue_count(img: Image, at: Vector2) -> int:
	var n := 0
	for y in range(int(at.y) - 90, int(at.y) + 10):
		for x in range(int(at.x) - 40, int(at.x) + 40):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			var c := img.get_pixel(x, y)
			if c.b > 0.6 and c.r < 0.35 and c.g < 0.55 and c.b > c.g + 0.25: n += 1
	return n
func run(above: bool) -> int:
	var m := BattleMap.blank_dict(30, 30)
	m["objects"] = [{"id": "tree_dead", "x": 11, "y": 11}]
	var path := "res://data/maps/_test_object_above.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://library/共通/library.json"))
	var squads := [{"team": 0, "leader": "knight", "troops": [], "x": 11.75, "y": 11.95, "facing": [1, 0]},
		{"team": 1, "leader": "soldier", "troops": [], "x": 28, "y": 2, "facing": [-1, 0]}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_above.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	if above:
		for ob in main.sim.map.objects:
			ob.def = ob.def.duplicate()
			ob.def["above"] = true
			ob.def["ghost"] = true
		main.view.rebuild_batch()
	var view = main.view
	main.camera.position = view.world(12, 12, view.renderer.ground_at(12, 12))
	main.camera.zoom = Vector2(2, 2)
	for k in 12:
		view.advance(0.0)
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var xf: Transform2D = root.get_final_transform() * root.get_canvas_transform()
	var p: Vector2 = xf * view.world(11.75, 11.95, view.renderer.ground_at(11.75, 11.95))
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return blue_count(img, p)
func _initialize() -> void:
	var a := await run(false)
	var b := await run(true)
	var ok := a > 100 and b * 2 < a
	if not ok: print("NG 手前に描く物：ふだん %d・above %d" % [a, b])
	print("手前に描く物の試験：成功 %d、失敗 %d（青の画素 ふだん %d・above %d）" % [int(ok), int(not ok), a, b])
	quit(int(not ok))
