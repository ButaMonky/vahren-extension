extends "res://tests/editor_issue_1645_align_bands.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for layer in [1,3]:
			_load_rows(board,[[1,0,10],[2,24,25],[3,25,26],[6,30,41]])
			await _settle()
			var bar := board.find_child("StoryMainMenu",true,false)
			var edit := (bar.get_child(1) as MenuButton).get_popup()
			board._timeline._focus_layer(layer)
			board._timeline.frame_range.anchor = 22
			board._timeline.frame_range.current = 27
			_choose(edit,"選択範囲を切り取り")
			_check(board._layer_cursor == layer,"範囲を切り取ってもカーソルの段を保つ")
			var original := board._band_clipboard.duplicate(true)
			board.seek(41.0/60)
			if layer == 1:
				_choose(edit,"オブジェクトを貼り付け")
			else:
				var key := InputEventKey.new()
				key.ctrl_pressed = true
				key.pressed = true
				key.keycode = KEY_V
				_check(board._timeline_shortcut(key),"Ctrl+V")
			await _settle()
			_check(_frames(board) == [[0,10],[41,42],[42,43],[30,41]],"切り取った部分の最初を再生位置に置く")
			_check(board.shot.tracks.size() == 4 and board.shot.tracks[1].layer == layer and board.shot.tracks[2].layer == layer+1,"カーソル段から配置")
			_check(board._band_clipboard == original,"クリップボードを変更しない")
			if path and layer == 3:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
			_check(board.undo_edit() and board._layer_cursor == layer and board.shot.tracks.size() == 2,"取り消しで段を復元")
		board.free()
	print("貼り付け先 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
