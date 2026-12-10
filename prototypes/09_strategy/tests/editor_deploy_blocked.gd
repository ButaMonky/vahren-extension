# Issue #837：配置区域の中の通れないマス（物・自動の物・水など）を数で知らせ、地図の上に赤い斜線を引く。地図の検査でも注意を出す。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/editor_deploy_blocked.gd
extends "res://tests/editor_region_workflow.gd"

const MapCheck := preload("res://scripts/map_check.gd")
const AREA := Rect2i(14, 9, 5, 4)


func _initialize() -> void:
	await launch()
	ed.replace_map(ed.BattleMap.blank_dict(96, 96), false)
	ed.set_mode("region")
	ed._select_tool(7)
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(true)
	ed.look_at_cell(Vector2(16, 11))
	await settle()
	var tool = ed.tools[7]
	# 家（2×2、通れない）と溶岩（通れない地形）を区域の中に置いてから、区域を引く。
	var placed: bool = ed.place_object("house", Vector2i(15, 10))
	ed.set_cell(Vector2i(18, 12), "magma", 4, -1)
	await settle()
	var before: Array = tool.blocked_cells(AREA)
	check("区域の中の通れないマスを数える（家 4・溶岩 1：%d）" % before.size(), placed and before.size() == 5)
	await drag_region(AREA.position, AREA.end - Vector2i.ONE, "iso")
	var note: Label = tool._opt_box.find_child("DeploymentBlocked", true, false)
	check("区域の設定に「通れないマス 5（全 20 マス）」が出る：" + (note.text if note != null else "（無い）"),
		note != null and note.visible and note.text.contains("5") and note.text.contains("20"))
	var found := MapCheck.run(ed.map).filter(func(r: Dictionary) -> bool: return r.kind == "deploy_partly_blocked")
	check("地図の検査で注意（通れないマス 5）", found.size() == 1 and (found[0].cells as Array).size() == 5 and found[0].level == "warn")
	# 地図の上の赤い斜線：区域を選んでいる時、赤い画素が出る。
	await settle()
	for side: String in ["top", "iso"]:
		check(side + "：小さい区域に斜線", red_pixels_near(Vector2i(15, 10), side) > 3)
	# 設定欄で4,096マスを超えるまで広げ、両方の画面で同じ家のマスを調べる。
	tool._bound_fields[2].value = 65
	tool._bound_fields[3].value = 65
	tool._apply_bounds.pressed.emit()
	await settle()
	await RenderingServer.frame_post_draw
	check("設定欄で65×65に広げた", ed.map.deploy[tool.selected].rect.size == Vector2i(65, 65))
	for side: String in ["top", "iso"]:
		check(side + "：大きい区域にも斜線", red_pixels_near(Vector2i(15, 10), side) > 3)

	# 物を増やした履歴を戻す・やり直す。配置区域の選択は維持したまま。
	ed.begin_edit()
	var added: bool = ed.place_object("house", Vector2i(19, 10))
	ed.end_edit()
	await settle()
	note = tool._opt_box.find_child("DeploymentBlocked", true, false)
	check("家を置くと通れないマスは9", added and note.text.contains("：9（"))
	shortcut(KEY_Z)
	await settle()
	note = tool._opt_box.find_child("DeploymentBlocked", true, false)
	check("元に戻すと通れないマスは5", note.text.contains("：5（"))
	shortcut(KEY_Y)
	await settle()
	note = tool._opt_box.find_child("DeploymentBlocked", true, false)
	check("やり直すと通れないマスは9", note.text.contains("：9（"))
	var capture := OS.get_environment("VAHREN_DEPLOY_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	# 家を増やす前の状態に戻してから、溶岩を塗り直して件数と描画を調べる。
	shortcut(KEY_Z)
	await settle()
	var magma := Vector2i(18, 12)
	ed.begin_edit()
	ed.set_cell(magma, "grass", 4, -1)
	ed.end_edit()
	await settle()
	await RenderingServer.frame_post_draw
	note = tool._opt_box.find_child("DeploymentBlocked", true, false)
	check("溶岩を草に戻すと通れないマスは4", tool.blocked_cells(AREA).size() == 4 and note.text.contains("：4（"))
	for side: String in ["top", "iso"]:
		check(side + "：草に戻したマスの斜線が消える", red_pixels_near(magma, side) <= 3)
	ed.split_view.set_enabled(false)
	for side: String in ["top", "iso"]:
		ed.set_view_mode(side)
		ed.look_at_cell(Vector2(16, 11))
		await settle()
		await RenderingServer.frame_post_draw
		check(side + "の単独画面にも斜線", red_pixels_near(Vector2i(15, 10), "single") > 3)
	await finish("配置区域の通れないマス")


# 通常のショートカットと同じ入力で履歴を操作する。
func shortcut(code: Key) -> void:
	var focused := root.gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = true
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


# 一覧や他の赤い表示を数えず、各画面で同じ地面の近くだけを調べる。
func red_pixels_near(cell: Vector2i, side: String) -> int:
	var image := root.get_texture().get_image()
	var center := Vector2i(pixel(cell, side))
	var area := Rect2i(center - Vector2i(8, 8), Vector2i(17, 17))
	area = area.intersection(Rect2i(ed.split_view.area(side)))
	var reds := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := image.get_pixel(x, y)
			if color.r > 0.85 and color.g < 0.5 and color.b < 0.45:
				reds += 1
	return reds
