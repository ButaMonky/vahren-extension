# 地形180種類の読み書き・スポイト・筆と取り消しを画面付きで確かめる。
extends SceneTree

func _initialize() -> void:
	call_deferred("run")

# 4方向それぞれで隣接規則が効き、同じ草地だけでは色が付かないことを調べる。
func check_edges(ed) -> bool:
	var painter = preload("res://scripts/terrain_edges.gd").new()
	painter.setup(Vector2i(32,16))
	var model: Dictionary = ed.BattleMap.blank_dict(3,3)
	model.terrain_palette = {"g":"grassland_01","s":"desert_01"}
	model.terrain = ["ggg","ggg","ggg"]
	ed._open_dict(model)
	var base := Image.create_empty(96,48,false,Image.FORMAT_RGBA8)
	base.fill(Color.WHITE)
	var same := base.duplicate()
	painter.paint(same,ed.map,0,Vector2i(32,16))
	if same.get_data()!=base.get_data(): return false
	for dir: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var n: int = ed.map.idx(Vector2i.ONE+dir)
		ed.map.terrain[n]="desert_01"
		var img := base.duplicate()
		painter.paint(img,ed.map,0,Vector2i(32,16))
		if img.get_region(Rect2i(32,16,32,16)).get_data()==base.get_region(Rect2i(32,16,32,16)).get_data():
			return false
		ed.map.terrain[n]="grassland_01"
	return true


func run() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 5: await process_frame
	ed._open_path("res://data/maps/terrain_gallery.json")
	var expected: Array = Array(ed.map.terrain).duplicate()
	var before: Dictionary = ed.map.to_dict()
	if before.terrain_palette.size()!=180: quit(2); return
	var path := "user://terrain_180_roundtrip.json"
	ed._save(path)
	ed._open_path(path)
	if expected != Array(ed.map.terrain): quit(3); return
	ed._select_tool(0)
	var brush = ed.tools[0]
	brush.pick(Vector2i(28,35))
	if brush.current != "blight_10" or not brush._buttons.has(brush.current): quit(4); return
	print("確認済み：180種類・全1080マスが保存後も一致。最後の素材をスポイトで選択。")
	ed.zoom_i=0
	ed._apply_zoom()
	ed.look_at_cell(Vector2(15,18))
	ed.begin_edit()
	brush.apply([Vector2i(0,0)] as Array[Vector2i])
	ed.end_edit()
	if ed.map.terrain[0] != "blight_10": quit(5); return
	ed._undo_redo(ed._undo, ed._redo, true)
	if ed.map.terrain[0] != expected[0]: quit(6); return
	print("確認済み：地形の塗り替えと取り消し。")
	ed._open_path("res://data/maps/terrain_gallery.json")
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size()>0 else "user://"
	await snap(out.path_join("terrain-gallery-editor.png"))
	ed._open_path("res://data/maps/terrain_edges_demo.json")
	ed._select_tool(0)
	brush.pick(Vector2i(13,13))
	ed.zoom_i=1
	ed._apply_zoom()
	ed.look_at_cell(Vector2(13,13))
	await snap(out.path_join("terrain-boundaries-editor.png"))
	if not check_edges(ed): quit(7); return
	print("確認済み：同種の草地には縁なし、砂に接した四方向には縁あり。")
	quit(0)

func snap(path: String) -> void:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	print("撮影 ", path, " ",root.get_texture().get_image().save_png(path))
