extends "res://tests/editor_issue_1645_band_menu.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order":"free", "tracks":[
		{"id":"a","kind":"text","layer":3,"start":0.5,"end":6.5,"properties":{"text":"テスト"}}]})
	board._select_preview_objects(PackedStringArray(["a"]), "a")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		board._show_track_status("")
		await _settle()
		var rect: Rect2 = board._timeline.get_global_rect()
		var bar: Control = board._status
		var notice: Label = board._track_status
		var point := rect.position + Vector2(160, board._timeline.HEADER + 2.5 * board._timeline.row_height)
		board._show_track_status("テキストを追加")
		await _settle()
		_check(board._timeline.get_global_rect() == rect and rect.has_point(point), "目盛りと段を保つ")
		_check(notice.is_visible_in_tree() and bar.get_global_rect().encloses(notice.get_global_rect()), "下端に表示")
		_check(notice.size.x > 120 and bar._draw_right and notice.position.x > 150 and notice.get_rect().end.x < bar.size.x - 150, "時刻・場面と共存")
		if capture:
			root.get_texture().get_image().save_png(capture if extent.x == 1920 else capture.get_basename()+"-small.png")
		var long_text := "参照先の帯も一緒に選択してください。".repeat(12) + "\n次の行"
		board._show_track_status(long_text)
		board.seek(4.0)
		await _settle()
		_check(notice.tooltip_text == long_text and notice.text == long_text, "長い案内も全文を保持")
		_check(board._timeline.get_global_rect() == rect and bar.get_global_rect().encloses(notice.get_global_rect()), "長文でも段が動かない")
		board._show_track_status("")
		await _settle()
		_check(not notice.visible and board._timeline.get_global_rect() == rect, "消去でも段が動かない")
	board.free()
	print("時間軸の位置 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
