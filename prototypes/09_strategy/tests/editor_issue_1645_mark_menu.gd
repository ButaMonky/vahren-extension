extends "res://tests/editor_issue_1645_ruler_menu.gd"


func _mark_menu(board: Control, at: float) -> PopupMenu:
	var line: Control = board._timeline
	await _right(line, Vector2(line.pixel(at), line._scroll_y() + 22))
	return board.find_child("StoryRulerMenu", true, false)


func _drag(line: Control, at: float, distance: float, twice := false) -> void:
	var start := Vector2(line.pixel(at), line._scroll_y() + 22)
	var end := start + Vector2(distance, 0)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.double_click = twice and pressed
		event.position = start if pressed else end
		line._gui_input(event)
		if pressed and not twice:
			var motion := InputEventMouseMotion.new()
			motion.position = end
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			line._gui_input(motion)
	await _settle()


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 20.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 2, "start": 0.0, "end": 5.0, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		var line := board._timeline
		line.set_scale_level(20, 0.0)
		board.seek(0.5)
		var menu := await _mark_menu(board, 2.0)
		_choose(menu, "フレームをマーク")
		menu.hide()
		await _settle()
		var dialog := root.find_child("StoryMarkDialog", true, false) as Window
		_check(dialog.visible and dialog.memo.has_focus() and board._markers().is_empty(), "確定前は追加しない")
		_check(dialog.size == Vector2i(351, 45) and dialog.memo.get_rect() == Rect2(39, 12, 300, 21), "実機と同じメモ窓と入力領域")
		dialog.memo.text = "船着場"
		for down in [true, false]:
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.pressed = down
			dialog.push_input(enter, true)
		await _settle()
		_check(board.time == 0.5 and board._markers()[0].name == "船着場" and board._markers()[0].time == 2.0, "位置とメモ")
		menu = await _mark_menu(board, 2.0)
		_check(menu.get_item_text(0) == "マークのメモを変更" and menu.get_item_text(1) == "マークを削除" and not menu.is_item_checked(2), "専用メニュー")
		_choose(menu, "マークをロック")
		menu.hide()
		await _settle()
		var history: int = board.get_edit_history().position
		await _drag(line, 2.0, 40)
		_check(board.time == 0.5 and board._markers()[0].time == 2.0 and board.get_edit_history().position == history and not board._marker_seconds.editable, "ロック中は動かない")
		menu = await _mark_menu(board, 2.0)
		_check(menu.is_item_checked(2), "ロック状態を表示")
		_choose(menu, "マークをロック")
		menu.hide()
		await _settle()
		await _drag(line, 2.0, 40)
		var at: float = board._markers()[0].time
		_check(is_equal_approx(line.pixel(at) - line.pixel(2.0), 40.0) and board.time == 0.5, "解除後は再生位置を維持して移動")
		await _drag(line, at, 0, true)
		dialog = root.find_child("StoryMarkDialog", true, false)
		_check(dialog.memo.get_selected_text() == "船着場", "ダブルクリックで既存メモ全選択")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		dialog.memo.text = "渡し舟"
		dialog.memo.text_submitted.emit(dialog.memo.text)
		await _settle()
		_check(board._markers()[0].name == "渡し舟" and board.time == 0.5, "変更を反映")
		menu = await _mark_menu(board, at)
		_choose(menu, "マークのメモを変更")
		menu.hide()
		await _settle()
		dialog = root.find_child("StoryMarkDialog", true, false)
		dialog.memo.text = "取消"
		dialog.close_requested.emit()
		await _settle()
		_check(board._markers()[0].name == "渡し舟", "閉じると変更なし")
		menu = await _mark_menu(board, at)
		_choose(menu, "マークを削除")
		menu.hide()
		await _settle()
		_check(board._markers().is_empty() and board.undo_edit() and board._markers()[0].name == "渡し舟", "削除と取り消し")
		var bar := board.find_child("StoryTimelineScale", true, false) as Control
		_check(bar.size.y == 20 and bar._thumb().position.y == 4, "倍率列とつまみの上下余白")
		await _mark_scene_guard(board)
		board.free()
	print("マークの操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# レイヤー編集とは別のシーン一覧窓に、行を選ぶ操作を送る。
func _select_scene(panel: Control, row: int) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = panel.get_global_transform_with_canvas() * Vector2(43, panel.SCENE_TOP + (row + 0.5) * panel.LIST_ROW)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		panel.get_window().push_input(event, true)
	await _settle()


# 同名・同じ内容の別シーンには追加しない。元のシーンへ戻った場合は通常どおり確定する。
func _mark_scene_guard(board: Board) -> void:
	var layout := board._panel_layout
	layout._set_open("scenes", true)
	layout._detach("timeline")
	layout._detach("scenes")
	await _settle()
	var line := board._timeline
	var host := line.get_window()
	if host != root:
		host.size = Vector2i(930, 350)
		await _settle()
	var scenes := board._scenes
	_check(host != root and scenes.get_window() != root and host != scenes.get_window(), "目盛りと一覧を別々の窓に分離")
	for mode in ["追加", "変更", "往復"]:
		var scene := {"scene_name":"同名", "duration":8.0, "tracks":[],
			"markers":[{"name":"鍵", "time":1.0, "locked":true}, {"name":"目印 2", "time":3.0, "no_memo":true}]}
		var a := {"id":"a", "shot":scene}
		var b := {"id":"b", "shot":scene.duplicate(true)}
		var model := {"duration":8.0, "tracks":[], "editor_scenes":[a,b]}
		board.edit_shot(model)
		var original := model.duplicate(true)
		var nav := board._navigation
		nav.switch_scene(board, b)
		board.seek(0.75)
		nav.switch_scene(board, a)
		board.seek(1.25)
		line.set_scale_level(20, 0.0)
		await _settle()
		await _right(line, Vector2(line.pixel(1.0 if mode == "変更" else 2.0), line._scroll_y() + 22))
		var menu := host.find_child("StoryRulerMenu", true, false) as PopupMenu
		_choose(menu, "マークのメモを変更" if mode == "変更" else "フレームをマーク")
		menu.hide()
		await _settle()
		var dialog := host.find_child("StoryMarkDialog", true, false) as Window
		_check(dialog.visible and dialog.exclusive and is_same(board.shot, a.shot), mode + "：元の窓で開く")
		dialog.memo.text = "" if mode == "往復" else "元のシーン用"
		await _select_scene(scenes, 2)
		_check(is_same(board.shot, b.shot) and board.time == 0.75 and model == original, mode + "：同名の別シーンへ")
		if mode == "往復":
			await _select_scene(scenes, 1)
			_check(is_same(board.shot, a.shot) and board.time == 1.25, "元のシーンへ戻る")
		var history := board.get_edit_history()
		var at := board.time
		dialog.memo.text_submitted.emit(dialog.memo.text)
		await _settle()
		_check(not is_instance_valid(dialog) and board.time == at, mode + "：時刻を変えず閉じる")
		if mode == "往復":
			var expected := original.duplicate(true)
			expected.editor_scenes[0].shot.markers.append({"name":"目印 3", "no_memo":true, "time":2.0})
			_check(model == expected and board.get_edit_history().position == 1, "元のシーンだけに空メモを連番で追加")
			_check(board.undo_edit() and model == original and board.redo_edit() and model == expected, "追加を一度で取消・再実行")
		else:
			_check(model == original and not board.is_edit_dirty(), mode + "：別シーンには書き込まない")
			_check(board.get_edit_history() == history, mode + "：切替先の履歴を維持")
		nav.back_to(board, 0)
		if mode == "往復":
			_check(board.get_edit_history().position == 1 and board.undo_edit() and model == original, "親で取り消す")
		else:
			_check(model == original and not board.is_edit_dirty() and board.get_edit_history().position == 0, mode + "：親の履歴も維持")
	layout._integrate("timeline")
	layout._integrate("scenes")
	await _settle()
