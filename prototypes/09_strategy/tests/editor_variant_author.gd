# 実際の地形メーカーで上面と崖面を別々に編集し、PNGを素材ライブラリに取り込む。
# 色を識別しやすい16枚シートを一時フォルダーで作り、中央の下見でも区別できることを確認。
extends "res://tests/editor_gimp_keys.gd"


# フォームの素材一覧から選び、当該面の候補に追加する。
func add_choice(form, face: String, id: String) -> void:
	var picker: OptionButton = form._faces[face].picker
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			picker.item_selected.emit(i)
			form._faces[face].add.pressed.emit()
			return
	check("素材ライブラリにある絵 " + id, false)


# 全16枚の透明部分を保って着色し、タイルの検査を通る自作の試験用PNGにする。
func import_sample(maker, form, face: String, id: String, color: Color) -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles_iso/grass.png"))
	sheet.convert(Image.FORMAT_RGBA8)
	for y in sheet.get_height():
		for x in sheet.get_width():
			if sheet.get_pixel(x,y).a > 0: sheet.set_pixel(x,y,color)
	var path := temp_dir.path_join(id + ".png")
	sheet.save_png(path)
	var button: Button = form.find_child("VariantImport_" + face, true, false)
	var scroll: ScrollContainer = maker.form.get_parent()
	scroll.ensure_control_visible(button)
	await settle()
	await tap(button.get_global_rect().get_center())
	var file: FileDialog
	for child in maker.get_children():
		if child is FileDialog: file = child
	if file == null:
		check("PNGの取り込み画面を開く", false)
		return
	file.file_selected.emit(path)
	await settle()
	var caption := "上面" if face == "top" else "崖面"
	check(caption + "の候補に取り込んだ素材を追加", maker.draft.get(face + "_variants", []).any(func(entry): return entry.tile == id))
	check(caption + "の素材を現在の世界に登録", FileAccess.file_exists(ed.terrain_library_root.path_join(maker.world).path_join("tiles/" + id + ".png")))


# 下見の上面と崖の中央付近で、実際に表示された候補の色を拾う。
func preview_colors(preview, img: Image) -> Dictionary:
	var colors := {"top":0, "cliff":0}
	var transform: Transform2D = preview.ground.get_global_transform_with_canvas()
	for y in 8:
		for x in 8:
			var h: float = preview._elevation(x + .5, y < 4)
			var point: Vector2i = Vector2i(transform * preview._project(x + .5, y + .5, h))
			var color := img.get_pixelv(point)
			if color.r > .9 and color.b > .9 and color.g < .1: colors.top += 1
			if y == 3:
				var wall: Vector2i = Vector2i(transform * preview._project(x + .5, y + 1, h - 3))
				color = img.get_pixelv(wall)
				if color.r > .35 and color.g > .35 and color.b < .1: colors.cliff += 1
	return colors


# 候補の数・面別の重み・連続を避ける設定と、再読後の描画を調べる。
func author() -> void:
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	ed.set_mode("terrain_maker")
	await settle()
	var maker = ed.terrain_maker
	maker.select_terrain("grass")
	maker.duplicate_terrain()
	var variant = maker.form.variants
	var toggle: Button = variant.find_child("TerrainMakerVariants", true, false)
	var scroll: ScrollContainer = maker.form.get_parent()
	scroll.ensure_control_visible(toggle)
	await settle()
	await tap(toggle.get_global_rect().get_center())
	check("地形のばらつき欄を開く", variant._options.is_visible_in_tree())
	add_choice(variant, "top", "water")
	add_choice(variant, "cliff", "rock")
	await import_sample(maker, variant, "top", "trial_magenta", Color.MAGENTA)
	await import_sample(maker, variant, "cliff", "trial_gold", Color.YELLOW)
	if variant._entries.top.size() < 3 or variant._entries.cliff.size() < 2: return
	var weight: SpinBox = variant._faces.top.rows.get_child(0).get_child(2)
	weight.value = 2
	var cliff_weight: SpinBox = variant._faces.cliff.rows.get_child(1).get_child(2)
	cliff_weight.value = 4
	variant._avoid.button_pressed = true
	var id: String = maker.selected_id
	await tap(maker._save.get_global_rect().get_center())
	maker.select_terrain("dirt")
	maker.select_terrain(id)
	var top: Array = maker.draft.get("top_variants", [])
	var side: Array = maker.draft.get("cliff_variants", [])
	check("上面3枚と重み2:1:1を再読", top.size() == 3 and top[0].tile == "grass" and top[0].weight == 2 and top[1].weight == 1 and top[2].weight == 1)
	check("崖面の重みと連続を避ける指定を再読", side.size() == 2 and side[1].tile == "trial_gold" and side[1].weight == 4 and variant._avoid.button_pressed)
	scroll.ensure_control_visible(variant._avoid)
	await settle()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var colors := preview_colors(maker.preview, img)
	check("8×8の下見で取り込み済み上面と元の絵が混在", colors.top > 0 and colors.top < 64)
	check("下見の崖に取り込み済みの黄色い絵", colors.cliff > 0)
	img.save_png("user://task-112-variants.png")
	var row: HBoxContainer = variant._faces.top.rows.get_child(2)
	(row.get_child(3) as Button).pressed.emit()
	check("上面の候補を外しても崖の候補を保つ", maker.draft.top_variants.size() == 2 and maker.draft.cliff_variants.size() == 2)


# 一時の世界に素材を保存し、専用の地形で実画面を検査する。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-art-variants-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	await author()
	ed.queue_free()
	await settle()
	print("地形の絵の編集：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
