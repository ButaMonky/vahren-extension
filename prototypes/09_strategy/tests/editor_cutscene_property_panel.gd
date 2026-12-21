# 複数の値の欄と再生位置・キーの履歴を、立ち絵を動かして確かめる。
extends "res://tests/editor_cutscene_object_guide.gd"

const KEY_TIME := 2.0
const SHOWN := ["x", "y", "scale", "rotation", "opacity"]


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-property-panel-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var actor := _portrait(folder, FRONT, Color.CORAL, Vector2(880, 730))
	actor.end = 3.5
	actor.properties.rotation = 15.0
	actor.properties.opacity = 0.75
	actor.keys = {"x": [[0.0, 810.0, "linear"], [KEY_TIME, 850.0, "out"], [3.0, 930.0, "linear"]]}
	_shot = {"duration": 4.0, "tracks": [actor]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(PLAYHEAD)
	await process_frame
	await RenderingServer.frame_post_draw

	var rows := _work.find_child("StoryPropertyRows", true, false) as Control
	if not _check(rows != null and rows.is_visible_in_tree() and SHOWN.all(func(prop: String) -> bool:
		var field := _field(prop)
		return field != null and field.is_visible_in_tree() and rows.is_ancestor_of(field)),
		"横・縦・拡大・回転・透明度を一度に表示する"):
		await _finish()
		return
	_check(is_equal_approx(_number_at("x"), _position(FRONT).x)
		and is_equal_approx(_number_at("opacity"), 25.0), "再生位置の横位置と透明度の値を表示する")
	_check(_state("x").contains("キーあり") and _state("y") == "今の時刻にキーを足す",
		"キーがある項目と基本の値だけの項目を見分けられる")
	_work.seek(KEY_TIME)
	_check(_state("x").contains("この時刻にキー") and is_equal_approx(_number_at("x"), 850.0),
		"再生位置を移すと既存キーの印と値が追従する")
	_check((_work.find_child("StoryPropertyLabel_x", true, false) as Button).text == "X"
		and (_work.find_child("StoryPropertyLabel_y", true, false) as Button).text == "Y"
		and _work.find_children("*", "Label", true, false).all(func(node: Label) -> bool: return node.text != "基本の値"),
		"座標はX・Yで示し、基本の値という表示を出さない")
	var capture := OS.get_environment("VAHREN_PROPERTY_PANEL_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	_work.seek(PLAYHEAD)
	_check(_state("x").contains("キーあり"), "キーの間へ戻すと現在時刻の印は外れる")

	_edit_base_values()
	await _drag_slider()
	_outside_band()
	_row_key_and_details()
	_edit_animated_values()
	_edit_in_preview()
	await _check_property_detail_sync()
	_check_caption_speed()
	await _wheel_during_drag()
	await _finish()


func _check_property_detail_sync() -> void:
	_work.seek(0.0)
	_press("StoryPropertyKey_x")
	_work.seek(PLAYHEAD)
	_field("x").set("value", 854.0)
	await process_frame
	var controls: Array[Node] = _work._fields.get_children()
	var key_field: SpinBox
	for i in range(controls.size() - 1):
		if controls[i] is Label and controls[i].text == "キーの値":
			key_field = controls[i + 1] as SpinBox
			break
	if _check(key_field != null and is_equal_approx(key_field.value, 854.0),
			"自動キーを足したら、詳しい欄も再生位置のキーを示す"):
		key_field.value = 857.0
		_check(is_equal_approx(float(_key_at("x", PLAYHEAD)[1]), 857.0)
			and is_equal_approx(float(_key_at("x", 0.0)[1]), 810.0),
			"詳しい欄で直しても古い時刻のキーを変えない")


func _check_caption_speed() -> void:
	var caption := {"id":"caption", "kind": "text", "start":0.0, "end":4.0,
		"properties":{"text":"文字送り", "reveal_speed":8.0},
		"keys":{"reveal_speed":[[0.0, 8.0, "step"], [2.0, 15.0, "step"]]}}
	_shot.tracks.append(caption)
	_work.select_track(1)
	_work.seek(1.0)
	_field("reveal_speed").set("value", 11.0)
	var keys: Array = caption.keys.reveal_speed
	_check(keys.size() == 3 and keys[1] == [1.0, 11.0, "step"],
		"文字送りの自動キーは保存できる段階補間になる")


func _edit_base_values() -> void:
	var changes := _history()
	_field("y").set("value", 692.0)
	# 拡大率の欄は AviUtl2 と同じ %（保存は倍）。
	_field("scale").set("value", 350.0)
	var actor: Dictionary = _shot.tracks[0]
	_check(is_equal_approx(float(actor.properties.y), 692.0)
		and is_equal_approx(float(actor.properties.scale), 3.5)
		and not actor.keys.has("y") and not actor.keys.has("scale"),
		"異なる二行を編集するとそれぞれの基本の値が変わり、キーは増えない")
	_check(_history() == changes + 2, "二つの値の変更を一操作ずつ記録する")
	var slider := _field("y") as SpinBox
	var menu := slider.get_line_edit().get_menu()
	menu.id_pressed.emit(1625)
	_check(menu.get_item_index(1625) >= 0 and is_equal_approx(float(actor.properties.y), 730.0 - 72.0 * 3.0 * 0.5)
		and is_equal_approx(float(actor.properties.scale), 3.5), "数値の初期化はその行だけを戻す")


func _drag_slider() -> void:
	var slider := _field("y")
	var bar: Control = slider.get("bar")
	var start := bar.get_global_rect().position + Vector2(bar.size.x * 0.20, bar.size.y * 0.5)
	var before := _shot.duplicate(true)
	var count := _history()
	_mouse(start, true, false, false, false)
	var finish := start
	for fraction in [0.12, 0.24, 0.36]:
		finish = start + Vector2(bar.size.x * fraction, 0)
		var motion := InputEventMouseMotion.new()
		motion.position = finish
		motion.global_position = finish
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
	_mouse(finish, false, false, false, false)
	await process_frame
	_check(_shot != before and _history() == count + 1 and _work.undo_edit() and _shot == before,
		"一回のドラッグで何回か値が変わってもUndo一回で戻る")


# 左ボタン保持中にホイールで加えた量は、横に動かしていない次の入力で失わない。
func _wheel_during_drag() -> void:
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		await _check_drag_wheel("x", button, false)
		await _check_drag_wheel("x", button, true)
		await _check_drag_wheel("opacity", button, false)


func _check_drag_wheel(prop: String, button: MouseButton, fine: bool) -> void:
	var up := button == MOUSE_BUTTON_WHEEL_UP
	# 透明度は2%から下限へ、または98%から上限へ、端を十分に越えてドラッグする。
	_shot = {"duration": 4.0, "tracks": [{"id": "wheel", "kind": "text", "start": 0.0, "end": 4.0,
		"properties": {"text": "設定", "x": 960.0, "y": 540.0, "opacity": 0.98 if up else 0.02}}]}
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(PLAYHEAD)
	await process_frame
	await process_frame
	var before := _shot.duplicate(true)
	var bar: Control = _field(prop).get("bar")
	var start := bar.global_position + Vector2(30, 10)
	var dx := 4 if prop == "x" else (-20 if up else 20)
	var point := start + Vector2(dx, 0)
	_mouse(start, true, false, false, false)
	_slider_motion(point)
	var dragged := _number_at(prop)
	var amount := 0.01 if fine else 1.0
	var expected := dragged + (amount if up else -amount)
	var label := "%s Ctrl%s＋ホイール%s" % [prop, "＋Shift" if fine else "", "上" if up else "下"]
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.position = point
		wheel.global_position = point
		wheel.button_index = button
		wheel.button_mask = MOUSE_BUTTON_MASK_LEFT
		wheel.ctrl_pressed = true
		wheel.shift_pressed = fine
		wheel.pressed = down
		root.push_input(wheel, true)
	var reached := dragged > 960.0 if prop == "x" else dragged == (0.0 if up else 100.0)
	_check(reached and absf(_number_at(prop) - expected) < 0.00001, label + "で調整")
	_slider_motion(point + Vector2.DOWN)
	_check(absf(_number_at(prop) - expected) < 0.00001, label + "の後、縦1pxだけなら値を保つ")
	_mouse(point + Vector2.DOWN, false, false, false, false)
	await process_frame
	var edited := _shot.duplicate(true)
	var stored := expected if prop == "x" else 1.0 - expected / 100.0
	_check(absf(edited.tracks[0].properties[prop] - stored) < 0.00001
		and _field(prop)._display_number() == "%.2f" % expected, label + "で確定した値と表示")
	_check(_history() == 1 and _work.undo_edit() and _shot == before, label + "を含むドラッグを一度で戻す")
	_check(_work.redo_edit() and _shot == edited, label + "をまとめてやり直す")


# 数値欄の横移動と縦移動を同じ押下中に送る。
func _slider_motion(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)


func _outside_band() -> void:
	_work.seek(3.75)
	var count := _history()
	var before := _shot.duplicate(true)
	var key := _work.find_child("StoryPropertyKey_x", true, false) as Button
	_check(key.disabled and not bool(_field("x").get("editable")), "帯の外ではキー追加とキー値の編集を無効にする")
	key.pressed.emit()
	_check(_shot == before and _history() == count, "帯の外からキー操作を受けても端にキーを書かない")
	_work.seek(PLAYHEAD)


func _row_key_and_details() -> void:
	if not _press("StoryPropertyLabel_x"):
		_check(false, "横位置の行から詳しいキーの編集を開ける")
		return
	var old_add := _work.find_child("StoryAddChannelKey", true, false) as Button
	_check(_work.channel == "x" and old_add != null and old_add.is_visible_in_tree(), "横位置の詳しいキーの編集を開ける")
	var before := _shot.duplicate(true)
	var changes := _history()
	if not _check(_press("StoryPropertyKey_rotation"), "回転の行に専用のキーボタンがある"):
		return
	var actor: Dictionary = _shot.tracks[0]
	var rotation: Array = _key_at("rotation", PLAYHEAD)
	_check(not rotation.is_empty() and is_equal_approx(float(rotation[1]), 15.0)
		and actor.keys.x == before.tracks[0].keys.x and _state("rotation").contains("この時刻にキー"),
		"横位置の詳細を開いていても、回転の行は回転のキーだけを足す")
	_check(_press("StoryPropertyKey_rotation") and _shot.tracks[0].keys.rotation.size() == 1
		and _history() == changes + 1, "既にある時刻の◆をもう一度押してもキーと履歴は増えない")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before, "行から追加したキーは一度で取り消せる")

	_press("StoryPropertyLabel_x")
	_work.seek(1.5)
	changes = _history()
	_check(_press("StoryAddChannelKey") and not _key_at("x", 1.5).is_empty()
		and _history() == changes + 1 and _work.undo_edit() and _shot == before,
		"詳しい設定にある従来のキーボタンでも追加できる")
	_work.seek(PLAYHEAD)


func _edit_animated_values() -> void:
	_work.seek(KEY_TIME)
	var before := _shot.duplicate(true)
	var changes := _history()
	_field("x").set("value", 875.0)
	var current: Array = _shot.tracks[0].keys.x
	var original: Array = before.tracks[0].keys.x
	_check(current.size() == original.size() and current[0] == original[0] and current[2] == original[2]
		and current[1][0] == original[1][0] and current[1][2] == original[1][2]
		and is_equal_approx(float(current[1][1]), 875.0) and _shot.duration == before.duration,
		"キーの値を直しても、時刻・緩急・隣のキー・演出の長さを保つ")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before, "キーの値の変更を一度で戻せる")

	_work.seek(PLAYHEAD)
	changes = _history()
	_field("x").set("value", 862.0)
	var key := _key_at("x", PLAYHEAD)
	_check(not key.is_empty() and is_equal_approx(float(key[1]), 862.0)
		and is_equal_approx(float(_shot.tracks[0].properties.x), float(before.tracks[0].properties.x)),
		"自動キーが有効ならキーの間の入力で現在時刻に足し、元の基本の値は保つ")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before,
		"数値から追加したキーも一度で取り消せる")


