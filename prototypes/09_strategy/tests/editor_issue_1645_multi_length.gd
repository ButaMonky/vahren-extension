extends "res://tests/editor_issue_1645_ruler_menu.gd"


func _ends(board: Control) -> Array:
	return board.shot.tracks.map(func(t: Dictionary) -> int: return roundi(t.end * 30))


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
		var tracks := []
		for row in [[1,0,30],[1,35,50],[2,10,70],[3,20,35]]:
			var id := str(tracks.size()+1)
			tracks.append({"id":"t"+id,"kind":"text","layer":row[0],"start":row[1]/30.0,
					"end":row[2]/30.0,"properties":{"text":"字幕"+id}})
		board.edit_shot({"duration":70.0/30,"layer_order":"free","tracks":tracks})
		board._select_band(2, false)
		board._select_band(3, true)
		board._select_band(0, true)
		await _settle()
		var before := board.shot.duplicate(true)
		board._open_band_menu(0)
		await _settle()
		var menu := board.find_child("StoryBandMenu", true, false) as PopupMenu
		_check(not _disabled(menu, "長さを変更"), "複数選択で右クリック")
		_choose(menu, "長さを変更")
		menu.hide()
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		for count in [90,60,90]:
			var dialog := root.find_child("StoryLengthDialog", true, false) as Window
			if not dialog:
				_check(false, "長さの入力画面")
				quit(1)
				return
			_check(dialog.frames.text == "60", "基準の帯の長さ")
			var all_selected: bool = board._band_selection.size() == 4
			if count != 60:
				dialog.frames.text = str(count)
				dialog.frames.text_changed.emit(str(count))
				_check(dialog.seconds.text == "1.5" and not dialog.ok.disabled, "1.5秒指定")
			dialog.ok.pressed.emit()
			await _settle()
			var expected := [35,50,55,65] if not all_selected else ([30,65,40,50] if count == 60 else [35,80,55,65])
			_check(_ends(board) == expected, "終端 %s 実測 %s" % [expected, _ends(board)])
			for i in tracks.size():
				_check(board.shot.tracks[i].start == before.tracks[i].start, "開始位置を維持")
			_check(roundi(board.shot.duration*30) == maxi(70,expected[1]), "場面の延長")
			var after := board.shot.duplicate(true)
			_check(board.undo_edit() and board.shot == before, "一括取消")
			_check(board.redo_edit() and board.shot == after, "一括やり直し")
			await _settle()
			if all_selected and count == 90:
				if path:
					root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
				break
			board.undo_edit()
			if not all_selected:
				board._select_band(1, true)
				board.select_track(0)
			await _settle()
			_choose(edit, "オブジェクトの長さを変更")
			await _settle()
		board.shot.tracks[2].locked = true
		board._open_band_menu(0)
		await _settle()
		menu = board.find_child("StoryBandMenu", true, false)
		_check(_disabled(menu, "長さを変更"), "鍵あり")
		menu.hide()
		board.edit_shot({"duration":3.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":1.0,"end":2.0,"properties":{"text":"一"},"keys":{"x":[[0.2,300.0]]}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":2.0,"properties":{"text":"二"}}]})
		board._select_band(0, false)
		board._select_band(1, true)
		await _settle()
		_choose(edit, "オブジェクトの長さを変更")
		await _settle()
		var window := root.find_child("StoryLengthDialog", true, false) as Window
		window.frames.text = "12"
		window.frames.text_changed.emit("12")
		window.ok.pressed.emit()
		await _settle()
		_check(_ends(board) == [36,6] and board.Cuts.validate(board.shot).is_empty(), "0.2秒の最終キーを残して確定")
		board.free()
	print("複数長さ 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
