extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		var original := board.shot.duplicate(true)
		var rows := board._property_rows
		var names := []
		for prop: String in rows:
			if rows[prop].caption.is_visible_in_tree():
				names.append(rows[prop].caption.text)
		_check(names == ["X", "Y", "不透明度", "表示速度", "文字色", "影・縁色"], str(names))
		var speaker := board.find_child("TextSpeaker", true, false)
		_check(not speaker.is_visible_in_tree() and board.find_child("TextBody", true, false).is_visible_in_tree(), "通常は本文だけ")
		_check(not board._property_details.visible and not board.find_child("StoryTrackRemove", true, false).visible, "通常表示に内部の詳細を混ぜない")
		_check(board.find_child("StoryAudioMix", true, false).visible, "場面共通の音量はテキスト固有欄から独立")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		board._show_aux_bars(true)
		await _settle()
		_check(board._property_details.visible, "補助表示でキー設定に戻れる")
		_check(speaker.is_visible_in_tree() and rows.outline_size.input.is_visible_in_tree(), "従来欄に戻せる")
		board._inspector._toggle("object")
		board._show_aux_bars(false)
		board._inspector._toggle("object")
		await _settle()
		_check(not rows.outline_size.input.is_visible_in_tree() and rows.outline_color.input.is_visible_in_tree(), "開閉でも混在しない")
		_check(board.shot == original, "切替前後で値を保つ")
		board.free()
	print("文字設定表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
