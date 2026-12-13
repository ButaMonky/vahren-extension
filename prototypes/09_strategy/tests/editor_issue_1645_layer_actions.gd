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
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "name": "朝", "layer": 1, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "name": "夕", "layer": 1, "start": 4.0, "end": 7.0, "properties": {"text": "どこへ行く？"}},
			{"id":"c", "kind":"text", "layer":2, "start":7.0, "end":8.0, "properties":{"text":"遠景"}}]})
		board.select_track(0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		edit.get_parent().show_popup()
		await _settle()
		edit.set_focused_item(_index(edit, "レイヤー操作"))
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		_check(layers.visible, "右キーでレイヤー操作")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		edit.hide()
		await _settle()
		_check(_disabled(layers, "現在のレイヤーを複製"), "未接続は無効")
		_choose(layers, "現在のレイヤーを表示/非表示")
		_check(board._preview_hidden_ids.size() == 2 and not board._preview_hidden_ids.has("c"), "同じ段だけ非表示")
		_choose(layers, "現在以外のレイヤーを表示/非表示")
		_check(board._preview_hidden_ids.keys() == ["c"], "他の段だけ非表示")
		_choose(layers, "現在以外のレイヤーを表示/非表示")
		_check(board._preview_hidden_ids.is_empty(), "全表示")
		_choose(layers, "現在のレイヤーをロック")
		_check(board.selected == -1 and board.shot.tracks[0].locked and board.shot.tracks[1].locked, "段全体に鍵")
		board.undo_edit()
		_check(board.selected == 0 and not board.shot.tracks[0].get("locked", false), "ロックを取り消す")
		board.redo_edit()
		board.select_track(1)
		_check(board.selected == -1 and not _disabled(layers, "現在のレイヤーをロック"), "やり直し後も解除可能")
		_check(_disabled(layers, "現在のレイヤーを削除"), "鍵で削除不可")
		_choose(layers, "現在のレイヤーをロック")
		_check(not board.shot.tracks[0].locked and not board.shot.tracks[1].locked, "同じ操作で解除")
		board.select_track(1)
		_choose(layers, "現在のレイヤーの上に挿入")
		_check(board.shot.tracks[0].layer == 2 and board.shot.tracks[2].layer == 3, "段挿入")
		_choose(layers, "現在のレイヤーを削除")
		_check(board.shot.tracks.size() == 1 and board.shot.tracks[0].id == "c" and board.shot.tracks[0].layer == 2, "段単位で詰める")
		board.undo_edit()
		_check(board.shot.tracks.size() == 3 and board.shot.tracks[2].layer == 3, "削除を戻す")
		board.select_track(1)
		board._layer_action(0, 3, 2)
		_choose(layers, "現在のレイヤーをロック")
		_check(not board.shot.tracks[1].locked, "右クリックと同じ操作でかけた鍵を解除")
		board.select_track(0)
		_choose(layers, "現在のレイヤーをロック")
		board.select_track(2)
		board.select_track(-1)
		_check(_disabled(layers, "現在のレイヤーをロック"), "別の選択後は持ち越さない")
		board.free()
	print("レイヤー操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
