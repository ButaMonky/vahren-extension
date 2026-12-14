extends "res://tests/editor_issue_1640_object_inspector.gd"


func _mouse_at(option: Control, offset: float) -> void:
	var pos := option.global_position + Vector2(offset, option.size.y / 2)
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	root.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		board.add_short_text()
		board.add_short_text()
		board.select_track(0)
		await _settle()
		var speed := board._property_rows.reveal_speed.input as Control
		_check(speed._display_number() == "---" and board._property_rows.letter_spacing.input._display_number() == "0.00", "速度のゼロだけ横線")
		speed.value = 20
		_check(speed._display_number() == "20.00", "速度の数値")
		speed.value = 0
		var scroll: ScrollContainer = board._inspector.contents
		scroll.scroll_vertical = 9999
		await _settle()
		var rows := board.find_child("StoryTextOptions", true, false)
		var options := rows.get_children()
		var body := board.find_child("TextBody", true, false) as TextEdit
		_check(options.size() == 3 and rows.global_position.y >= body.get_global_rect().end.y, "本文の下")
		_check(options[0].text == "文字毎に個別オブジェクト" and options[1].text == "自動スクロール" and options[2].text == "オブジェクトの長さを自動調節", "上から3項目")
		_check(options[0].get_theme_icon("unchecked").get_width() == 24 and options[0].size.y == 22 and options[2].global_position.y - options[0].global_position.y == 48, "幅24px、高さ22pxで24px間隔")
		_check(options.all(func(item): return not item.button_pressed and scroll.get_global_rect().encloses(item.get_global_rect())), "初期値と表示範囲")
		var path := capture if extent.x == 1920 else capture.get_basename() + "-small.png"
		if capture:
			root.get_texture().get_image().save_png(path)
		await _mouse_at(options[0], 10)
		_check(board._current().text_style.get("individual", false), "枠をクリック")
		await _mouse_at(options[1], 65)
		_check(board._current().text_style.get("auto_scroll", false), "ラベルをクリック")
		options[2].grab_focus()
		for down in [true,false]:
			var key := InputEventKey.new()
			key.keycode = KEY_SPACE
			key.pressed = down
			root.push_input(key, true)
		await _settle()
		_check(board._current().text_style.get("auto_length", false), "空白キー")
		if capture:
			root.get_texture().get_image().save_png(path.get_basename()+"-on.png")
		var saved: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
		_check(board.Cuts.validate(saved).is_empty() and saved.tracks[0].text_style.get("auto_length",false) and not saved.tracks[1].text_style.has("individual"), "対象の帯だけに保存")
		_check(board.undo_edit() and not board._current().text_style.get("auto_length",false) and board._current().text_style.get("auto_scroll",false), "最後の1つだけ取消")
		_check(board.redo_edit() and board._current().text_style.get("auto_length",false), "再適用")
		board.edit_shot(saved)
		board.select_track(1)
		await _settle()
		_check(board.find_child("StoryTextOptions",true,false).get_children().all(func(item): return not item.button_pressed), "別の帯")
		board.select_track(0)
		await _settle()
		var restored := board.find_child("StoryTextOptions",true,false)
		_check(restored.get_children().all(func(item): return item.button_pressed), "再読込と選び直し")
		board._inspector._toggle("object")
		_check(not restored.is_visible_in_tree(), "本文と一緒に畳む")
		board._inspector._toggle("object")
		_check(restored.is_visible_in_tree(), "展開")
		await _check_scroll_hint(board, restored)
		board.free()
	print("本文下の設定 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


# 自動スクロール欄だけが再生未反映を案内し、カーソルを重ねても設定を変えないことを確かめる。
func _check_scroll_hint(board: Board, rows: Control) -> void:
	var first := rows.get_child(0) as CheckBox
	var option := rows.get_child(1) as CheckBox
	var last := rows.get_child(2) as CheckBox
	var hint := "EXでは設定を保存できますが、再生にはまだ反映されません。"
	first.grab_focus()
	board._inspector.contents.scroll_vertical = 9999
	await _settle()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var view := board._edit_view()
	_check(first.tooltip_text.is_empty() and last.tooltip_text.is_empty(), "隣の2項目には案内を追加しない")
	for x: int in [10, 65]:
		var point := Vector2(x, option.size.y / 2)
		var move := InputEventMouseMotion.new()
		move.position = option.global_position + point
		move.global_position = move.position
		root.push_input(move, true)
		await _settle()
		_check(option.is_hovered() and first.has_focus(), "ホバーでフォーカスを奪わない x=%d" % x)
		_check(option.get_tooltip(point) == hint, "自動スクロールの枠とラベルに案内 x=%d" % x)
	_check(board.shot == original and board.get_edit_history() == history and board._edit_view() == view, "ホバーで作品・履歴・選択を変えない")
	option.grab_focus()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = down
		root.push_input(key, true)
	await _settle()
	_check(not board._current().text_style.auto_scroll and board._history_position == history.position + 1, "中央の項目を空白キーで解除")
	_check(option.tooltip_text == hint, "解除後も再生未反映を案内")
	_check(board.undo_edit() and board.shot == original, "1回の取消で自動スクロールの設定を復元")
