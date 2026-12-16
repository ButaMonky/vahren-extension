# シーンリストで右ボタンを押したままホイールを回したときの回帰試験。
# 行が入れ替わる場合と、端で動かない場合の両方をウィンドウへの合成入力で調べる。
extends "res://tests/editor_issue_1635_panel_lists.gd"


# 一覧のローカル座標を窓の座標に換算し、右ボタンの保持状態も入力に含める。
func _pointer(panel: Control, y: int, button: int, pressed := false, held := false) -> void:
	var event: InputEventMouse
	if button == 0:
		event = InputEventMouseMotion.new()
	else:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = pressed
		event = click
	event.position = panel.get_global_transform_with_canvas() * Vector2(43, y)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if held else 0
	panel.get_window().push_input(event, true)


# シーンの切替だけでなく、行やパネルのメニューだけが開く場合も見つける。
func _check_menus(panel: Control, show_list: bool, label: String) -> void:
	for key in ["StoryListMenu", "StoryPanelMenu"]:
		var menu := panel.get_window().find_child(key, true, false) as PopupMenu
		var shown := menu != null and menu.visible
		_check(shown == (show_list and key == "StoryListMenu"), label + " " + key)
		if shown:
			menu.hide()


# 右解放までにホイールを挟む操作と、単独のスクロールや右ドラッグを比較する。
func _trial(mode: String) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var entries := []
	for i in 64:
		entries.append({"id": "s%02d" % i, "shot": {"scene_name": "Scene%d" % i, "duration": 8.0, "tracks": []}})
	var model := {"duration": 8.0, "layer_order": "free", "tracks": [], "editor_scenes": entries}
	board.edit_shot(model)
	board.add_short_text()
	board.select_track(0)
	board.seek(1.25)
	var panel: Control = board._scenes
	board._panel_layout._set_open("scenes", true)
	await _settle()
	var scroll: VScrollBar = panel._scroll
	var limit := scroll.max_value - scroll.page
	_check(limit > 6 and scroll.is_visible_in_tree(), mode + " 送り可能")
	scroll.value = limit if mode == "下端" else 0.0
	var row: int = panel._row_at(Vector2(43, 65))
	_check(row >= 0 and panel._standalone.has(panel.rows[row]), mode + " 独立シーンの行を指す")
	var saved := model.duplicate(true)
	var history: Dictionary = board.get_edit_history().duplicate(true)
	_check(board.is_edit_dirty() and board.selected == 0 and board.time == 1.25, mode + " 初期状態")
	var drag: bool = mode in ["右ドラッグ", "ドラッグ後にホイール"]
	var start_y: int = 149 if drag else 65
	_pointer(panel, start_y, 0)
	if mode != "ホイール単独":
		_pointer(panel, start_y, MOUSE_BUTTON_RIGHT, true, true)
	if drag:
		_pointer(panel, 65, 0, false, true)
		_check(scroll.value == 3.0, mode + " 右ドラッグで3行")
	if mode != "右ドラッグ":
		var wheel: int = MOUSE_BUTTON_WHEEL_UP if mode == "上端" else MOUSE_BUTTON_WHEEL_DOWN
		_pointer(panel, 65, wheel, true, mode != "ホイール単独")
		_pointer(panel, 65, wheel, false, mode != "ホイール単独")
	var expected := 3.0
	if mode == "上端":
		expected = 0.0
	elif mode == "下端":
		expected = limit
	elif mode == "ドラッグ後にホイール":
		expected = 6.0
	_check(scroll.value == expected and is_same(board.shot, model), mode + " 解放前の送りと編集面")
	if mode in ["微動", "ドラッグ後にホイール"]:
		_pointer(panel, 66, 0, false, true)
		_check(scroll.value == expected, mode + " 1px動かしても巻き戻さない")
	if mode != "ホイール単独":
		_pointer(panel, 65, MOUSE_BUTTON_RIGHT)
	await _settle()
	_check_menus(panel, false, mode)
	_check(is_same(board.shot, model) and board.time == 1.25 and board.selected == 0, mode + " 編集面・時刻・選択")
	_check(model == saved and board.get_edit_history() == history and board.is_edit_dirty(), mode + " 内容・履歴・未保存")
	_check(scroll.value == expected, mode + " 送りを維持")
	if mode in ["中央", "ホイール単独"] and is_same(board.shot, model):
		_pointer(panel, 65, MOUSE_BUTTON_RIGHT, true, true)
		_pointer(panel, 65, MOUSE_BUTTON_RIGHT)
		await _settle()
		_check(is_same(board.shot, entries[3].shot), mode + " 押し直すと送り先の行が開く")
		_check_menus(panel, true, mode + " 通常の右クリック")
	board.free()
	await _settle()


# 独立したシーンを用意し、各操作の状態が次の試験に残らないようにする。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for mode in ["中央", "上端", "下端", "微動", "ドラッグ後にホイール", "ホイール単独", "右ドラッグ"]:
			await _trial(mode)
	print("シーン右保持ホイール 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
