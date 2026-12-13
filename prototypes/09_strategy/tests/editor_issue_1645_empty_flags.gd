extends "res://tests/editor_issue_1645_layer_cursor.gd"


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
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","layer":3,"start":3.0,"end":6.0,"properties":{"text":"船頭"}}]})
		board.select_track(0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		var original := board.shot.duplicate(true)
		board._layer_panel._toggle_follow(0)
		await _click_row(board._timeline, 2, 1.0)
		_choose(layers, "現在のレイヤーを表示/非表示")
		_check(board.shot == original and board._empty_hidden.has(2) and not board.can_undo_edit(), "下見だけ変更")
		_choose(layers, "現在のレイヤーをロック")
		_check(board._layer_is_locked(2) and not board._layer_is_locked(1) and board.selected == 0, "空き段だけ施錠")
		_check(board._layer_panel._lock.button_pressed and not board._layer_panel._lock.disabled, "設定パネル同期")
		_check(_disabled(layers, "現在のレイヤーを削除"), "削除不可")
		board._add_at_layer("text", 2, 0.0)
		_check(board.shot.tracks.size() == 2 and not board.KeyTools.translate_bands(board.shot, ["a"], 0.0, {"a":2}).problem.is_empty(), "追加と移動を防ぐ")
		_choose(layers, "現在のレイヤーを複製")
		await _settle()
		_check(board._layer_is_locked(2) and board._layer_is_locked(3) and board.shot.tracks[1].layer == 4, "両方施錠")
		_check(board._empty_hidden == {2:true,3:true}, "両方非表示")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(board.undo_edit() and not board._layer_is_locked(3) and board._empty_hidden == {2:true}, "複製を取り消す")
		_check(board.redo_edit() and board._layer_is_locked(3) and board._empty_hidden.has(3), "やり直す")
		board._open_layer_menu(-1, 3)
		await _settle()
		var menu := board.find_child("StoryLayerMenu", true, false) as PopupMenu
		_check(menu.is_item_checked(0) and not menu.is_item_checked(1) and not menu.is_item_disabled(0), "右クリックの状態")
		menu.index_pressed.emit(0)
		menu.hide()
		await _settle()
		_check(not board._layer_is_locked(3) and board._layer_is_locked(2), "複製だけ解錠")
		board._layer_menu_action(4, 2)
		_check(board._layer_is_locked(3) and board._empty_hidden == {3:true,4:true}, "挿入で下へ")
		board._layer_menu_action(5, 2)
		_check(board._layer_is_locked(2) and board._empty_hidden == {2:true,3:true}, "削除で上へ")
		board._add_at_layer("text", 3, 0.0)
		_check(board.shot.tracks.size() == 3 and board._preview_hidden_ids.has(board.shot.tracks[1].id) and not board._empty_hidden.has(3), "非表示の段に追加")
		_check(board.undo_edit() and board._empty_hidden.has(3), "追加取消で空き段の表示を復元")
		board.add_track("text", 0)
		_check(board._empty_hidden.has(4) and board._layer_is_locked(3), "通常挿入でも設定をずらす")
		board.edit_shot({"duration":8.0,"layer_order":"free","layer_locks":{"2":true},"tracks":[original.tracks[0]]})
		board.add_track("text")
		_check(board.shot.tracks.size() == 2 and board.Layers.problem(board.shot).is_empty() and board._layer_is_locked(2), "通常追加で鍵を避ける")
		board.undo_edit()
		var audio := "res://assets/sounds/rain_loop.wav"
		var entries: Array[Dictionary] = [{"source":audio,"audio":audio,"audio_duration":1.0}]
		_check(board._apply_dropped_media(entries, true) and board.Layers.problem(board.shot).is_empty() and board._layer_is_locked(2), "音声素材も鍵を避ける")
		board.undo_edit()
		board._toggle_layer_preview(2, false)
		var dialog := AcceptDialog.new()
		var text := TextEdit.new()
		text.text = "舟を出そう"
		var replace := CheckBox.new()
		var window := CheckBox.new()
		window.button_pressed = true
		var error := Label.new()
		for control in [text, replace, window, error]:
			dialog.add_child(control)
		board._apply_text_paste(board.shot.tracks[0], dialog, text, replace, window, error)
		_check(board.shot.tracks[0].kind == "message_window" and board._empty_hidden.has(3) and board._layer_is_locked(3), "台詞窓の自動挿入でも設定をずらす")
		board.free()
	print("空き段設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
