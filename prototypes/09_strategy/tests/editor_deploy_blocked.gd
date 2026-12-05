# Issue #837：配置区域の中の通れないマス（物・自動の物・水など）を数で知らせ、地図の上に赤い斜線を引く。地図の検査でも注意を出す。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/editor_deploy_blocked.gd
extends "res://tests/editor_region_workflow.gd"

const MapCheck := preload("res://scripts/map_check.gd")
const AREA := Rect2i(14, 9, 5, 4)


func _initialize() -> void:
	await launch()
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
	var image := root.get_viewport().get_texture().get_image()
	var reds := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			if c.r > 0.85 and c.g < 0.5 and c.b < 0.45:
				reds += 1
	check("地図の上に赤い斜線が出る（赤い画素 %d）" % reds, reds > 20)
	image.save_png(ProjectSettings.globalize_path("user://editor_deploy_blocked.png"))
	# 溶岩を草に戻すと、数が減る。
	ed.set_cell(Vector2i(18, 12), "grass", 4, -1)
	tool.refresh()
	check("溶岩を草に戻すと通れないマスは 4", tool.blocked_cells(AREA).size() == 4 and note.text.contains("4"))
	await finish("配置区域の通れないマス")