func _edit_in_preview() -> void:
	_work.seek(PLAYHEAD)
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	if not _check(_guide != null and _guide.visible and not _item(FRONT).is_empty(),
		"設定欄を出したまま下見から操作できる"):
		return
	var before := _shot.duplicate(true)
	var changes := _history()
	var original := _number_at("x")
	var from := _center(_item(FRONT))
	_move_drag(from, from + _delta(Vector2(73, 0)))
	var key := _key_at("x", PLAYHEAD)
	_check(not key.is_empty() and absf(float(key[1]) - original - 73.0) < 2.0
		and absf(_number_at("x") - float(key[1])) < 0.02 and _state("x").contains("この時刻にキー"),
		"下見のドラッグで追加されたキーと値が設定欄にもすぐ出る")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before
		and absf(_number_at("x") - original) < 0.02 and _state("x").contains("キーあり"),
		"ドラッグ一回の取り消しで作品・設定欄・キーの印がそろって戻る")


func _field(prop: String) -> Control:
	return _work.find_child("StoryPropertyValue_" + prop, true, false) as Control


func _number_at(prop: String) -> float:
	var field := _field(prop)
	return float(field.get("value")) if field != null else NAN


func _state(prop: String) -> String:
	var button := _work.find_child("StoryPropertyKey_" + prop, true, false) as Button
	return button.tooltip_text if button != null else ""


func _key_at(prop: String, at: float) -> Array:
	for key: Array in _shot.tracks[0].keys.get(prop, []):
		if is_equal_approx(float(key[0]), at):
			return key
	return []


func _press(id: String) -> bool:
	var button := _work.find_child(id, true, false) as BaseButton
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _finish() -> void:
	_work.queue_free()
	await process_frame
	print("演出の全項目の設定欄：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
