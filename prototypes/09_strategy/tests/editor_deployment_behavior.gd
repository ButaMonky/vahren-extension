# 真上と斜めで配置区域を作り、隊列とその場を守る設定が戦闘へ渡ることを調べる。
extends "res://tests/editor_region_workflow.gd"

const TOP_AREA := Rect2i(14, 8, 3, 4)
const ISO_AREA := Rect2i(21, 12, 4, 4)


func _initialize() -> void:
	await launch()
	ed.set_mode("region")
	ed._select_tool(7)
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(true)
	ed.look_at_cell(Vector2(16, 12))
	await settle()
	var tool = ed.tools[7]
	tool.role = "defend"
	await drag_region(TOP_AREA.position, TOP_AREA.end - Vector2i.ONE, "top")
	var line: CheckButton = tool._opt_box.find_child("DeploymentLine", true, false)
	var hold: CheckButton = tool._opt_box.find_child("DeploymentHold", true, false)
	check("配置区域で隊列と守り方を選べる", line != null and hold != null)
	if line == null or hold == null or tool.selected < 0:
		await finish("配置区域の隊列と守備")
		return
	hold.button_pressed = true
	line.button_pressed = true
	check("真上で作った区域に一列と守備が入る", _flags(TOP_AREA) == [true, true])
	ed.undo()
	await settle()
	check("隊列だけ元に戻すと守備は残る", _flags(TOP_AREA) == [false, true])
	ed.redo()
	await settle()
	check("やり直すと隊列が戻る", _flags(TOP_AREA) == [true, true])
	await drag_region(ISO_AREA.position, ISO_AREA.end - Vector2i.ONE, "iso")
	line = tool._opt_box.find_child("DeploymentLine", true, false)
	hold = tool._opt_box.find_child("DeploymentHold", true, false)
	if line != null and hold != null and tool.selected >= 0:
		line.button_pressed = false
		hold.button_pressed = false
	check("斜めで作った区域を通常配置にしても、真上で作った区域に影響しない",
		_flags(ISO_AREA) == [false, false] and _flags(TOP_AREA) == [true, true])
	var coordinate := pixel(TOP_AREA.get_center(), "iso")
	await motion(coordinate, root.get_mouse_position())
	mouse(coordinate, true, false, false, false, MOUSE_BUTTON_RIGHT)
	mouse(coordinate, false, false, false, false, MOUSE_BUTTON_RIGHT)
	await settle()
	line = tool._opt_box.find_child("DeploymentLine", true, false)
	hold = tool._opt_box.find_child("DeploymentHold", true, false)
	check("斜めから同じ区域を選ぶと設定が戻る", line != null and hold != null and line.button_pressed and hold.button_pressed)
	var path := temp_dir.path_join("guard-map.json")
	check("戦闘用の地図を別名で書き出す", ed._export_map(path))
	var exported: Variant = ed.DataLoader.load_json(path)
	if exported is Dictionary:
		ed._open_dict(exported)
		check("書き出しを開いても二つの区域を区別できる",
			_flags(TOP_AREA) == [true, true] and _flags(ISO_AREA) == [false, false])
		_check_layout()
	var capture := OS.get_environment("VAHREN_DEPLOYMENT_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	await finish("配置区域の隊列と守備")


func _flags(rect: Rect2i) -> Array:
	for region: Dictionary in ed.map.deploy:
		if region.rect == rect:
			return [region.get("formation") == "line", region.get("hold", false)]
	return []


# 実際の戦闘が使用する配置処理に、書き出して読み返した地図を渡す。
func _check_layout() -> void:
	var stage := {"sides": {"1": {"role": "defend"}}, "squads": [
		{"team": 1, "leader": "archer", "troops": [{"type": "archer", "count": 2}]},
		{"team": 1, "leader": "soldier", "troops": [{"type": "soldier", "count": 2}]},
	]}
	var deploy = preload("res://scripts/deploy.gd")
	deploy.place_stage(ed.map, stage, ed.DataLoader.load_json("res://data/units.json"))
	var ranged: Dictionary = stage.squads[0]
	var melee: Dictionary = stage.squads[1]
	check("守備区域では弓兵を優先し、一列と持ち場の設定を戦闘へ渡す",
		TOP_AREA.has_point(Vector2i(int(ranged.x), int(ranged.y)))
		and ranged.get("formation") == "line" and ranged.get("hold", false))
	check("通常区域に入る近接部隊は持ち場に固定しない",
		ISO_AREA.has_point(Vector2i(int(melee.x), int(melee.y)))
		and not melee.get("hold", false))
