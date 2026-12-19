extends "res://tests/editor_issue_1636_marker_layer.gd"


func _press(control: Control) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = control.get_global_rect().get_center()
		click.global_position = click.position
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		root.push_input(click, true)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		var panel := board._layer_panel
		panel.show_layer(1)
		await _settle()
		var parent := panel.get_parent()
		while parent and not parent is HSplitContainer:
			parent = parent.get_parent()
		if parent and extent.y == 1080:
			parent.split_offset += int(panel.size.x) - 596
			await _settle()
			_check(panel.size.x == 596, "実機と同じ幅")
		var start := panel.global_position
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if extent.y == 1080:
			# 鍵にマウスが乗らない状態で原寸の輪郭を取得する。
			var away := InputEventMouseMotion.new()
			away.position = Vector2(2, 2)
			away.global_position = away.position
			root.push_input(away, true)
			await _settle()
		var frame := root.get_texture().get_image()
		if extent.y == 1080:
			_check_unlocked_icon(frame, panel._lock)
		if not capture.is_empty():
			frame.get_region(Rect2i(panel.get_global_rect())).save_png(capture.replace(".png", "-%d.png" % extent.y))
		_check(panel._title.text == "Layer1" and panel._title.global_position.x == start.x + 24, "見出し")
		var index := 0
		var first: Control = panel._fields.X.get_parent().get_child(0).get_child(0)
		_check(first.size == Vector2(96,22), "項目名の寸法")
		for key: String in ["X","Y","音量","左右"]:
			var value: Control = panel._fields[key]
			var at: Vector2 = value.bar.global_position - start
			_check(value._display_number() == ["0","0","100.0","0.0"][index], key + " 桁")
			_check(at == Vector2(119, [54,78,126,150][index]) and value.bar.size.y == 22, key + " 位置 %s %s" % [at,value.bar.size])
			index += 1
		var x: Control = panel._fields.X
		_check(frame.get_pixelv(Vector2i(start)+Vector2i(121,60)).to_html(false) == "606060", "枠なしの数値欄")
		var hover := InputEventMouseMotion.new()
		hover.position = x.bar.get_global_rect().get_center()
		hover.global_position = hover.position
		root.push_input(hover, true)
		for down in [true, false]:
			var right := InputEventMouseButton.new()
			right.position = hover.position
			right.global_position = hover.position
			right.button_index = MOUSE_BUTTON_RIGHT
			right.pressed = down
			root.push_input(right, true)
		await _settle()
		var popup := board.find_child("StoryLayerPanelMenu", true, false) as PopupMenu
		_check(popup != null and popup.visible and popup.get_item_text(0) == "オプション", "Xの右クリック")
		if popup:
			popup.hide()
			await _settle()
		await _press(x.strip.get_child(2))
		_check(x.value == 1, "＋")
		await _press(x.bar)
		_check(x.get_line_edit().has_focus(), "整数の直接入力")
		x.get_line_edit().text = "27"
		x.get_line_edit().release_focus()
		await _settle()
		_check(x.value == 27, "整数確定")
		panel.show_layer(2)
		_check(x.value == 0, "別の段")
		panel.show_layer(1)
		_check(x.value == 27, "元の段")
		# show_layer はパネルを組み直すので、現在の分割を取得し直す。
		await _settle()
		parent = panel.get_parent()
		while parent and not parent is HSplitContainer:
			parent = parent.get_parent()
		if parent:
			parent.split_offset += int(panel.size.x) - 232
			await _settle()
		_check(panel.size.x <= 234 and panel.size.x >= 230, "狭幅 %s" % panel.size.x)
		var sound: Control = panel._fields["音量"]
		await _press(sound.strip.get_child(0))
		_check(sound._display_number() == "99.9", "狭幅で音量を下げる")
		await _press(panel._lock.get_parent().get_child(-1))
		_check(not panel.visible, "閉じる")
		board.free()
		await _lock_tooltips(extent)
	print("レイヤー設定 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


# 実機と同じ倍率の見出しで、解錠アイコンの輪郭と位置だけを比較する。
func _check_unlocked_icon(frame: Image, knob: Button) -> void:
	var ready := not knob.disabled and not knob.button_pressed and knob.size == Vector2(22, 24) \
		and root.gui_get_hovered_control() != knob and not knob.is_hovered() \
		and root.get_final_transform().get_scale().is_equal_approx(Vector2.ONE) \
		and knob.get_global_transform_with_canvas().get_scale().is_equal_approx(Vector2.ONE) \
		and frame.get_size() == Vector2i(1920, 1080)
	_check(ready, "解錠アイコンの比較条件：1倍・非ホバー")
	if not ready:
		return
	var region := Rect2i(knob.get_global_rect())
	var first := Vector2i(region.size)
	var last := Vector2i(-1, -1)
	for y in region.size.y:
		for x in region.size.x:
			var point := Vector2i(x, y)
			if frame.get_pixelv(region.position + point).r8 > 80:
				first = first.min(point)
				last = last.max(point)
	var bounds := Rect2i(first, last - first + Vector2i.ONE)
	_check(bounds == Rect2i(6, 4, 10, 13), "解錠アイコンの輪郭 %s" % [bounds])
	# 本体直前で、左脚だけが続き、右側が空くことを帯状に測る。
	var left_leg := false
	var right_leg := false
	for x in range(7, 10):
		left_leg = left_leg or frame.get_pixelv(region.position + Vector2i(x, 8)).r8 > 80
	for x in range(12, 18):
		right_leg = right_leg or frame.get_pixelv(region.position + Vector2i(x, 8)).r8 > 80
	_check(left_leg and not right_leg, "解錠アイコン：左脚は続き、右側には隙間がある")


# 実際の見出しの鍵へポインターを送り、施錠時も同じ案内を返す。
func _lock_tooltips(extent: Vector2i) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":4.0,"properties":{"text":"対象"}},
		{"id":"b","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"別の段"}}]})
	board.seek(3.0)
	var panel: Control = board._layer_panel
	panel.show_layer(1)
	var x: Control = panel._fields.X
	x.value = 27
	var row_tip: String = x.bar.get_tooltip()
	var properties: Dictionary = board.shot.tracks[0].properties.duplicate(true)
	for detached in [false, true]:
		if detached:
			board._panel_layout._detach("layer")
		await _settle()
		var lock: Button = panel._lock
		var close := lock.get_parent().get_child(-1) as Button
		var label := "%s %s" % [extent, "別窓" if detached else "統合"]
		_check(lock.is_visible_in_tree() and not lock.disabled and (lock.get_window() != root) == detached,
			"鍵の表示先 " + label)
		for locked in [false, true, false]:
			if lock.button_pressed != locked:
				await _tip_lock_input(lock, true)
			await _tip_lock_hover(lock, label)
			_check(lock.get_tooltip(lock.size * 0.5) == "レイヤーのロック", "鍵の案内 %s %s" % [label, locked])
			_check(lock.button_pressed == locked and board.shot.tracks[0].get("locked", false) == locked
				and not board.shot.tracks[1].get("locked", false), "対象の施錠状態だけを変更 " + label)
		_check(close.get_tooltip(close.size * 0.5) == "閉じる" and not row_tip.is_empty()
			and x.bar.get_tooltip() == row_tip, "閉じると数値欄の案内を維持 " + label)
		_check(x.value == 27 and panel._fields["音量"].value == 100.0 and board.time == 3.0
			and board.shot.tracks[0].properties == properties, "補正値と再生位置・作品を維持 " + label)
	board._panel_layout._integrate("layer")
	await _settle()
	board.free()
	await _settle()


func _tip_lock_input(lock: Button, click: bool) -> void:
	var win := lock.get_window()
	var point: Vector2 = lock.get_global_transform_with_canvas() * (lock.size * 0.5)
	if click:
		for down in [true, false]:
			var button := InputEventMouseButton.new()
			button.position = point
			button.global_position = point
			button.pressed = down
			button.button_index = MOUSE_BUTTON_LEFT
			win.push_input(button, true)
	else:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		win.push_input(motion, true)
	await _settle()

func _tip_lock_hover(lock: Button, label: String) -> void:
	await _tip_lock_input(lock, false)
	_check(lock.get_window().gui_get_hovered_control() == lock, "鍵のホバー対象 " + label)
