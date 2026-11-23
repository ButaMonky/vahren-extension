# 確認用：エディターで地点・区域・効果範囲・配置区域を作り、元に戻す・保存して読み直すを確かめる（xvfb-run で使う）
extends SceneTree

func _drag(ed, a: Vector2i, b: Vector2i) -> void:
	ed._hover = a
	ed._begin_stroke()
	ed._hover = b
	ed._apply_tool()
	ed._end_stroke()


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed._open_path("res://data/maps/shrine.json")
	await process_frame
	# 地点
	ed._select_tool(4)
	ed.tools[4]._name_edit.text = "北の門"
	_drag(ed, Vector2i(30, 4), Vector2i(30, 4))
	# 区域
	ed._select_tool(5)
	_drag(ed, Vector2i(26, 18), Vector2i(32, 26))
	# 効果範囲（円・回復）
	ed._select_tool(6)
	ed.tools[6].circle = true
	ed.tools[6].effect = "heal"
	_drag(ed, Vector2i(46, 24), Vector2i(50, 24))
	# 配置区域（攻め側・北から・青）
	ed._select_tool(7)
	ed.tools[7].role = "attack"
	ed.tools[7].dir = "north"
	ed.tools[7].team = 0
	_drag(ed, Vector2i(20, 2), Vector2i(40, 7))
	print("地点 ", ed.map.points.keys(), "　区域 ", ed.map.areas.keys(), "　効果範囲 ", ed.map.zones.size(), "　配置区域 ", ed.map.deploy.size())
	ed._undo_redo(ed._undo, ed._redo, true)
	print("元に戻した後の配置区域 ", ed.map.deploy.size())
	ed._undo_redo(ed._redo, ed._undo, false)
	print("やり直した後の配置区域 ", ed.map.deploy.size())
	ed._save("/tmp/marks.json")
	var before: String = ed.BattleMap.dict_to_text(ed.map.to_dict())
	ed._open_path("/tmp/marks.json")
	var after: String = ed.BattleMap.dict_to_text(ed.map.to_dict())
	print("保存して読み直しても同じ：", "はい" if before == after else "いいえ")
	ed._select_tool(7)
	ed.camera.position = ed.view.map_center()
	ed.zoom_i = 0
	ed._apply_zoom()
	for k in 20:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/editor_marks.png")
	quit()
