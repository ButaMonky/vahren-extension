extends "res://tests/editor_issue_1641_main_menu.gd"


func _tab(backward := false, repeat := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_TAB
		key.pressed = down
		key.echo = repeat and down
		key.shift_pressed = backward
		root.push_input(key, true)


func _track(id: String, layer: int, start: float, end: float) -> Dictionary:
	return {"id": id, "kind": "text", "layer": layer, "start": start, "end": end,
		"properties": {"text": id, "y": 200 + layer * 90}}


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lock := _track("locked", 2, 0, 8)
	lock.locked = true
	var group := _track("gate", 3, 1, 5)
	group.band_group = "pair"
	var partner := _track("mist", 4, 6, 8)
	partner.band_group = "pair"
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		_track("late", 5, 2, 7), _track("dawn", 1, 0, 2), lock,
		group, partner, _track("noon", 1, 2, 4)]})
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var multi := edit.get_node(edit.get_item_submenu(_index(edit, "オブジェクト複数選択"))) as PopupMenu
	var line := board._timeline
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.select_track(-1)
		board.seek(2.0)
		await _settle()
		line.grab_focus()
		_tab()
		_check(board._current().get("id") == "noon", "未選択から次の帯へ")
		_tab()
		_check(board._current().get("id") == "gate" and board._band_selection.has("mist"), "鍵を飛ばし組を含める")
		_tab(true)
		_check(board._current().get("id") == "noon", "逆送り")
		_tab(false, true)
		_check(board._current().get("id") == "noon", "長押しで主選択を飛ばさない")
		_check(line.has_focus(), "時間軸にフォーカスを保持")
		_choose(edit, "現在のフレームのオブジェクトを選択(逆順)")
		_check(board._current().get("id") == "late", "先頭から末尾へ")
		_choose(edit, "現在のフレームのオブジェクトを選択")
		_check(board._current().get("id") == "noon", "末尾から先頭へ")
		_choose(multi, "全てのオブジェクトを選択")
		_check(board._band_selection.size() == 5 and not board._band_selection.has("locked"), "全選択")
		_choose(multi, "現在のフレーム以降に開始するオブジェクトを選択")
		_check(board._band_selection.size() == 4 and not board._band_selection.has("dawn"), "開始境界と組")
		board.seek(119.0 / 60)
		_choose(multi, "現在のフレーム以前に終了するオブジェクトを選択")
		_check(board._band_selection == {"dawn": true}, "終了直前の最後のコマ")
		board.seek(2.0)
		_choose(multi, "現在のフレーム上にあるオブジェクトを選択")
		_check(board._band_selection == {"noon": true, "gate": true, "mist": true, "late": true}, "境界で前の帯を含めない")
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		var field := LineEdit.new()
		board.add_child(field)
		field.grab_focus()
		var selected := board.selected
		_tab()
		_check(board.selected == selected and board._band_selection.size() == 4, "入力欄のTabでは帯を変更しない")
		field.free()
		board.seek(8.0)
		_choose(multi, "現在のフレーム上にあるオブジェクトを選択")
		_check(board._current().get("id") == "mist", "場面末尾は最終コマ")
		_check(before == board.shot and history == board.get_edit_history().position, "作品と履歴を維持")
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [lock]})
	await _settle()
	_check(board.selected == -1 and line.rows.at(0).members.is_empty() and line.rows.at(1).members == [0], "鍵付き先頭でも別場面の段に更新")
	multi.about_to_popup.emit()
	_check(multi.is_item_disabled(0) and multi.is_item_disabled(3), "鍵付きのみでは選択不可")
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [_track("solo", 1, 2, 3)]})
	board.seek(1.0)
	await _settle()
	multi.about_to_popup.emit()
	edit.about_to_popup.emit()
	_check(not multi.is_item_disabled(0) and multi.is_item_disabled(3), "現在フレームだけ候補なし")
	_check(edit.is_item_disabled(_index(edit, "現在のフレームのオブジェクトを選択")), "空白で順送りを無効化")
	await _check_all_split(board, edit, multi)
	board.free()
	print("オブジェクト選択 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 全選択は設定中の帯を増やさない。実機の保存値と同じ0始まりの22コマで分割する。
func _check_all_split(board: Board, edit: PopupMenu, multi: PopupMenu) -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		for focus in [-1, 0]:
			board.edit_shot({"duration": 3.0, "layer_order": "free", "tracks": [
				_track("a", 1, 0, 30.0 / 60), _track("later", 1, 35.0 / 60, 50.0 / 60),
				_track("b", 2, 10.0 / 60, 70.0 / 60), _track("c", 4, 20.0 / 60, 35.0 / 60)]})
			board.seek(22.0 / 60)
			board.select_track(focus)
			await _settle()
			var original := board.shot.duplicate(true)
			var history := board.get_edit_history()
			_choose(multi, "全てのオブジェクトを選択")
			await _settle()
			_check(board._band_selection == {"a": true, "later": true, "b": true, "c": true}, "4本とも選択")
			_check(board.selected == focus, "全選択で元の焦点を維持")
			_check(board.shot == original and board.get_edit_history() == history, "全選択だけでは編集しない")
			_choose(edit, "オブジェクトを分割")
			await _settle()
			var split := board.shot.duplicate(true)
			var focused: bool = focus == 0
			_check(split.tracks.size() == 7 and board.get_edit_history().position == 1, "3本をまとめて分割")
			_check(board.selected == (1 if focused else -1), "元の焦点があるときだけ右片へ")
			edit.about_to_popup.emit()
			_check(edit.is_item_disabled(_index(edit, "オブジェクトを削除")) != focused, "分割後の削除可否")
			board._timeline.grab_focus()
			for down in [true, false]:
				var key := InputEventKey.new()
				key.keycode = KEY_DELETE
				key.pressed = down
				root.push_input(key, true)
			await _settle()
			if focused:
				var expected := split.duplicate(true)
				expected.tracks.remove_at(1)
				_check(board.shot == expected and board.get_edit_history().position == 2, "Deleteで右片だけ削除")
				_check(board.undo_edit() and board.shot == split, "削除を取り消す")
			else:
				_check(board.shot == split and board.get_edit_history().position == 1, "焦点なしならDeleteで変化なし")
			_check(board.undo_edit() and board.shot == original, "分割を取り消す")
			_check(board.redo_edit() and board.shot == split, "分割をやり直す")
		var lock := _track("locked", 1, 0, 1)
		lock.locked = true
		board.edit_shot({"duration": 2.0, "layer_order": "free", "tracks": [
			lock, _track("next", 2, 0, 1), _track("last", 3, 0, 1)]})
		board.select_track(-1)
		await _settle()
		_choose(multi, "全てのオブジェクトを選択")
		_check(board.selected == -1 and board._band_selection == {"next": true, "last": true}, "先頭の鍵を除外し焦点なし")
		board._timeline.grab_focus()
		_tab()
		_check(board._current().get("id") == "next", "全選択後にTabで最初の未施錠帯へ")
