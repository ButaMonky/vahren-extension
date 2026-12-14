# 実機のX移動方法メニューの順序と選択結果を確認する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var labels := ["移動無し", "直線移動", "直線移動(時間制御)", "直線移動(回転)", "補間移動", "補間移動(時間制御)", "補間移動(回転)", "ランダム移動", "瞬間移動", "移動量指定", "反復移動", "回転", "グループ化 [X,Y,Z]", "参照式", "エイリアスを作成"]
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	var before := board.shot.duplicate(true)
	var menu := await _open(board)
	_check(menu != null and menu.visible, "Xの項目を左クリック")
	if menu == null or not menu.visible:
		quit(1)
		return
	print("移動方法 ", menu.position, " ", menu.size)
	_check(menu.position.x > 1300, "項目名の近くに開く")
	_check(menu.item_count == 15, "15項目")
	for i in labels.size():
		_check(menu.get_item_text(i) == labels[i] and menu.is_item_checked(i) == (i in [0, 12]), labels[i])
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path)
	await _click_linear(menu)
	_check(board._current().get("keys", {}).has("x"), "メニューの直線移動をクリック")
	if failed:
		quit(1)
		return
	var track := board._current()
	_check(track.keys.x.size() == 2 and track.keys.y.size() == 2, "XとYの両端を作る")
	_check(board._property_rows.x.input.pair.visible and board._property_rows.y.input.pair.visible, "2欄表示")
	_check(board.undo_edit() and board.shot == before, "まとめて戻す")
	await _settle()
	await _choose(await _open(board), 12)
	menu = await _open(board)
	_check(not menu.is_item_checked(12), "連動解除")
	await _choose(menu, 1)
	_check(board._current().keys.x.size() == 2 and board._current().keys.get("y", []).is_empty(), "Xのみ")
	var methods := {2: "linear_curve", 4: "spline", 7: "random", 8: "step", 9: "rate", 10: "repeat", 1: "linear"}
	for id: int in methods:
		menu = await _open(board)
		await _choose(menu, id)
		var key: Array = board._current().keys.x[0]
		_check(key[2] == methods[id], "移動方法 " + methods[id])
		if id == 2:
			_check(board._curve_panel.curve_channel == "x" and key.size() == 3, "時間制御を接続（物全体の曲線）")
		if id in [7, 9, 10]:
			_check(board.Motion.valid_settings(key[2], key[3]).is_empty(), "移動設定")
	menu = await _open(board)
	# 参照式は #1563 でつながった。
	_check(menu.is_item_checked(1) and not menu.is_item_disabled(13), "再表示と参照式")
	await _choose(menu, 0)
	_check(not board._current().keys.has("x") and board._property_rows.x.input.strip.visible, "移動無しで1欄")
	menu = await _open(board)
	board._current().locked = true
	var locked := board.shot.duplicate(true)
	await _choose(menu, 1)
	_check(board.shot == locked, "メニューを開いてからのロック")
	menu = await _open(board)
	_check(menu == null, "ロック時は開かない")
	var sample := before.duplicate(true)
	sample.tracks[0].keys = {
		"x": [[0.0, 40.0, "repeat", {"period": 1.0, "range": 20.0}]],
		"y": [[0.0, 20.0, "random", {"seed": 7, "interval": 0.1, "range": 8.0}]],
		"opacity": [[0.0, 0.7, "rate", {"rate": 90.0, "unit": "second"}]],
	}
	board.edit_shot(sample)
	board.select_track(0)
	board.seek(0.4)
	await _settle()
	var original := board.shot.duplicate(true)
	await _choose(await _open(board), 10)
	await _choose(await _open(board, "y"), 7)
	_check(original == board.shot, "単一点の反復とランダムを再選択しても幅を維持")
	await _choose(await _open(board, "opacity"), 0)
	_check(board._current().properties.opacity == 1.0, "固定値は不透明度の上限を守る")
	_check(board.undo_edit() and board.shot == original, "固定化を取り消して移動量を復元")
	await _settle()
	root.size = Vector2i(1366, 768)
	await _settle()
	menu = await _open(board)
	print("小画面 ", menu.position, " ", menu.size, " ", root.get_visible_rect())
	_check(root.get_visible_rect().encloses(Rect2(menu.position, menu.size)), "小画面でメニューを収める")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path.get_basename() + "-small.png")
	await _click_linear(menu)
	_check(board._current().keys.x.size() == 2 and board._current().keys.x[0][2] == "linear", "小画面で直線移動")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _check_linear_reselect(board)
		await _check_group_linear(board)
	board.free()
	print("移動方法 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _open(board: Control, prop := "x") -> PopupMenu:
	var at: Vector2 = board._property_rows[prop].caption.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	root.push_input(hover, true)
	await _click(at)
	await _settle()
	return root.find_child("StoryMovementMenu", true, false) as PopupMenu


func _choose(menu: PopupMenu, id: int) -> void:
	menu.id_pressed.emit(id)
	menu.hide()
	await _settle()


func _click_linear(menu: PopupMenu) -> void:
	var point := Vector2(menu.position) + Vector2(68, 58)
	await create_timer(0.22).timeout
	var hover := InputEventMouseMotion.new()
	hover.relative = Vector2(68, 58)
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	await process_frame
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _settle()


# 直線の省略表記と明示表記のどちらでも、再選択でやり直しを失わないこと。
func _check_linear_reselect(board: Board) -> void:
	var edits: Array[int] = []
	var on_edit := func() -> void: edits.append(1)
	board.edited.connect(on_edit)
	for compact: bool in [true, false]:
		var key := [1.0, 320.0]
		if not compact:
			key.append("linear")
		var track := {"id": "caption", "kind": "text", "start": 0.0, "end": 4.0,
			"properties": {"text": "字幕"}, "keys": {"x": [[0.0, 60.0, "step"], key, [4.0, 800.0]]}}
		board.edit_shot({"duration": 4.0, "tracks": [track]})
		board.select_track(0)
		board.seek(1.5)
		await _settle()
		var original := board.shot.duplicate(true)
		var menu := await _open(board)
		_check(menu != null and menu.is_item_checked(1), "途中区間は直線移動")
		if menu == null:
			break
		await _choose(menu, 8)
		var changed := board.shot.duplicate(true)
		_check(changed.tracks[0].keys.x[1][2] == "step" and board.undo_edit() and board.shot == original, "途中区間だけ瞬間移動にして取り消す")
		await _settle()
		var history := board.get_edit_history().duplicate(true)
		menu = await _open(board)
		_check(menu != null and menu.is_item_checked(1) and board.can_redo_edit(), "直線移動に戻り、やり直せる")
		if menu == null:
			break
		edits.clear()
		await _choose(menu, 1)
		_check(board.shot == original and edits.is_empty(), "同じ直線の再選択は編集しない")
		_check(board.get_edit_history() == history and board.redo_edit() and board.shot == changed, "履歴を増やさず瞬間移動をやり直す")
	board.edited.disconnect(on_edit)


# 連動中の別の軸で変更が必要な場合は、その軸だけ実際に変更する。
func _check_group_linear(board: Board) -> void:
	var track := {"id": "axes", "kind": "text", "start": 0.0, "end": 2.0,
		"properties": {"text": "字幕"}, "keys": {
			"x": [[0.0, 200.0], [2.0, 400.0]], "y": [[0.0, 100.0, "step"], [2.0, 200.0]]}}
	board.edit_shot({"duration": 2.0, "tracks": [track]})
	board.select_track(0)
	board.seek(0.4)
	await _settle()
	var original := board.shot.duplicate(true)
	await _choose(await _open(board), 12)
	var menu := await _open(board)
	_check(menu.is_item_checked(1) and menu.is_item_checked(12), "Xの直線移動とグループ化を確認")
	await _choose(menu, 1)
	_check(board._current().keys.x == original.tracks[0].keys.x, "グループでもXは省略表記を維持")
	_check(board._current().keys.y[0][2] == "linear", "連動したYは直線移動に変更")
	_check(board.get_edit_history().position == 1 and board.undo_edit() and board.shot == original, "グループの変更を1回で戻す")
