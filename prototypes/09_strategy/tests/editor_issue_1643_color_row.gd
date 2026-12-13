# 色の見本、選択先と編集結果を確認する。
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
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var row: Button = board._property_rows.color.input
		var outline: Button = board._property_rows.outline_color.input
		_check(row.size.y == 22 and outline.size.y == 22, "色の行高")
		_check(row.code == "#ffffff" and row.rgb == "255,255,255", "文字色の初期値")
		await _click(row.get_global_rect().get_center())
		_check(board.channel == "color" and board._color_panel.is_visible_in_tree(), "色設定を開く")
		_check(board.shot == before, "開くだけでは編集しない")
		var color := Color("efef0080")
		var picker := board._color_panel.picker
		picker.color = color
		picker.color_changed.emit(color)
		await _settle()
		row = board._property_rows.color.input
		_check(row.code == "#efef00" and row.rgb == "239,239,0", "選んだ色を反映")
		_check(board._current().properties.color == "#efef0080", "透明度を保持")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		outline = board._property_rows.outline_color.input
		await _click(outline.get_global_rect().get_center())
		_check(board.channel == "outline_color" and picker.color == Color.BLACK, "縁の色へ切替")
		_check(board.undo_edit() and board.shot == before, "色変更を戻す")
		await _settle()
	var shot := before.duplicate(true)
	shot.tracks[0].keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(0.5)
	await _settle()
	var middle: Button = board._property_rows.color.input
	_check(middle.code in ["#808080", "#7f7f7f"], "中間の色見本")
	var snapshot := board.shot.duplicate(true)
	await _click(middle.get_global_rect().get_center())
	_check(board._color_panel.source == null and not board._color_panel.picker.visible, "中間で基本値に切り替えない")
	board._color_panel.picker.color_changed.emit(Color.BLUE)
	_check(board.shot == snapshot, "中間で誤編集しない")
	board.seek(1.0)
	await _settle()
	var target: Button = board._property_rows.color.input
	await _click(target.get_global_rect().get_center())
	_check(board.selected_key == 1 and board._color_panel.source.name == "StoryTextKey_color", "キーの色が対象")
	board._color_panel.picker.color_changed.emit(Color.RED)
	await _settle()
	var keys: Array = board._current().keys.color
	_check(keys[0][1] == "#000000ff" and keys[1][1] == "#ff0000ff", "選んだキーだけ変更")
	board.free()
	print("色欄 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
