extends "res://tests/editor_issue_1645_layer_view_menu.gd"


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
		board.edit_shot({"duration": 10.0, "layer_names":{"1":"会話","2":"景色","100":"予備"}, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "name": "朝", "layer": 1, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "name": "夕", "layer": 1, "start": 4.0, "end": 7.0, "properties": {"text": "どこへ行く？"}},
			{"id":"c", "kind":"text", "layer":2, "start":7.0, "end":8.0, "properties":{"text":"遠景"}}]})
		board.select_track(0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		var command := "現在のレイヤーを複製"
		board.seek(1.0)
		var before := board.shot.duplicate(true)
		_check(not _disabled(layers, command), "レイヤー操作から複製")
		_choose(layers, command)
		await _settle()
		var tracks: Array = board.shot.tracks
		_check(tracks.size() == 5, "同じ段の2本だけ増える")
		if tracks.size() != 5:
			quit(1)
			return
		_check(board._current().id == "a" and board.time == 1.0, "元の帯とカーソルを維持")
		_check(board.shot.layer_names == {"1":"会話","2":"会話","3":"景色","101":"予備"}, "段名を複製し100を越えて移動")
		_check(tracks[4].id == "c" and tracks[4].layer == 3, "直下の段を下げる")
		for i in 2:
			var source: Dictionary = tracks[i]
			var copy: Dictionary = tracks[i+2]
			_check(source.layer == 1 and copy.layer == 2 and source.start == copy.start and source.end == copy.end, "位置")
			_check(copy.id != source.id and copy.properties == source.properties and not is_same(copy.properties, source.properties), "独立した複製")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		var after := board.shot.duplicate(true)
		_check(board.undo_edit() and board.shot == before, "一括取消")
		_check(board.redo_edit() and board.shot == after, "一括やり直し")
		board.undo_edit()
		board.select_track(0)
		_choose(layers, "現在のレイヤーをロック")
		_check(not _disabled(layers, command), "鍵付き段も複製可能")
		_choose(layers, command)
		await _settle()
		_check(board.shot.tracks.size() == 5 and board.shot.tracks[2].locked and board.shot.tracks[3].locked, "鍵も複製")
		board.free()
	print("段複製 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
