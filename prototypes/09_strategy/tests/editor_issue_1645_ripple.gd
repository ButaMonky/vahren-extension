extends "res://tests/editor_issue_1645_align_bands.gd"


# 表示用に丸めたコマ番号だけでなく、開始を含み終了を含まない実際の字幕を調べる。
func _text_at(board: Control, id: String, frame: int) -> bool:
	for text: Dictionary in board.Cuts.sample(board.shot, frame / 60.0, false).texts:
		if text.id == id:
			return true
	return false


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
				var checks := [
					["t2",43,false], ["t2",44,true], ["t2",45,true], ["t2",74,true], ["t2",75,false]
				] if cut else [
					["t3",10,true], ["t3",11,false], ["t3",12,false],
					["t4",34,true], ["t4",64,true], ["t4",65,false], ["t4",66,false]
				]
				for c: Array in checks:
					_check(_text_at(board,c[0],c[1]) == c[2], "%s %s %dコマ目の字幕" % [label,c[0],c[1]])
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
		_load_rows(board, [[1,3,11],[1,20,35,{"x":[[0.0,10.0],[0.2,20.0]]}],[1,60.25,82.5]], ["t0","t2"])
		board.shot.tracks[0].end += 5e-13
		board.shot.tracks[1].key_start = 15.0 / 60.0
		Align.ripple(board,false)
		var tracks: Array = board.shot.tracks
		_check(tracks[1].start == tracks[0].end, "先行帯の終端より手前へ戻さない")
		_check(absf(tracks[1].start - tracks[1].key_start - 5.0/60.0) < 1e-11, "曲線の読み始めとの差を維持")
		_check(absf(tracks[2].start - 52.25/60.0) < 1e-11 and absf(tracks[2].end - 75.5/60.0) < 1e-11, "後続の端数を維持")
		var sound := {"id":"s","kind":"audio","source":"","layer":1,"start":31.0/60.0,"end":1.0,
			"source_clock":[31.0/60.0,0.25],"properties":{}}
		var head := {"id":"a","kind":"text","layer":1,"start":0.0,"end":1.0/60.0,"properties":{"text":"先行"}}
		board.edit_shot({"duration":3.0,"layer_order":"free","tracks":[head,sound]})
		board._select_band(1,false)
		Align.ripple(board,false)
		var shifted: Dictionary = board.shot.tracks[1]
		_check(shifted.start == 1.0/60.0 and shifted.source_clock == [shifted.start,0.25], "元から一致する音声時計も開始と同じ値")
		_check(board.undo_edit() and board.shot.tracks[1].source_clock == [31.0/60.0,0.25], "元の素材時計は変更しない")
		var original := {"id":"b","kind":"text","layer":1,"start":0.0,"end":1.0,"properties":{"text":"字幕"},
			"keys":{"x":[[0.0,10.0,"step"],[33.0/60.0,20.0,"step"]]}}
		var right: Dictionary = board.Cuts.split_parts(original,32.0/60.0,"c")[1]
		board.edit_shot({"duration":3.0,"layer_order":"free","tracks":[head,right]})
		board._select_band(0,false)
		Align.ripple(board,true)
		var text: Array = board.Cuts.sample(board.shot,32.0/60.0,false).texts
		_check(board.shot.tracks.size() == 1 and text.size() == 1 and text[0].pose.x == 20.0, "分割右片の段階キーは33から32コマ目に移る")
		board.free()
	print("左詰め 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
