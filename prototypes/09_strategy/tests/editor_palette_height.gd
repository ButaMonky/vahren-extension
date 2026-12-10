# #746：地形・物のパレットの高さが段の途中で切れず、境目のドラッグで1段ずつ変わり、次に開いても同じ。
extends "res://tests/editor_paint_engine.gd"

var settings_path := ""


func drag_handle(palette: Control, dy: float) -> void:
	var handle: Control = palette.find_child("PaletteResize", true, false)
	var start := handle.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = start
	press.position = start
	root.warp_mouse(start)
	await settle()
	palette._resize_input(press, handle)
	root.warp_mouse(start + Vector2(0, dy))
	await settle()
	var move := InputEventMouseMotion.new()
	move.global_position = start + Vector2(0, dy)
	palette._resize_input(move, handle)
	var release := press.duplicate()
	release.pressed = false
	palette._resize_input(release, handle)
	await settle()


func open_editor() -> void:
	await start_editor()
	await fresh_map()


func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("palette-height-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await open_editor()
	var wb = ed._height_ui
	settings_path = wb.settings.storage_path
	var saved_settings := FileAccess.get_file_as_bytes(settings_path) if FileAccess.file_exists(settings_path) else PackedByteArray()
	var had_settings := FileAccess.file_exists(settings_path)
	wb.settings.palette_heights.clear()
	for pair in [[wb.palette_view, "terrain"], [wb.object_palette_view, "object"]]:
		var palette: Control = pair[0]
		var name: String = pair[1]
		ed.set_mode("object" if name == "object" else "terrain")
		await settle()
		var scroll: ScrollContainer = palette.scroll
		var row: float = palette.tile_height() + palette.ROW_GAP
		check(name + "：2段の高さは段の途中で切れない", is_equal_approx(palette.rows_height(2), 2 * palette.tile_height() + palette.ROW_GAP))
		scroll.custom_minimum_size.y = palette.rows_height(2)
		await drag_handle(palette, row * 1.4)
		check(name + "：下へ約1.4段ぶんドラッグすると3段", is_equal_approx(scroll.custom_minimum_size.y, palette.rows_height(3)))
		check(name + "：離したら段の数を覚える", wb.settings.palette_heights.get(name) == 3)
		await drag_handle(palette, -row * 5)
		check(name + "：上へ引いても1段より低くならない", is_equal_approx(scroll.custom_minimum_size.y, palette.rows_height(1)))
		await drag_handle(palette, row * 2.2)
		check(name + "：1段から2段ぶん下げると3段", is_equal_approx(scroll.custom_minimum_size.y, palette.rows_height(3)))
	var stored = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
	check("設定のファイルに段の数が残る", stored is Dictionary and stored.get("palette_heights", {}).get("object") == 3.0)
	ed.queue_free()
	await settle()
	await open_editor()
	wb = ed._height_ui
	check("開き直すと物のパレットは3段の高さ", is_equal_approx(wb.object_palette_view.scroll.custom_minimum_size.y, wb.object_palette_view.rows_height(3)))
	check("開き直すと地形のパレットも3段の高さ", is_equal_approx(wb.palette_view.scroll.custom_minimum_size.y, wb.palette_view.rows_height(3)))
	ed.queue_free()
	await settle()
	if had_settings:
		var restore := FileAccess.open(settings_path, FileAccess.WRITE)
		restore.store_buffer(saved_settings)
		restore.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	DirAccess.remove_absolute(temp_dir)
	print("パレットの高さ：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
