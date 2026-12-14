extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _scene(layer: int) -> Dictionary:
	return {"duration":8.0,"layer_order":"free","tracks":[
		{"id":"gate","kind":"text","layer":layer,"start":1.0,"end":4.0,"properties":{"text":"霧の渡し場"}}]}


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := board._timeline
	var scroll := board._timeline_scroll
	var bar := board.find_child("StoryMainMenu",true,false)
	var layers := _sub((bar.get_child(1) as MenuButton).get_popup(),"レイヤー操作")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var last := Board.Layers.LAYER_HARD_MAX
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		for number: int in [100,200000,262144,last-1]:
			line._view_drag._set_height(line,48 if number >= 262144 else 32,0)
			board.edit_shot(_scene(number))
			board.select_track(0)
			await _settle()
			var original := board.shot.duplicate(true)
			_choose(layers,"現在のレイヤーの上に挿入")
			await _settle()
			_check(board.shot.tracks[0].layer == number+1,"挿入先 "+str(number))
			_check(line.rows.last_layer() == mini(last,number+4) and line.rows.occupied().size() == 1,"後ろの空きと使用段")
			scroll.scroll_vertical = 20000000
			await _settle()
			var y := int(line.HEADER + number*line.row_height + line.row_height/2)
			_check(line._row_data(Vector2(130,y)).get("layer",0) == number+1,"末尾での行判定")
			_check(y-scroll.scroll_vertical < scroll.size.y and y-scroll.scroll_vertical > line.HEADER,"移動先が画面内")
			if path and extent.x == 1920 and number == 100:
				root.get_texture().get_image().save_png(path)
			_check(board.undo_edit() and board.shot == original,"挿入の取消")
			board.select_track(0)
			board._move_selected_track(1)
			_check(board.shot.tracks[0].layer == number+1,"下へ移動")
			_check(board.undo_edit() and board.shot == original,"下移動の取消")
			board.select_track(0)
			_choose(layers,"現在のレイヤーを複製")
			await _settle()
			_check(board.shot.tracks.size() == 2 and board.shot.tracks.back().layer == number+1,"複製先")
			_check(board.undo_edit() and board.shot == original,"複製の取消")
		var named := _scene(100)
		named.layer_names = {"100":"会話","102":"効果"}
		named.layer_locks = {"101":true}
		board.edit_shot(named)
		board._layer_menu_action(4,100)
		_check(board.shot.layer_names == {"101":"会話","103":"効果"} and board.shot.layer_locks == {"102":true},"段名と鍵の追従")
		_check(board.undo_edit(),"名前付き挿入の取消")
		board.add_track("text")
		_check(board.shot.tracks.size() == 2 and board.shot.tracks.back().layer == 102,"予約段を飛ばして追加")
		board.edit_shot(_scene(last))
		board.select_track(0)
		board._move_selected_track(1)
		_check(board.shot.tracks[0].layer == last and not board.can_undo_edit(),"座標上限では下へ移動しない")
	board.free()
	print("レイヤー拡張 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
