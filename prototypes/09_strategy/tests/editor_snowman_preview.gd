# 配置画面のボタンと地図のクリックで破壊を試す。左右両方の絵が変わり、編集履歴・地図が維持されることを確かめる。
extends "res://tests/editor_split_overlays.gd"

# 同じセルを真上と斜めに投影して、実際に画面に出た雪だるまを切り出す。
func sample_images(cell: Vector2i) -> Dictionary:
	await RenderingServer.frame_post_draw
	var screen := root.get_texture().get_image()
	var images := {}
	for kind in ["top","iso"]:
		var center := Vector2i(pixel(cell,kind))
		images[kind] = screen.get_region(Rect2i(center-Vector2i(48,92),Vector2i(96,116))).get_data()
	return images


func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	root.grab_focus()
	await settle()
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	var cell := Vector2i(15,12)
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(true)
	ed.split_view.activate_kind("top")
	ed.set_zoom_scale(3.0)
	ed.look_at_cell(Vector2(cell)+Vector2.ONE*0.5)
	await settle()
	# 置く物は左の物のパレットで選ぶ。パレットのボタンの選択処理を通す。
	ed._height_ui.object_palette.add("snowman_sample")
	await settle()
	var snow_tile: Button = ed.find_child("ObjectPaletteTile_snowman_sample",true,false)
	if snow_tile != null:
		snow_tile.pressed.emit()
		await settle()
	var preview: Button = ed._quick_bar.find_child("ObjectBreakPreview",false,false)
	check("雪だるまに破壊を試すボタンがある",preview != null and tool.current == "snowman_sample")
	if preview == null:
		await finish("雪だるまの配置画面")
		return
	await tap(preview.get_global_rect().get_center())
	check("上のボタンから破壊の下見を開く",tool.mode == tool.Mode.BREAK_PREVIEW)
	var pos := pixel(cell,"top")
	await motion(pos,root.get_mouse_position())
	for i in 12:
		if ed._hover == cell: break
		root.warp_mouse(pos)
		await settle()
	check("下見する空きマスを指した",ed._hover == cell)
	var standing := await sample_images(cell)
	var object_count: int = ed.map.objects.size()
	var history_count: int = ed.history._past.size()
	var dirty: bool = ed.dirty
	await tap(pos)
	await create_timer(0.95).timeout
	check("クリックしたマスで再生した",tool._break_cell == cell)
	var fallen := await sample_images(cell)
	for kind in ["top","iso"]:
		check(kind+"に立ち姿から潰れた絵への変化が映る",standing[kind] != fallen[kind])
	check("地図・編集履歴を維持",ed.map.objects.size()==object_count and ed.history._past.size()==history_count and ed.dirty==dirty)
	await key(KEY_ESCAPE)
	check("Escで配置に復帰",tool.mode == tool.Mode.PLACE)
	await finish("雪だるまの配置画面")
