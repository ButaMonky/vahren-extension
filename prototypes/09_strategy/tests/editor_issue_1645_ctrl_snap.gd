# 1px/コマでの実機比較。吸着・衝突で変わる移動先を、描画と確定後の両方で検査する。
extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	await _drag_case("play", 159, true, 12, 19)
	await _drag_case("edge", 379, true, 12, 20)
	await _drag_case("jump", 159, false, 12, 160)
	await _drag_case("stay", 159, false, 4, 0)
	_board.free()
	print("Ctrl複数移動の吸着 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))


func _drag_case(tag: String, playhead: int, grab_b: bool, pixels: int, shift: int) -> void:
	await _setup_case()
	_timeline.snap_objects = true
	_board.seek(playhead / 60.0)
	_click(_point(1, 62.0 / 60))
	if grab_b:
		_click(_point(1, 162.0 / 60))
	var selected := {"a":true, "b":true} if grab_b else {"a":true}
	_check(_board._ctrl_bands and _board._band_selection == selected, tag + " Ctrl選択")
	var before := _board.shot.duplicate(true)
	var history := _board.get_edit_history()
	var grab := _point(1, (162.0 if grab_b else 262.0) / 60)
	var dest := grab + Vector2(pixels, 0)
	_button(grab, true, false)
	_motion(dest, false)
	await process_frame
	await RenderingServer.frame_post_draw
	var plan: Dictionary = _timeline._group_plan
	var layers := {"a":1, "b":1} if grab_b else {"a":1, "c":1}
	_check(plan.get("layers", {}) == layers and roundi(plan.get("shift", -1.0) * 60) == shift, tag + " 移動中の対象と移動量 " + str(plan))
	_check(_board.shot == before and _board.get_edit_history() == history, tag + " 確定前は作品と履歴を維持")
	var frame := root.get_texture().get_image()
	var origin := Vector2i(_timeline.get_global_transform_with_canvas().origin)
	print(tag, " タイムライン原点 ", origin, " 移動量 ", plan.get("shift", -1.0) * 60, " コマ")
	_check(frame.get_size() == Vector2i(1920, 1080), tag + " 全画面寸法")
	# 実機比較の段内座標。帯名、枠、再生線と重ならない右寄りの塗りを読む。
	for start in [40, 140, 240]:
		var moving: bool = start == 40 or start == (140 if grab_b else 240)
		var pixel := origin + Vector2i(138 + start + (shift if moving else 0), 51)
		var color := frame.get_pixelv(pixel).to_html(false)
		_check((color == "5868ff") == moving, "%s 開始%dの選択色 %s" % [tag, start, color])
	# 実機の2段目、帯dの末尾。再生線が重なる場合は赤、他段へ吸着しても青を保つ。
	var end_ink := frame.get_pixelv(origin + Vector2i(255, 90))
	if tag == "play":
		_check(end_ink.r8 == 180 and end_ink.g8 == 48 and absi(end_ink.b8 - 65) <= 1, "吸着中も再生線を表示 " + end_ink.to_html(false))
	if tag == "edge":
		_check(end_ink.to_html(false) == "2030c0" and frame.get_pixelv(origin + Vector2i(256, 90)).to_html(false) == "404040", "固定帯の端と段の背景を保持")
	if tag != "jump":
		var target := int({"play":159, "edge":160, "stay":300}[tag])
		var snap: Dictionary = _timeline._band_snap
		_check(_timeline._band_moved and snap.get("object", false) and is_equal_approx(float(snap.get("time", -1.0)), target / 60.0), tag + " ドラッグ中の吸着先 " + str(snap))
		var x := 96 + target
		for column in [x - 1, x]:
			_check(frame.get_pixelv(origin + Vector2i(column, 115)).to_html(false) != "7fe0ff", tag + " 吸着位置を水色の線で覆わない")
	var path := OS.get_environment("CTRL_SNAP_PNG")
	if not path.is_empty():
		_check(frame.save_png(path.get_basename() + "-" + tag + ".png") == OK, tag + " 移動中の全画面を記録")
	_button(dest, false, false)
	_check(_position("a", 1, 40 + shift) and _position("b", 1, 140 + (shift if grab_b else 0))
		and _position("c", 1, 240 + (0 if grab_b else shift)), tag + " 確定位置")
	_check(_position("d", 2, 80) and _position("e", 3, 190) and _position("f", 4, 300), tag + " 他段を維持")
	if shift == 0:
		_check(_board.shot == before and _board.get_edit_history() == history, tag + " 元位置への吸着では履歴を増やさない")
	else:
		var after := _board.shot.duplicate(true)
		_check(_board.get_edit_history().position == history.position + 1, tag + " 2本の移動を1回で記録")
		_check(_board.undo_edit() and _board.shot == before, tag + " 一括で取り消す")
		_check(_board.redo_edit() and _board.shot == after, tag + " 一括でやり直す")
