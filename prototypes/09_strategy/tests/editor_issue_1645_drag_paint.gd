extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _paint() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(_timeline.global_position, Vector2i(670, 161)))


# 実機のパネル外側の仕切り1pxを除外した座標。段の先頭だけ縦線は半分の濃さ。
func _end_column(frame: Image, x: int, label: String) -> void:
	_check(frame.get_pixel(x, 65).to_html(false) == "454545", label + " 段の先頭")
	_check(frame.get_pixel(x, 66).to_html(false) == "555555" and frame.get_pixel(x, 95).to_html(false) == "555555", label + " 線の両端")
	_check(frame.get_pixel(x, 96).to_html(false) == "909090", label + " 横罫線を残す")
	_check(frame.get_pixel(x - 1, 84).r8 == 64 and frame.get_pixel(x + 1, 84).r8 == 52, label + " 幅1px")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	await _setup_case()
	var controls := preload("res://scripts/strategy/cutscene_control_ranges.gd")
	var offscreen: Array[int] = [-1]
	var control := {"id":"off", "kind":"group_control", "start":0.0, "end":1.0, "properties":{"layers":0.0}}
	_check(controls.collect(_timeline, [control], Vector2i(0, 4), offscreen).is_empty(), "段外の制御帯を先頭段に描かない")
	var saved := _board.shot.duplicate(true)
	var a := _point(1, 62.0 / 60)
	var c := _point(1, 262.0 / 60)
	_click(a)
	var before := await _paint()
	_end_column(before, 476, "選択")
	_check(before.get_pixel(178, 51).to_html(false) == "5868ff", "Ctrl選択は映像の選択色")
	_check(before.get_pixel(398, 134).r8 == 224, "設定中の帯に破線")
	_button(c, true, false)
	var dest := c + Vector2(12, 0)
	_motion(dest, false)
	var during := await _paint()
	_end_column(during, 556, "移動")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		during.save_png(path)
		before.save_png(path.get_base_dir().path_join("before.png"))
	_check(during.get_pixel(556, 50).to_html(false) == "57585d" and during.get_pixel(556, 51).r8 == 87, "選択段の背景に重ねる")
	for x in [178, 378]:
		_check(during.get_pixel(x, 51).to_html(false) == "3c4054", "元の位置は段の背景")
	for x in [338, 538]:
		_check(during.get_pixel(x, 51).to_html(false) == "5868ff", "移動先に選択色の帯")
	_check(during.get_pixel(520, 84).r8 == 64 and during.get_pixel(557, 84).r8 == 52, "最後の帯まで背景が延びる")
	_check(during.get_pixel(398, 134).r8 < 60, "移動中は設定枠が消える")
	_check(_board.shot == saved, "ドラッグで台本を変えない")
	_button(dest, false, false)
	var after := await _paint()
	if not path.is_empty():
		after.save_png(path.get_base_dir().path_join("after.png"))
	_end_column(after, 556, "確定")
	_check(after.get_pixel(498, 38).r8 == 224 and after.get_pixel(338, 51).r8 < 60, "確定するとつかんだ帯だけ破線")
	_check(_board.undo_edit() and _board.shot == saved, "一括取消")
	_click(a)
	_button(c, true, false)
	_motion(c + Vector2(0, 32), false)
	var down := await _paint()
	_check(down.get_pixel(498, 83).to_html(false) == "5868ff" and down.get_pixel(298, 83).to_html(false) == "5868ff", "下段へ移動")
	_key(KEY_ESCAPE, false)
	_button(c + Vector2(0, 32), false, false)
	var cancel := await _paint()
	_end_column(cancel, 476, "取消")
	_check(_board.shot == saved and cancel.get_pixel(178, 51).to_html(false) == "5868ff", "Escで元の選択色を復元")
	print("Ctrl選択の描画 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
