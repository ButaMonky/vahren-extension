extends "res://tests/editor_issue_1645_align_bands.gd"

const RangeCut := preload("res://scripts/strategy/cutscene_range_cut.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var data := [[1,0,12],[2,10,34],[3,15,40,{"x":[[0.0,0.0],[25.0/60,250.0]]}],[3,48,55],[4,25,35],[5,23,24],[6,17,25]]
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_load_rows(board,data)
		await _settle()
		var bar := board.find_child("StoryMainMenu",true,false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var selection: RefCounted = board._timeline.frame_range
		_check(_disabled(edit,RangeCut.EXTRACT),"範囲なしでは無効")
		board.seek(27.0/60)
		board._copy_bands()
		var copied := board._band_clipboard.duplicate(true)
		var before := board.shot.duplicate(true)
		selection.anchor = 27
		selection.current = 22
		_choose(edit,RangeCut.EXTRACT)
		await _settle()
		var expected := [[0,12],[10,15],[15,20],[48,55],[25,27],[23,24],[17,20]]
		_check(_frames(board) == expected,"7本を一括切り出し %s" % [_frames(board)])
		_check(board._band_selection.size() == 7 and selection.anchor == 27 and selection.current == 22,"選択維持")
		_check(board._band_clipboard == copied,"切り取りとは独立")
		var pose := board.Cuts.sample(board.shot,15.0/60)
		_check(pose.texts.any(func(frame: Dictionary) -> bool: return frame.id == "t2" and is_equal_approx(frame.pose.x,70.0)),"先頭で元の22コマ目を描画")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(board.undo_edit() and board.shot == before,"一括取消")
		_check(board.redo_edit() and _frames(board) == expected,"再実行")
		board.undo_edit()
		board._select_band(0,false)
		board._open_band_menu(2)
		await _settle()
		var menu := board.find_child("StoryBandMenu",true,false) as PopupMenu
		_choose(menu,"切り出し")
		menu.hide()
		_check(_frames(board) == [[0,12],[10,34],[15,20],[48,55],[25,35],[23,24],[17,25]],"右クリックした帯だけ")
		selection.anchor = 16
		selection.current = 16
		RangeCut.extract(board)
		_check(_frames(board)[2] == [15,15] and is_equal_approx(board.Cuts.key_origin(board.shot.tracks[2]),7.0/60),"1コマの再切り出し")
		_load_rows(board,[[1,0,10]])
		selection.anchor = 2
		selection.current = 2
		RangeCut.extract(board)
		_check(board.Cuts.sample(board.shot,0.0).texts.size() == 1 and board.Cuts.sample(board.shot,1.0/60).texts.is_empty(),"1コマの次には残さない")
		board.free()
	print("帯切り出し 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
