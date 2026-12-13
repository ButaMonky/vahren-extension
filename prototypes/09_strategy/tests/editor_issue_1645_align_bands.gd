extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const Align := preload("res://scripts/strategy/cutscene_band_alignment.gd")


func _load_rows(board: Control, data: Array, skip := []) -> void:
	var tracks := []
	for r in data:
		var id := "t%d" % tracks.size()
		tracks.append({"id":id,"kind":"text","layer":r[0],"start":r[1]/60.0,"end":(r[2]+1)/60.0,"properties":{"text":id}})
		if r.size() > 3:
			tracks.back()["keys"] = r[3]
	board.edit_shot({"duration":3.0,"layer_order":"free","tracks":tracks})
	var ids := PackedStringArray()
	for t in tracks:
		if t.id not in skip:
			ids.append(t.id)
	board._select_preview_objects(ids, ids[0])


func _frames(board: Control) -> Array:
	var result := []
	for t in board.shot.tracks:
		result.append([roundi(t.start*60),roundi(t.end*60)-1])
	return result


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var labels := Align.COMMANDS.keys()
	var expected := [
		[[30,69],[30,34],[30,59],[90,119]],
		[[10,119],[20,119],[30,59],[90,119]],
		[[30,119],[30,119],[30,59],[90,119]],
		[[30,89],[30,44],[30,59],[60,89]],
		[[60,119],[105,119],[60,89],[90,119]],
		[[10,69],[20,34],[30,74],[75,119]]]
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_load_rows(board, [[1,10,69],[2,20,34],[3,30,59],[3,90,119]])
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var menu := _sub(edit, "オブジェクト整列")
		var before := board.shot.duplicate(true)
		for i in labels.size():
			_check(not _disabled(menu,labels[i]), labels[i])
			if i % 2 == 0:
				_choose(menu, labels[i])
			else:
				board._open_band_menu(3)
				await _settle()
				var popup := board.find_child("StoryBandMenu", true, false) as PopupMenu
				_check(not _disabled(popup,"整列"), "右クリックで整列")
				_choose(_sub(popup,"整列"),labels[i])
				popup.hide()
			await _settle()
			_check(_frames(board) == expected[i], "%s %s" % [labels[i],_frames(board)])
			_check(board._band_selection.size() == 4 and board.Cuts.validate(board.shot).is_empty(), "選択を維持")
			if path and i == 3:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
			_check(board.undo_edit() and board.shot == before, "一括取消")
			_check(board.redo_edit() and _frames(board) == expected[i], "再実行")
			board.undo_edit()
		_load_rows(board, [[1,0,14],[1,20,29],[1,45,59],[2,0,69],[3,5,54]], ["t0","t2"])
		_choose(menu,labels[2])
		_check(_frames(board) == [[0,14],[15,44],[45,59],[5,54],[5,54]], "前後の非選択帯で止める")
		board.undo_edit()
		_choose(menu,labels[4])
		_check(_frames(board) == [[0,14],[35,44],[45,59],[0,69],[5,54]], "先頭を越えると0で止める")
		_load_rows(board, [[1,0,2],[1,5,8],[1,10,30],[2,0,1],[2,4,8],[2,11,31]])
		_choose(menu,labels[5])
		_check(_frames(board) == [[0,10],[11,20],[21,30],[0,10],[11,21],[22,31]], "均等割りの端数")
		_load_rows(board, [[1,30,39],[1,60,79],[1,100,119],[2,25,44],[3,10,149]])
		_choose(menu,labels[2])
		_check(_frames(board) == [[10,59],[60,79],[100,119],[10,149],[10,149]], "両端は先頭だけ")
		board._select_band(0,false)
		_check(_disabled(menu,labels[0]), "単独は無効")
		_load_rows(board, [[1,0,11,{"x":[[0.0,10.0],[0.2,20.0]]}],[2,60,65]])
		var keyed := board.shot.duplicate(true)
		_choose(menu,labels[3])
		_check(_frames(board) == [[60,71],[60,65]] and board.Cuts.validate(board.shot).is_empty(), "終端キーの丸め")
		_check(board.undo_edit() and board.shot == keyed, "終端キーの取消")
		_choose(menu,labels[2])
		_check(_frames(board) == [[60,65],[60,65]] and board.shot.tracks[0]["keys"] == keyed.tracks[0]["keys"], "短縮後も曲線を保持")
		board.free()
	print("帯整列 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
