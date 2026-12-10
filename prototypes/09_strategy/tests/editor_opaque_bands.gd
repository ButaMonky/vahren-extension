# #770：どのモードでも、上の帯・タブ・左右の欄の後ろに地図が透けないことを確かめる。
# 地図を出した画面と、地図を隠した画面で、帯と欄の画素が同じなら透けていない。（xvfb-run で動かす）
extends "res://tests/editor_menu_merge.gd"

const MODES_TO_CHECK := ["terrain", "height", "object", "region", "gimmick", "assets"]


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-770-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	if DisplayServer.get_name() == "headless":
		print("画面のある環境（xvfb-run）で動かしてください")
		quit(1)
		return
	ed.replace_map(preload("res://scripts/data_loader.gd").load_json("res://data/maps/castle.json"), false)
	await settle()
	for mode_id in MODES_TO_CHECK:
		ed.set_mode(mode_id)
		ed.view.visible = true
		var with_map := await capture()
		ed.view.visible = false
		var without_map := await capture()
		ed.view.visible = true
		if OS.get_environment("VAHREN_770_DUMP") != "":
			with_map.save_png("/tmp/b770_%s_a.png" % mode_id)
			without_map.save_png("/tmp/b770_%s_b.png" % mode_id)
		for pair in band_rects():
			var diff := differing_pixels(with_map, without_map, pair[1])
			check("%s：%s に地図が透けない（違う画素 %d）" % [mode_id, pair[0], diff], diff == 0)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("帯が不透明の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func capture() -> Image:
	for i in 6:
		await process_frame
	return root.get_viewport().get_texture().get_image()


# 地図の表示欄より上の帯（メニュー・地図のタブ・モードのタブ・道具の帯）、左右の欄、下の窓。
func band_rects() -> Array:
	var rects := []
	var top_end := 0.0
	for band: Control in [ed._map_tabs, ed._mode_tabs.get_parent(), ed._quick_bar.get_parent()]:
		if band.is_visible_in_tree():
			top_end = maxf(top_end, band.get_global_rect().end.y)
	rects.append(["上の帯", Rect2(0, 0, 1920, top_end)])
	for pair in [["左の欄", ed._tool_strip.get_parent()], ["右の欄", ed._inspector], ["下の窓", ed._bottom_dock]]:
		var panel: Control = pair[1]
		if panel.is_visible_in_tree():
			rects.append([pair[0], panel.get_global_rect()])
	return rects


func differing_pixels(a: Image, b: Image, area: Rect2) -> int:
	var count := 0
	var r := Rect2i(area).intersection(Rect2i(0, 0, a.get_width(), a.get_height()))
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				count += 1
	return count
