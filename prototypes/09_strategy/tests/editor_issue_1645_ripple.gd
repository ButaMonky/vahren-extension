extends "res://tests/editor_issue_1645_align_bands.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var rows := [[1,3,11],[1,20,35],[1,60,90],[2,16,26],[2,50,80],[3,24,39]]
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_load_rows(board, rows, ["t0","t2","t4","t5"])
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var before := board.shot.duplicate(true)
		for cut in [false,true]:
			var label := "切り取りして詰める" if cut else "左側に詰める"
			var expected := [[3,11],[44,74],[39,69],[24,39]] if cut else [[3,11],[12,27],[52,82],[0,10],[34,64],[24,39]]
			for context in [false,true]:
				var menu := edit
				var action := "オブジェクトを" + label
				if context:
					board._open_band_menu(1)
					await _settle()
					menu = board.find_child("StoryBandMenu",true,false) as PopupMenu
					action = label
				_check(not _disabled(menu,action),action)
				_choose(menu,action)
				menu.hide()
				await _settle()
				_check(_frames(board) == expected, "%s %s" % [label,_frames(board)])
				if cut:
					_check(board._band_clipboard.size() == 2, "選択帯だけを切り取り")
				elif path and context:
					root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
				_check(board.undo_edit() and board.shot == before, "後続も一括取消")
				_check(board.redo_edit() and _frames(board) == expected,"やり直し")
				board.undo_edit()
		_load_rows(board,rows)
		Align.ripple(board,false)
		_check(_frames(board) == [[0,8],[9,24],[25,55],[0,10],[11,41],[0,15]], "段別に全ての空白を詰める")
		_load_rows(board,rows,["t1","t2","t3","t4","t5"])
		Align.ripple(board,true)
		_check(_frames(board) == [[11,26],[51,81],[16,26],[50,80],[24,39]], "先頭の長さだけ詰める")
		_load_rows(board,rows,["t0","t2","t4","t5"])
		board.shot.tracks[4].locked = true
		var locked := board.shot.duplicate(true)
		for cut in [false,true]:
			Align.ripple(board,cut)
			_check(board.shot == locked,"後続の鍵で全段を維持")
		_load_rows(board,[[1,3,7],[1,10,17],[1,30,40],[1,52,59],[2,0,8],[2,25,44]],["t2","t3","t5"])
		Align.ripple(board,false)
		_check(_frames(board) == [[0,4],[5,12],[25,35],[47,54],[0,8],[25,44]], "空白の累積")
		board.undo_edit()
		Align.ripple(board,true)
		_check(_frames(board) == [[17,27],[39,46],[16,35]], "切り取った長さの累積")
		_load_rows(board,[[1,3,7],[1,10,17],[1,30,40],[1,52,59]],["t1","t3"])
		Align.ripple(board,true)
		_check(_frames(board) == [[5,12],[36,43]], "選択帯の間に未選択帯がある場合")
		board.free()
	print("左詰め 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
