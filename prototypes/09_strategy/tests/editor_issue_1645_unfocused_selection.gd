extends "res://tests/editor_issue_1619_band_selection.gd"


# 実機で保存した focus と、削除操作で消えた帯の両方を確認する。
func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tracks := []
	for data in [["a",1,40,99], ["b",1,140,199], ["c",1,240,299], ["d",2,80,159], ["e",3,190,269], ["f",4,300,379]]:
		tracks.append({"id":data[0], "kind":"text", "layer":data[1], "start":data[2]/60.0, "end":(data[3]+1)/60.0,
			"properties":{"text":"舟を待つ" if data[0] == "f" else data[0]}})
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":tracks})
	_timeline = _board._timeline
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0)
	await process_frame
	_board.select_track(-1)
	var a := _point(1, 65.0/60)
	var b := _point(1, 165.0/60)
	var label := Vector2(48, a.y)
	var top := _point(1, 26.0/60)
	var bottom := _point(2, 171.0/60)
	var bar := _board.find_child("StoryMainMenu",true,false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	_state("", edit)
	_click(a)
	_state("a", edit)
	_click(a)
	_state("", edit)
	_key(KEY_DELETE,false)
	_check(_board.shot.tracks.size() == 6 and not _board.can_undo_edit(), "最後の選択解除後は削除なし")
	_click(b,true,false,true)
	_state("b", edit)
	_click(b)
	_button(top,true)
	_motion(bottom)
	_button(bottom,false)
	_state("abd", edit)
	_key(KEY_C,true)
	_check(_board._band_clipboard.size() == 3, "右欄を開かず3本複写")
	_key(KEY_DELETE,false)
	_check(_board.shot.tracks.map(func(t): return t.id) == ["c","e","f"], "選んだ3本を削除")
	_check(_board.undo_edit(), "削除取消")
	_state("abd", edit)
	await process_frame
	_click(label)
	_state("abcd", edit)
	for pos in [a,b,_point(1,260.0/60),_point(2,115.0/60)]:
		_click(pos)
	_state("", edit)
	_click(label)
	_state("abc", edit)
	_click(_point(1,260.0/60))
	_click(a)
	_click(a)
	_state("ab", edit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	await process_frame
	await RenderingServer.frame_post_draw
	if path:
		root.get_texture().get_image().save_png(path)
	_board._show_aux_bars(true)
	_check(_board._fields.visible, "その他から場面設定を開ける")
	_board._show_aux_bars(false)
	_check(not _board._fields.visible, "場面設定を閉じる")
	for op in ["オブジェクトの表示・非表示","オブジェクトのアンカー操作をロック"]:
		bar.actions[op].call()
		var entries: Dictionary = _board._anchor_locks if op.ends_with("ロック") else _board._preview_hidden_ids
		_check(entries == {"a":true,"b":true}, op)
		bar.actions[op].call()
		_check(entries.is_empty(), "再操作で戻す")
	bar.actions["上のオブジェクトでクリッピングの有効・無効"].call()
	var saved: Array = _board.shot.tracks.filter(func(track: Dictionary) -> bool: return track.has("heading")).map(func(track: Dictionary) -> String: return track.id)
	_check(saved == ["b"], "b→aの順で選んだときはbだけ")
	_key(KEY_G,true)
	_check(_board.shot.tracks[0].has("band_group") and _board.shot.tracks[0].band_group == _board.shot.tracks[1].band_group, "組を作る")
	_state("ab",edit,true)
	bar.actions["オブジェクトのグループ解除"].call()
	_check(not _board.shot.tracks[0].has("band_group") and not _board.shot.tracks[1].has("band_group"), "組を解除")
	_state("b",edit)
	bar.actions["オブジェクトの長さを変更"].call()
	await process_frame
	await process_frame
	var dialog := root.find_child("StoryLengthDialog",true,false) as Window
	if dialog:
		dialog.frames.text = "45"
		dialog.frames.text_changed.emit("45")
		dialog.ok.pressed.emit()
		await process_frame
		_check(is_equal_approx(_board.shot.tracks[1].end,185.0/60) and _board._current().is_empty(), "設定対象なしで長さ変更")
	else:
		_check(false, "長さの画面")
	_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":[
		{"id":"voice","kind":"audio","source":"","layer":1,"start":0.0,"end":4.0,"properties":{}},
		{"id":"caption","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"待って"}}]})
	_board.select_track(-1)
	await process_frame
	await process_frame
	var lock := "オブジェクトのアンカー操作をロック"
	_click(_point(1,1.0))
	_check(not bar._available(lock), "音声だけは無効")
	_click(_point(2,1.0))
	_check(bar._available(lock), "音声に字幕を加えると有効")
	bar.actions[lock].call()
	edit.about_to_popup.emit()
	_check(_board._anchor_locks == {"caption":true}, "字幕だけロック")
	_board.free()
	print("空欄Ctrl 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))


func _state(expected: String, menu: PopupMenu, grouped := false) -> void:
	var ids := _board._command_band_ids().keys()
	ids.sort()
	_check("".join(ids) == expected, "対象 " + expected + str(ids))
	_check(_board._current().is_empty() and _board._inspector.master == null and _board._inspector.title == null and (expected.is_empty() or not _board._fields.visible), "設定欄が空 " + expected)
	menu.about_to_popup.emit()
	for op in ["オブジェクトを削除","オブジェクトを切り取り","オブジェクトをコピー","オブジェクトを複製","オブジェクトの長さを変更","オブジェクト名を変更","オブジェクトの表示・非表示","オブジェクトのアンカー操作をロック","上のオブジェクトでクリッピングの有効・無効","オブジェクトのグループ化","オブジェクトのグループ解除"]:
		var enabled := not expected.is_empty()
		if op.ends_with("グループ化"):
			enabled = ids.size() > 1
		if op.ends_with("グループ解除"):
			enabled = grouped
		var index := -1
		for i in menu.item_count:
			if menu.get_item_text(i) == op:
				index = i
				break
		_check(index >= 0 and menu.is_item_disabled(index) != enabled, expected + " " + op)
