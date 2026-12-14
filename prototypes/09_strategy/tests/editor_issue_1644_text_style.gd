extends "res://tests/editor_issue_1644_text_rows.gd"

const Geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		board.add_short_text()
		await _settle()
		var picker := board.find_child("StoryText_decoration", true, false) as OptionButton
		var align := board.find_child("StoryText_anchor", true, false) as OptionButton
		var bold := board.find_child("StoryText_bold", true, false) as Button
		var italic := board.find_child("StoryText_italic", true, false) as Button
		var body := board.find_child("TextBody", true, false) as TextEdit
		_check(picker.item_count == 7 and picker.text == "標準文字" and align.item_count == 18 and align.text == "左寄せ[上]", "選択肢と初期値")
		_check(picker.size.y == 22 and align.global_position.y == bold.global_position.y and italic.global_position.y == picker.global_position.y and body.global_position.y > picker.global_position.y, "本文の上に横一列 %s" % picker.size)
		_check(not board.find_child("TextAlign",true,false).is_visible_in_tree(), "独立の揃え欄なし")
		if capture:
			root.get_texture().get_image().save_png(capture if extent.x == 1920 else capture.get_basename()+"-small.png")
		_check(align.allow_reselect and picker.allow_reselect, "表示中の値を選び直せる")
		var existing := {"properties":{}, "text_style":{"bold":true}}
		_check(not preload("res://scripts/strategy/cutscene_text_style.gd").default_plain(existing), "太字だけで既存帯の縁を消さない")
		var speaker := board.find_child("TextSpeaker", true, false) as LineEdit
		speaker.text = "隊長"
		speaker.text_changed.emit(speaker.text)
		_check(picker.selected == 3 and board._canvas.TextStyle.outline(board._canvas._pose.texts[0].pose) == 7, "話し手付きは台詞の縁を保持")
		picker.select(0)
		picker.item_selected.emit(0)
		_check(board._canvas.TextStyle.outline(board._canvas._pose.texts[0].pose) == 0, "明示した標準文字を優先")
		speaker.text = ""
		speaker.text_changed.emit("")
		body.text = "一行ずつ\n".repeat(20)
		await _settle()
		var rail := board.find_child("StoryTextBodyScroll",true,false) as VScrollBar
		rail.value = 3
		await _settle()
		_check(body.scroll_vertical == 3, "本文専用のスクロール %s" % body.scroll_vertical)
		body.text = "朝の港\n夜の港"
		body.text_changed.emit()
		board._property_rows.y.input.value = 440.0
		var canvas := board._canvas
		for index in align.item_count:
			align.select(index)
			align.item_selected.emit(index)
			var frame: Dictionary = canvas._pose.texts[0]
			var rect := Geometry._text_bounds(canvas, frame)
			_check(rect.has_area() and frame.pose.anchor == index and board.Cuts.validate(board.shot).is_empty(), "揃え %d" % index)
			if index == 0:
				_check(rect.position.is_equal_approx(Vector2(frame.pose.x, frame.pose.y)), "左上")
			if index == 8:
				_check(rect.end.is_equal_approx(Vector2(frame.pose.x, frame.pose.y)), "右下")
			if index == 9:
				_check(canvas._frame_layout(frame).lines.size() == 6 and rect.size.y > rect.size.x, "縦書き2列")
		for index in picker.item_count:
			picker.select(index)
			picker.item_selected.emit(index)
			await process_frame
			if index == 1 or index == 2:
				var restored: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
				var pose: Dictionary = board.Cuts.sample(restored, 0.0).texts[0].pose
				_check(canvas.TextStyle.shadow(pose) > 0, "再読込後の影 %d" % index)
			_check(canvas._pose.texts[0].pose.decoration == index, "装飾 %d" % index)
		bold.button_pressed = true
		italic.button_pressed = true
		await _settle()
		var font: Font = canvas._frame_layout(canvas._pose.texts[0]).font
		_check(font is FontVariation and font.variation_embolden > 0 and font.variation_transform.y.x != 0, "太字と斜体を併用")
		_check(board.undo_edit() and board._current().text_style.bold and not board._current().text_style.get("italic", false), "斜体だけを取消")
		_check(board.redo_edit() and board._current().text_style.italic, "再適用")
		board.free()
	print("装飾と揃え 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
