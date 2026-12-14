extends "res://tests/editor_issue_1636_marker_layer.gd"


func _pointer(panel: Control, y: int, button: int, pressed := false, dragging := false) -> void:
	var point := panel.get_global_transform_with_canvas() * Vector2(36, y)
	var event: InputEventMouse
	if button:
		var click := InputEventMouseButton.new()
		click.pressed = pressed
		click.button_index = button
		if dragging:
			click.button_mask = MOUSE_BUTTON_MASK_RIGHT
		event = click
	else:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if dragging else 0
	event.position = point
	event.global_position = point
	panel.get_window().push_input(event, true)


func _right(panel: Control, y: int, shift: int) -> void:
	_pointer(panel, y, 0)
	_pointer(panel, y, MOUSE_BUTTON_RIGHT, true)
	await _settle()
	_check(panel.get_window().find_child("StoryPanelMenu", true, false) == null, "押下で配置を開かない")
	_pointer(panel, y + shift, 0, false, true)
	_pointer(panel, y + shift, MOUSE_BUTTON_RIGHT)
	await _settle()


# ホイール後に右を離しても、押した行・送り先の行や配置のメニューは開かない。
func _wheel_held(panel: Control, wheel: int, expected: float, nudge := false) -> void:
	_pointer(panel, 65, 0)
	_pointer(panel, 65, MOUSE_BUTTON_RIGHT, true, true)
	_pointer(panel, 65, wheel, true, true)
	_pointer(panel, 65, wheel, false, true)
	if nudge:
		_pointer(panel, 66, 0, false, true)
	_pointer(panel, 65, MOUSE_BUTTON_RIGHT)
	await _settle()
	_check(is_equal_approx(panel._scroll.value, expected), "右保持中のホイール送りを維持 %s" % expected)
	for popup in ["StoryMarkerMenu", "StoryPanelMenu"]:
		var menu := panel.get_window().find_child(popup, true, false) as PopupMenu
		_check(menu == null or not menu.visible, "右保持中のホイール後は表示しない %s 位置 %s" % [popup, expected])
		if menu:
			menu.hide()
			await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var markers := []
		for i in range(63,-1,-1):
			markers.append({"time":i / 3.0,"name":"目印 %02d" % i})
		board.edit_shot({"duration":24.0,"layer_order":"free","tracks":[],"markers":markers})
		board._panel_layout._set_open("markers",true)
		var panel := board._mark_panel
		await _settle()
		if extent.y == 1080:
			var split := board.find_child("StoryColumnSplit",true,false) as SplitContainer
			split.split_offset += 149 - int(panel.size.x)
			await _settle()
			_check(panel.size.x == 149,"実機と同じ列幅 %s" % panel.size.x)
		# 標準テーマでは矢印が空のため、テーマの送りボタンを有効にして実際に押す。
		var scroll := panel._scroll
		var arrow := Image.create(10, 10, false, Image.FORMAT_RGBA8)
		arrow.fill(Color.WHITE)
		scroll.add_theme_icon_override("increment", ImageTexture.create_from_image(arrow))
		await _settle()
		for pressed in [true,false]:
			var step := InputEventMouseButton.new()
			step.button_index = MOUSE_BUTTON_LEFT
			step.pressed = pressed
			step.position = scroll.get_global_rect().end - Vector2(4,4)
			step.global_position = step.position
			root.push_input(step,true)
		await _settle()
		_check(scroll.value == 1, "送りボタンで1行 %s" % scroll.value)
		scroll.remove_theme_icon_override("increment")
		scroll.value = 0
		await _settle()
		var before := board.shot.duplicate(true)
		var at := board.time
		_check(panel._row_at(Vector2(36,50)) == 0 and panel._row_at(Vector2(36,51)) == 1, "実機の行境界")
		var selected := board._marker_index
		var history := board.get_edit_history().duplicate(true)
		await _wheel_held(panel, MOUSE_BUTTON_WHEEL_UP, 0.0)
		var bottom := scroll.max_value - scroll.page
		scroll.value = bottom
		await _wheel_held(panel, MOUSE_BUTTON_WHEEL_DOWN, bottom)
		scroll.value = 0
		await _wheel_held(panel, MOUSE_BUTTON_WHEEL_DOWN, 3.0, true)
		_check(board.shot == before and board.time == at and board._marker_index == selected and board.get_edit_history() == history, "右保持中も作品・時刻・選択・履歴を保持")
		scroll.value = 0
		await _right(panel,100,-14)
		_check(is_equal_approx(panel._scroll.value,0.5), "14px送る")
		_check(panel._row_at(Vector2(36,36)) == 0 and panel._row_at(Vector2(36,37)) == 1, "半行の境界")
		await _right(panel,110,-70)
		_check(is_equal_approx(panel._scroll.value,3.0) and root.find_child("StoryMarkerMenu",true,false) == null, "3行送る")
		_check(board.shot == before and board.time == at, "時刻と内容を保持")
		_pointer(panel,36,MOUSE_BUTTON_LEFT,true)
		_pointer(panel,36,MOUSE_BUTTON_LEFT)
		await _settle()
		_check(board._marker_index == 60 and is_equal_approx(board.time,1.0), "時刻順で見える先頭を選択")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(capture.replace(".png","-%d.png" % extent.y))
		scroll.value = 0
		await _wheel_held(panel, MOUSE_BUTTON_WHEEL_DOWN, 3.0)
		await _right(panel,65,0)
		var menu := root.find_child("StoryMarkerMenu",true,false) as PopupMenu
		_check(menu != null and menu.visible and menu.get_item_text(0) == "マークのメモを変更" and menu.get_item_text(1) == "マークを削除","マーク行のメニュー")
		if menu:
			menu.hide()
			menu.id_pressed.emit(1)
			await _settle()
		_check(board._markers().size() == 63 and board._markers()[59].name == "目印 03","選択外の04だけ削除")
		await _right(panel,10,0)
		var empty := root.find_child("StoryPanelMenu",true,false) as PopupMenu
		_check(empty != null and empty.item_count == 1,"見出しは配置のみ")
		if empty:
			empty.hide()
			await _settle()
		board._panel_layout._detach("markers")
		await _settle()
		var win := panel.get_window()
		panel._scroll.value = 0
		await _settle()
		await _right(panel,90,-56)
		_check(win != root and panel._scroll.value == 2,"別窓で2行送る %s %s" % [panel._scroll.value,panel.size])
		await _wheel_held(panel, MOUSE_BUTTON_WHEEL_DOWN, 5.0)
		panel._scroll.value = 2
		await _right(panel,36,0)
		menu = win.find_child("StoryMarkerMenu",true,false) as PopupMenu
		if menu:
			menu.hide()
			menu.id_pressed.emit(0)
			await _settle()
		var dialog := win.find_child("StoryMarkDialog",true,false) as Window
		_check(dialog != null and dialog.visible and dialog.memo.text == "目印 02","別窓のメモ")
		if dialog:
			dialog.memo.text = "朝の門"
			dialog._submit()
			await _settle()
		_check(board._markers()[60].name == "朝の門","別窓の行だけ変更")
		board._panel_layout._integrate("markers")
		await _settle()
		await _mark_release_identity(board, panel)
		board.free()
	print("マーク送り 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))

# 履歴操作は時間軸の入力経路へ送り、右ボタンの押下は保持したままにする。
func _mark_history(forward: bool) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_Z
		key.physical_keycode = KEY_Z
		key.ctrl_pressed = true
		key.shift_pressed = forward
		key.pressed = pressed
		root.push_input(key, true)
	await _settle()


func _marker_at_first(board: Control, panel: Control) -> Dictionary:
	var index: int = panel.rows[0]
	return board._markers()[index]


func _release_marker_menu(panel: Control, y: int) -> bool:
	_pointer(panel, y, MOUSE_BUTTON_RIGHT)
	await _settle()
	var visible_popup := false
	for name: String in ["StoryMarkerMenu", "StoryPanelMenu"]:
		var popup := panel.get_window().find_child(name, true, false) as PopupMenu
		if popup and popup.visible:
			visible_popup = true
			popup.hide()
	await _settle()
	return visible_popup


func _mark_release_identity(board: Control, panel: Control) -> void:
	const FIRST := 34
	for forward in [false, true]:
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [],
			"markers": [{"time": 2.0, "name": "A"}, {"time": 4.0, "name": "B"}]})
		board.seek(1.0)
		board._add_marker()
		board._timeline.grab_focus()
		await _settle()
		if forward:
			await _mark_history(false)
		var original := _marker_at_first(board, panel)
		_pointer(panel, FIRST, MOUSE_BUTTON_RIGHT, true, true)
		await _settle()
		await _mark_history(forward)
		var active := _marker_at_first(board, panel)
		_check(not is_same(active, original) and active.name != original.name, "履歴操作で同じ座標の目印が替わる %s" % forward)
		var before: Dictionary = board.shot.duplicate(true)
		var history: Dictionary = board.get_edit_history().duplicate(true)
		var time: float = board.time
		var selected: int = board._marker_index
		_check(not await _release_marker_menu(panel, FIRST), "履歴操作後に別の目印のメニューを開かない %s" % forward)
		_check(board.shot == before and board.get_edit_history() == history and board.time == time
			and board._marker_index == selected, "右解放で内容・履歴・時刻・選択を変えない %s" % forward)
		_pointer(panel, FIRST, MOUSE_BUTTON_RIGHT, true, true)
		await _settle()
		_check(await _release_marker_menu(panel, FIRST), "次の通常右クリックは戻る %s" % forward)

	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [],
		"markers": [{"time": 2.0, "name": "同じ"}, {"time": 2.0, "name": "同じ"}]})
	await _settle()
	var index: int = panel.rows[0]
	var markers: Array = board._markers()
	var original: Dictionary = markers[index]
	_pointer(panel, FIRST, MOUSE_BUTTON_RIGHT, true, true)
	await _settle()
	markers[index] = original.duplicate(true)
	_check(markers[index] == original and not is_same(markers[index], original), "同じ名前・時刻・内容の別目印を用意")
	_check(not await _release_marker_menu(panel, FIRST), "内容が同じ別目印のメニューを開かない")

	# 配列とマークの参照を共有した別の面でも、右押下を引き継がない。
	var original_shot: Dictionary = board.shot
	_pointer(panel, FIRST, MOUSE_BUTTON_RIGHT, true, true)
	await _settle()
	board.shot = original_shot.duplicate(false)
	_check(not is_same(board.shot, original_shot) and is_same(_marker_at_first(board, panel), markers[index]),
		"別の面に同じ目印の参照がある対照")
	_check(not await _release_marker_menu(panel, FIRST), "別の面に右押下を持ち越さない")
	board.shot = original_shot

	_pointer(panel, 120, MOUSE_BUTTON_RIGHT, true, true)
	await _settle()
	_pointer(panel, 120, MOUSE_BUTTON_RIGHT)
	await _settle()
	var empty := panel.get_window().find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(empty != null and empty.visible and empty.item_count == 1, "通常の余白右クリックは配置だけ開く")
	if empty:
		empty.hide()
		await _settle()
