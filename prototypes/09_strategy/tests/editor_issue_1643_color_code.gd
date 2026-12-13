# オブジェクト設定で色コードを入力する。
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
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	board._color_panel.picker.color_changed.emit(Color("efef0080"))
	await _settle()
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var field := await _open_code(board)
		_check(field != null and field.has_focus() and field.get_selected_text() == "#efef00", "コードを全選択")
		if field == null:
			quit(1)
			return
		for character in "3399ff":
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = character.to_upper().unicode_at(0) as Key
				event.unicode = character.unicode_at(0)
				event.pressed = down
				root.push_input(event, true)
		_check(field.text == "3399ff", "文字キーで置き換える")
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		var original := root.get_texture().get_image()
		if not path.is_empty():
			original.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(board.shot == before, "入力途中は変更しない")
		await _key_code(KEY_ENTER)
		_check(board._current().properties.color == "#3399ff80", "6桁は透明度を維持")
		_check(board._color_panel.picker.color.to_html() == "3399ff80" and board._property_rows.color.input.rgb == "51,153,255", "色設定と見本に反映")
		var edited := root.get_texture().get_image()
		if not path.is_empty():
			edited.save_png(path.get_basename() + ("-done.png" if extent.x == 1920 else "-small-done.png"))
		var scale := Vector2(edited.get_size()) / root.get_visible_rect().size
		var area := board._canvas.get_global_rect()
		var count := 0
		for y in range(int((area.position.y + area.size.y * 0.7) * scale.y), int(area.end.y * scale.y)):
			for x in range(int((area.position.x + area.size.x * 0.35) * scale.x), int((area.position.x + area.size.x * 0.65) * scale.x)):
				var old := original.get_pixel(x, y)
				var pixel := edited.get_pixel(x, y)
				if old.r > old.b + 0.1 and pixel.b > pixel.g + 0.05 and pixel.g > pixel.r + 0.05:
					count += 1
		_check(count > 10, "下見の文字が黄から青に変わる")
		if failed:
			quit(1)
			return
		_check(board.undo_edit() and board.shot == before, "一度で取り消す")
		await _settle()
		field = await _open_code(board)
		field.text = "FF000040"
		await _key_code(KEY_ESCAPE)
		_check(board.shot == before, "Escで中止")
		field = await _open_code(board)
		field.text = "FF000040"
		await _click(board._property_rows.outline_color.input.code_button.get_global_rect().get_center())
		_check(board._current().properties.color == "#ff000080", "フォーカス移動で確定（前の8桁は6桁として読み透明度を維持）")
		_check(board._property_rows.outline_color.input.field != null, "次の欄に移動")
		await _key_code(KEY_ESCAPE)
		_check(board.undo_edit() and board.shot == before, "移動後も1操作")
		await _settle()
	var position: int = board.get_edit_history().position
	var partial := await _open_code(board)
	partial.text = "#12"
	await _key_code(KEY_ENTER)
	_check(board.shot == before and board.get_edit_history().position == position, "入力途中の確定は元の色を維持")
	var shot := before.duplicate(true)
	shot.tracks[0].keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(0.5)
	await _settle()
	_check(await _open_code(board) == null, "キー間で基準値を編集しない")
	board.seek(1.0)
	var second := await _open_code(board)
	second.text = "123456"
	await _key_code(KEY_ENTER)
	var keys: Array = board._current().keys.color
	_check(keys[0][1] == "#000000ff" and keys[1][1] == "#123456ff", "選択キーだけ反映")
	second = await _open_code(board)
	second.text = "abcdef"
	board.seek(0.0)
	await _key_code(KEY_ENTER)
	keys = board._current().keys.color
	_check(keys[0][1] == "#000000ff" and keys[1][1] == "#123456ff", "入力中の時刻変更で誤適用しない")
	var snapshot := board.shot.duplicate(true)
	var stale := await _open_code(board)
	stale.text = "998877"
	board.select_track(-1)
	await _settle()
	_check(board.shot == snapshot, "対象を外すと入力を破棄")
	board.free()
	print("色コード 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _open_code(board: Board) -> LineEdit:
	await _click(board._property_rows.color.input.code_button.get_global_rect().get_center())
	await _settle()
	return board._property_rows.color.input.field


func _key_code(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
	await _settle()
