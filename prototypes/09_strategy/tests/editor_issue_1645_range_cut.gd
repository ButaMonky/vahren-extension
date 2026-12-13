extends "res://tests/editor_issue_1645_align_bands.gd"

const RangeCut := preload("res://scripts/strategy/cutscene_range_cut.gd")
const Blank := preload("res://scripts/strategy/cutscene_blank_menu.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var rows := [[1,3,40],[2,10,24],[3,25,38],[4,23,26],[5,30,41],[6,0,21],[7,28,37]]
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_load_rows(board,rows)
		await _settle()
		var selection: RefCounted = board._timeline.frame_range
		var bar := board.find_child("StoryMainMenu",true,false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		for label: String in RangeCut.COMMANDS:
			var ripple: bool = RangeCut.COMMANDS[label]
			selection.clear()
			_check(_disabled(edit,label),"未選択では無効")
			for context in [false,true]:
				_load_rows(board,rows)
				board.seek(27.0/60)
				selection.anchor = 27
				selection.current = 22
				var before := board.shot.duplicate(true)
				var menu := Blank.build(board,8,1.0,true) if context else edit
				_check(not _disabled(menu,label),label)
				_choose(menu,label)
				if context:
					menu.free()
				await _settle()
				var expected := [[3,21],[22,34],[10,21],[22,32],[24,35],[0,21],[22,31]] if ripple else [[3,21],[28,40],[10,21],[28,38],[30,41],[0,21],[28,37]]
				_check(_frames(board) == expected, "%s %s" % [label,_frames(board)])
				_check(board._band_clipboard.size() == 4,"4断片だけを取り出す")
				_check(roundi(board.time*60) == (22 if ripple else 27) and (selection.anchor < 0) == ripple,"カーソルと範囲")
				if not ripple:
					if path and context:
						root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
					board.seek(41.0/60)
					_choose(edit,"オブジェクトを貼り付け")
					_check(_frames(board) == [[3,21],[28,40],[41,46],[10,21],[41,43],[28,38],[44,46],[42,45],[30,41],[0,21],[28,37]],"段と開始差を維持")
					_check(board.undo_edit() and _frames(board) == expected,"貼り付け取消")
				_check(board.undo_edit() and board.shot == before,"切り取り取消")
				_check(board.redo_edit() and _frames(board) == expected,"再実行")
			_load_rows(board,rows)
			board.shot.tracks[0].locked = true
			selection.anchor = 22
			selection.current = 27
			RangeCut.apply(board,label)
			_check(_frames(board)[0] == [3,40] and board._band_clipboard.size() == 3,"鍵の段を除外")
		_load_rows(board,[[1,0,9],[1,10,39],[2,10,39]])
		board.shot.tracks[0].locked = true
		selection.anchor = 22
		selection.current = 27
		RangeCut.apply(board,"選択範囲を切り取りして詰める")
		_check(_frames(board) == [[0,9],[10,39],[10,21],[22,33]],"一部に鍵がある段全体を保護")
		board.edit_shot({"duration":3.0,"tracks":[{"id":"a","kind":"text","start":0.0,"end":1.0,"properties":{"text":"a"},"keys":{"x":[[0.0,0.0],[1.0,60.0]]}}]})
		selection.anchor = 22
		selection.current = 22
		RangeCut.apply(board,"選択範囲を切り取りして詰める")
		_check(_frames(board) == [[0,21],[22,58]] and board.shot.tracks[1].get("layer") == 1,"1コマと段の維持")
		_check(is_equal_approx(board.shot.tracks[1].start - board.shot.tracks[1].key_start,23.0/60),"曲線を元の23コマから読む")
		if board._band_clipboard[0].get("layer") == 1:
			board._paste_at_layer(3,1.0)
		_check(_frames(board) == [[0,21],[22,58],[60,60]] and board.shot.tracks[2].layer == 3,"余白に1コマ貼り付け")
		board.free()
	print("範囲切り取り 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
