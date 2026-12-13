# 項目名の色設定アイコンから複数の文字色をまとめて編集する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	for i in 3:
		board.add_short_text()
		var track := board._current()
		track.properties.text = ["夜明け", "港町", "出航"][i]
		track.properties.x = 480 + i * 480
		track.properties.color = ["#ff000080", "#00ffffff", "#ffffffff"][i]
	var before := board.shot.duplicate(true)
	board.edit_shot(before.duplicate(true))
	board.seek(0.4)
	board._select_band(0, false)
	board._select_band(1, true)
	await _settle()
	var panel := board._color_panel
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _open_group(board)
		_check(panel.is_visible_in_tree() and panel.title.text.ends_with("×2"), "設定アイコンで2件")
		_check(board.shot == before, "開いただけでは編集しない")
		var picker := panel.picker
		var point := picker.global_position + picker.palette.position + picker.palette.size * Vector2(0.5, 4.5) / 8
		await _click(point)
		var tracks: Array = board.shot.tracks
		_check(tracks[0].properties.color == "#00ffff80" and tracks[1].properties.color == "#00ffffff", "主対象と同色を選び他方を変更")
		_check(tracks[2].properties.color == "#ffffffff", "未選択は維持")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(board.undo_edit() and board.shot == before, "一度で元に戻る")
		await _settle()
		await _open_group(board)
		picker.fields[6].value = 64
		_check(board.shot.tracks[0].properties.color == "#ff000040" and board.shot.tracks[1].properties.color == "#00ffff40", "透明度だけ変更")
		_check(board.undo_edit() and board.shot == before, "透明度を戻す")
		await _settle()
		await _open_group(board)
		await _click(picker.global_position + picker.palette.position + picker.palette.size * Vector2(0.5, 2.5) / 8)
		_check(board.shot.tracks[0].properties.color == "#ffff0080" and board.shot.tracks[1].properties.color == "#ffff00ff", "2件のRGB変更")
		_check(board.undo_edit() and board.shot == before, "2件まとめて戻す")
		await _settle()
		await _click(board._property_rows.color.input.get_global_rect().get_center())
		picker.color_changed.emit(Color.BLUE)
		_check(board.shot.tracks[0].properties.color == "#ff000080" and board.shot.tracks[1].properties.color == "#0000ffff", "色見本は単体編集")
		board.undo_edit()
		await _settle()
	await _open_group(board)
	panel.picker.hex_visible = true
	await _settle()
	panel.picker.hex.grab_focus()
	panel.picker.hex.release_focus()
	_check(board.shot == before, "欄を離れただけでは編集しない")
	panel.picker.hex.grab_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event, true)
	await _settle()
	_check(board.shot.tracks[0].properties.color == "#00ffffff", "表示中の8桁をそのまま確定しても一括反映")
	_check(board.undo_edit() and board.shot == before, "コードの一括確定を戻す")
	panel.picker.hex_visible = false
	await _settle()
	await _open_group(board)
	await _click(panel.dropper.get_global_rect().get_center())
	var green := panel.picker.global_position + panel.picker.palette.position + panel.picker.palette.size * Vector2(0.5, 3.5) / 8
	await _click(green)
	_check(board.shot.tracks[0].properties.color == "#00ff0080" and board.shot.tracks[1].properties.color == "#00ff00ff", "スポイトで複数変更")
	_check(board.undo_edit() and board.shot == before, "採色をまとめて戻す")
	await _settle()
	var caption: Button = board._property_rows.color.caption
	_check(not caption.key.get_global_rect().intersects(caption.color_icon.get_global_rect()), "時計と色設定が重ならない")
	await _click(caption.key.get_global_rect().get_center())
	_check(board._current().get("keys", {}).has("color"), "時計で色キーを追加")
	var keyed := before.duplicate(true)
	keyed.tracks[0].keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(keyed)
	board._select_band(0, false)
	board._select_band(1, true)
	board.seek(0.5)
	await _settle()
	await _open_group(board)
	_check(panel.source == null, "片方がキー間なら一括編集しない")
	board.seek(1.0)
	await _open_group(board)
	panel.picker.color_changed.emit(Color.RED)
	_check(board.shot.tracks[0].keys.color[1][1] == "#ff0000ff" and board.shot.tracks[0].keys.color[0][1] == "#000000ff" and board.shot.tracks[1].properties.color == "#ff0000ff", "現在キーと固定の色")
	var snapshot := board.shot.duplicate(true)
	board.seek(0.0)
	panel.picker.color_changed.emit(Color.GREEN)
	_check(board.shot == snapshot, "時刻変更後の誤編集を防ぐ")
	board.free()
	print("複数色 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _open_group(board: Board) -> void:
	var icon: Button = board._property_rows.color.caption.color_icon
	await _click(icon.get_global_rect().get_center())
	await _settle()
