# 平らな段付きの湖岸を真上と斜めから囲み、選ばれた全マスを湖の形と照合する。
# 分類と種類で結果が変わる地図、高さモードとの切り替えも確かめる。
extends "res://tests/editor_gimp_keys.gd"

const CORNERS := [Vector2i(10, 11), Vector2i(21, 11), Vector2i(21, 16), Vector2i(10, 16)]


func lake(cell: Vector2i) -> bool:
	var north := 9 if cell.x >= 13 and cell.x <= 17 else 11
	return cell.x >= 10 and cell.x <= 21 and cell.y >= north and cell.y <= 16


func fill_lake(land: String, water: String) -> void:
	ed.begin_edit()
	for y in ed.map.height:
		for x in ed.map.width:
			var p := Vector2i(x, y)
			ed.set_cell(p, water if lake(p) else land, 64, -1)
	ed.end_edit()


func chooser() -> OptionButton:
	return ed._height_ui.options.find_child("ScissorsBoundary", true, false) as OptionButton


func choose_boundary(index: int) -> void:
	var button := chooser()
	await tap(button.get_global_rect().get_center())
	var menu := button.get_popup()
	check("境目の選び欄が開く", menu.visible)
	await press_item(menu, index)
	check("追う境目を切り替えた", button.selected == index)


func panel_point(cell: Vector2i, side: String) -> Vector2:
	var pane = ed.split_view.pane(side)
	return pane.global_position + pane.project(Vector2(cell) + Vector2.ONE * 0.5, ed.map.h_at(cell))


func matches_lake() -> bool:
	for y in ed.map.height:
		for x in ed.map.width:
			var p := Vector2i(x,y)
			if ed.selection_mask.value(p) != float(lake(p)): return false
	return true


func enclose(side: String, photo: bool) -> void:
	ed.split_view.activate_kind(side)
	ed.look_at_cell(Vector2(16, 13))
	await settle()
	for p: Vector2i in CORNERS: await tap(panel_point(p, side))
	await tap(panel_point(CORNERS[0], side))
	check(side + "のクリックで4点を閉じる", ed.selection_extras.closed and ed.selection_extras.pins.size() == 4)
	if photo:
		await RenderingServer.frame_post_draw
		check("2画面の湖岸を撮影", root.get_texture().get_image().save_png("user://scissors-lake.png") == OK)
	await key(KEY_ENTER)
	check(side + "から確定して岸の出っ張りを含む湖の全マスだけを選択", matches_lake())
	ed.selection_mask.clear()


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-scissors-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	fill_lake("grassland_01", "water")
	ed.set_mode("terrain")
	ed.split_view.set_enabled(true)
	ed._height_ui.select_tool("scissors")
	await settle()
	var ctrl := chooser()
	check("地形モードは種類が初期値で3種類を表示", ctrl != null and ctrl.selected == 0 and ctrl.item_count == 3)
	if ctrl:
		await enclose("top", true)
		await enclose("iso", false)
		await choose_boundary(1)
		await enclose("top", false)
		fill_lake("grassland_01", "grassland_02")
		var extra = ed.selection_extras
		extra.pins.assign(CORNERS.slice(0,2))
		extra.trace()
		check("分類では同じ分類の草柄の境目を無視", not extra.contour.has(Vector2(15,9)))
		await choose_boundary(0)
		check("留め点を保ったまま種類に替えると草柄の境目を追う", extra.contour.has(Vector2(15,9)) and extra.pins.size()==2)
		await choose_boundary(2)
		check("平地で高さに替えると草柄を追わない", not extra.contour.has(Vector2(15,9)))
		await choose_boundary(1)
		extra.pins.clear()
		extra.trace()
		ed.set_mode("height")
		ed._height_ui.select_tool("scissors")
		await settle()
		check("高さモードは段差から開始", chooser().selected == 2)
		await choose_boundary(0)
		await enclose("iso", false)
		await choose_boundary(1)
		fill_lake("grassland_01", "water")
		await enclose("top", false)
		await choose_boundary(0)
		ed.set_mode("terrain")
		ed._height_ui.select_tool("scissors")
		await settle()
		check("地形に戻ると分類の選択を保持", chooser().selected == 1)
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	DirAccess.remove_absolute(temp_dir)
	print("電脳はさみの境目：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
