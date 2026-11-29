# 表示設定と地形作成画面を操作し、通常画面と二画面に出た画素を照合する。
extends "res://tests/editor_gimp_keys.gd"

const CELL := Vector2(12.5, 10.5)


func select_item(control: OptionButton, value: String) -> void:
	var index := -1
	for i in control.item_count:
		if control.get_item_metadata(i) == value: index = i
	check("絵の候補がある " + value, index >= 0)
	if index < 0: return
	await tap(control.get_global_rect().get_center())
	await press_item(control.get_popup(), index)


func open_maker() -> void:
	var bar = ed._mode_tabs
	await tap(bar.get_global_transform_with_canvas() * bar.get_tab_rect(6).get_center())


func configure_art() -> void:
	await open_maker()
	var maker = ed.terrain_maker
	maker.select_terrain("rock")
	var form = maker.form
	await tap(form.can_cover.get_global_rect().get_center())
	await select_item(form.cliff_tile, "sand")
	await tap(maker._save.get_global_rect().get_center())
	check("岩の崖の面と覆いの許可を世界に保存", ed.map.terrain_defs.rock.get("cliff_tile") == "sand" and ed.map.terrain_defs.rock.get("can_cover", false))
	maker.select_terrain("snow")
	await tap(form.lip_enabled.get_global_rect().get_center())
	await select_item(form.lip_tile, "grass")
	await tap(maker._save.get_global_rect().get_center())
	check("雪原の縁の飾りを世界に保存", ed.map.terrain_defs.snow.get("lip_tile") == "grass" and ed.map.terrain_defs.snow.get("lip_enabled", false))


# 表示を比べるマスの手前だけに段差を作り、すぐ左には滑らかな坂を置く。
func map_sample(with_side: bool, with_cover: bool, water := false) -> void:
	var raw := ed.BattleMap.blank_dict(24, 20)
	raw.version = 2
	raw.terrain_palette.w = "water"
	raw.cover = []
	raw.side = []
	for y in 20:
		var row := ""
		var ground := ""
		for x in 24:
			var high := x >= 8 and x <= 13 and y >= 7 and y <= 10
			var slope := x >= 5 and x < 8 and y >= 7 and y <= 10
			var height := 20 if high else (4 + x - 4 if slope else 4)
			row += "%02x" % height
			ground += "w" if water and high else "g"
			if high or slope:
				if with_cover: raw.cover.append([y * 24 + x, "snow"])
				if with_side: raw.side.append([y * 24 + x, "rock"])
		raw.height[y] = row
		raw.terrain[y] = ground
	ed.replace_map(raw, false)
	ed.set_mode("terrain")
	ed.set_view_mode("iso")
	ed.camera.zoom = Vector2(2, 2)
	ed.look_at_cell(CELL)
	ed.camera.force_update_scroll()
	ed.view.show_grid = false
	await settle()
	await RenderingServer.frame_post_draw


func screen_point(point: Vector2, h: float, kind: String) -> Vector2i:
	if ed.split_view.enabled:
		var pane = ed.split_view.pane(kind)
		return Vector2i(pane.get_global_transform_with_canvas() * pane.project(point, h))
	return Vector2i(ed.get_canvas_transform() * ed.to_screen(point.x, point.y, h))


func sample(img: Image, point: Vector2, h: float, kind := "iso") -> Color:
	var pos := screen_point(point, h, kind)
	return img.get_pixelv(pos) if Rect2i(Vector2i.ZERO, img.get_size()).has_point(pos) else Color.MAGENTA


func picture(split: bool) -> Image:
	ed.split_view.set_enabled(split)
	if split: ed.split_view.activate_kind("iso")
	ed.look_at_cell(CELL)
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func verify_faces(split: bool) -> void:
	ed.split_view.set_enabled(false)
	await map_sample(false, true)
	var before := await picture(split)
	var face := sample(before, Vector2(12.5, 11), 13)
	var ramp := sample(before, Vector2(6.5, 8.5), 6)
	var lip := sample(before, Vector2(12.5, 11), 19)
	ed.split_view.set_enabled(false)
	await map_sample(true, true)
	var after := await picture(split)
	var painted := sample(after, Vector2(12.5, 11), 13)
	check("崖にだけ岩へ指定した絵が出る 二画面=%s" % split, face != painted and painted != Color.MAGENTA)
	check("坂の内部は崖を塗っても同じ 二画面=%s" % split, ramp == sample(after, Vector2(6.5, 8.5), 6))
	check("雪の草飾りは崖の絵を変えても残る 二画面=%s" % split, lip == sample(after, Vector2(12.5, 11), 19) and lip.g > lip.r)
	if split: after.save_png("user://cover-side.png")
	else:
		await map_sample(true, false, true)
		var liquid := await picture(false)
		check("液体の崖に明示した絵が滝に隠れない", sample(liquid, Vector2(12.5, 11), 13) == painted)


func verify_top() -> void:
	ed.split_view.set_enabled(false)
	ed.set_view_mode("top")
	ed.look_at_cell(CELL)
	var settings = ed._height_ui.settings
	var picker: OptionButton = settings.find_child("TopTerrainSurface",true,false)
	for split in [false, true]:
		ed.split_view.set_enabled(split)
		ed.look_at_cell(CELL)
		for index in [0, 1, 2]:
			settings.popup_centered()
			await settle()
			picker.show_popup()
			await press_item(picker.get_popup(), index)
			settings.hide()
			await settle()
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var painted := sample(img, CELL, 20, "top")
			var empty := sample(img, Vector2(15.5, 10.5), 4, "top")
			var grass := Color(ed.map.terrain_defs.grass.color)
			var snow := Color(ed.map.terrain_defs.snow.color)
			var want := grass if index == 1 else snow
			check("真上の色 %s 二画面=%s" % [picker.get_item_text(index),split], painted.to_html(false) == want.to_html(false))
			var empty_want := preload("res://scripts/editor/top_view.gd").NO_COVER if index == 2 else grass
			check("覆いがないマスの色 %s 二画面=%s" % [picker.get_item_text(index),split], empty.to_html(false) == empty_want.to_html(false))


func _initialize() -> void:
	temp_dir = OS.get_temp_dir().path_join("vahren-cover-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	ed = BattleProbe.new()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.files.recent_path = temp_dir.path_join("recent.json")
	ed.files.backup_dir = temp_dir.path_join("backups")
	ed._height_ui.settings.storage_path = temp_dir.path_join("settings.json")
	root.add_child(ed)
	await settle()
	for id in ["snow", "grass", "woodland_05", "volcano_01", "wetland_07"]:
		check(id + " は最初から覆いにできる", ed.map.terrain_defs[id].get("can_cover", false))
	ed.set_mode("terrain")
	await settle()
	await configure_art()
	await verify_faces(false)
	await verify_faces(true)
	await verify_top()
	ed.queue_free()
	await settle()
	print("覆いと崖の面の画面試験：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
