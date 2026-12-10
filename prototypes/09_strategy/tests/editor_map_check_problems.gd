extends "res://tests/editor_split_overlays.gd"
# #823：保存した時に地図の検査で注意があれば、右下に一覧を出し、押すとその場所へ飛ぶ。

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	var data: Dictionary = ed.BattleMap.blank_dict(40, 30)
	data.deploy = [
		{"team": -1, "role": "attack", "dir": "west", "name": "西の攻め側", "rect": [[2, 10], [5, 16]]},
		{"team": -1, "role": "defend", "dir": "any", "name": "守り側", "rect": [[15, 10], [19, 16]]},
	]
	ed.replace_map(data, false)
	await settle()
	var path := temp_dir.path_join("problems.json")
	check("注意の無い地図を保存できる", ed._save(path))
	check("注意が無ければ一覧は出ない", ed._ui.get_node_or_null("MapCheckProblems") == null or not ed._ui.get_node("MapCheckProblems").visible)
	# 空白（地面の無い所）で囲まれた島を作る：注意「空白に囲まれて行けない所があります」。
	var m = ed.map
	m.void_cells.resize(m.width * m.height)
	for y in range(18, 26):
		for x in range(26, 36):
			var edge := x == 26 or x == 35 or y == 18 or y == 25
			m.void_cells[y * m.width + x] = 1 if edge else 0
	check("注意のある地図を保存できる", ed._save(path))
	await settle()
	var panel = ed._ui.get_node_or_null("MapCheckProblems")
	check("保存すると右下に注意の一覧が出る", panel != null and panel.visible)
	if panel == null:
		await finish("保存の時の検査の一覧")
		return
	check("帯の言葉も一覧のことを言う", String(ed._notice).contains("右下の一覧"))
	var rows: Array = []
	for child in panel.find_children("*", "Button", true, false):
		if child.name != "MapCheckProblemsClose":
			rows.append(child)
	check("注意が1行ずつ並び、場所（マス）が書いてある", not rows.is_empty() and rows[0].text.contains("空白に囲まれて") and rows[0].text.contains("（"))
	var view: Rect2 = panel.get_global_rect()
	var screen := Rect2(Vector2.ZERO, Vector2(root.size))
	check("一覧は画面の中に収まる", screen.encloses(view))
	var target: Vector2i = panel.results[0].cells[0]
	ed.look_at_cell(Vector2(2, 2))
	await settle()
	var before: Vector2 = ed.camera.position
	rows[0].pressed.emit()
	await settle()
	var p := Vector2(target) + Vector2(0.5, 0.5)
	var expected: Vector2 = ed.to_screen(p.x, p.y, ed.view.renderer.ground_at(p.x, p.y))
	check("項目を押すと地図がその場所へ動く", ed.camera.position.distance_to(expected) < 2.0 and ed.camera.position != before)
	panel.find_child("MapCheckProblemsClose", true, false).pressed.emit()
	check("× で閉じる", not panel.visible)
	# 直して保存すると一覧は閉じる。
	m.void_cells = PackedByteArray()
	check("直した地図を保存できる", ed._save(path))
	check("注意が無くなると一覧は閉じたまま", not panel.visible)
	await finish("保存の時の検査の一覧")
