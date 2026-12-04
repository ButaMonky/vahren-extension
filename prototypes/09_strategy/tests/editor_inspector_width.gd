# 地図エディターの右の欄の幅（#509）：区切りのカーソル・ドラッグで幅を変える・覚える・ダブルクリックで戻す。
extends SceneTree

const EditorScene := preload("res://scenes/editor.tscn")
const SETTINGS := "user://editor_layout.cfg"
const Library := preload("res://scripts/library.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var had_settings := FileAccess.file_exists(SETTINGS)
	var previous := FileAccess.get_file_as_bytes(SETTINGS) if had_settings else PackedByteArray()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var ed := EditorScene.instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	var grip := ed.find_child("InspectorGrip", true, false) as Control
	var inspector := ed.find_child("Inspector", true, false) as Control
	_check(grip != null and inspector != null, "右の欄の左端に区切りがある")
	_check(grip.mouse_default_cursor_shape == Control.CURSOR_HSIZE and not grip.tooltip_text.is_empty(),
		"区切りに乗せると左右の矢印のカーソルになり、説明が出る")
	var start: float = inspector.custom_minimum_size.x
	_check(is_equal_approx(start, ed.INSPECTOR_W), "最初は今までと同じ幅")
	_press(grip, true)
	_move(grip, -120)
	_press(grip, false)
	_check(is_equal_approx(inspector.custom_minimum_size.x, start + 120), "左へドラッグすると欄が広がる")
	var stored := ConfigFile.new()
	_check(stored.load(SETTINGS) == OK and is_equal_approx(float(stored.get_value("inspector", "width", 0)), start + 120),
		"離したときの幅を覚える")
	_press(grip, true)
	_move(grip, 900)
	_press(grip, false)
	_check(is_equal_approx(inspector.custom_minimum_size.x, ed.INSPECTOR_MIN_W), "狭すぎる幅にはならない")
	var again := EditorScene.instantiate()
	ed.queue_free()
	await process_frame
	root.add_child(again)
	for i in 3:
		await process_frame
	var reopened := again.find_child("Inspector", true, false) as Control
	_check(is_equal_approx(reopened.custom_minimum_size.x, again.INSPECTOR_MIN_W), "開き直しても前の幅になる")
	var grip2 := again.find_child("InspectorGrip", true, false) as Control
	var double := InputEventMouseButton.new()
	double.button_index = MOUSE_BUTTON_LEFT
	double.pressed = true
	double.double_click = true
	grip2.gui_input.emit(double)
	_press(grip2, false)
	_check(is_equal_approx(reopened.custom_minimum_size.x, again.INSPECTOR_W), "ダブルクリックで元の幅に戻す")
	var scroll := reopened.get_child(0) as ScrollContainer
	_check(scroll != null and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"欄の中身は横に流さず、幅に合わせる")
	again.set_mode("assets")
	for i in 3:
		await process_frame
	var note := again.find_child("AssetLibraryNote", true, false) as Label
	_check(note != null and note.text.contains("…/")
		and note.tooltip_text == ProjectSettings.globalize_path(Library.root_dir()),
		"素材ライブラリの場所は末尾だけ見せ、全体はツールチップ")
	if DisplayServer.get_name() != "headless":
		await _author_actions(again, reopened)
	again.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	if had_settings:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
	print("右の欄の幅　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 画面に見える区切り・コピー・開閉を、マウスの位置から操作する。
func _author_actions(ed, inspector: Control) -> void:
	var clipboard := DisplayServer.clipboard_get()
	for window_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = window_size
		ed.set_mode("assets")
		await _settle()
		var handle := ed.find_child("InspectorGrip", true, false) as Control
		var initial := inspector.size.x
		var start := handle.get_global_rect().get_center()
		var destination := start + Vector2(-80, 0)
		_motion(start, Vector2.ZERO)
		await process_frame
		_check(root.gui_get_hovered_control() == handle, "%s 素材の境目にマウスが届く" % str(window_size))
		_pointer(start, true)
		_motion(destination, destination - start, MOUSE_BUTTON_MASK_LEFT)
		await _settle()
		_pointer(destination, false)
		await _settle()
		_check(inspector.size.x >= initial + 78, "%s 実際のドラッグで右欄が広がる" % str(window_size))
		var saved := ConfigFile.new()
		_check(saved.load(SETTINGS) == OK
			and is_equal_approx(float(saved.get_value("inspector", "width", 0)), inspector.size.x),
			"%s 実際に広がった幅を、離した時に覚える" % str(window_size))
		start = handle.get_global_rect().get_center()
		_motion(start, Vector2.ZERO)
		_pointer(start, true, true)
		_pointer(start, false)
		await _settle()
		_check(is_equal_approx(inspector.size.x, ed.INSPECTOR_W), "%s ダブルクリックで戻る" % str(window_size))
		var copy_button := ed.find_child("CopyAssetLibraryPath", true, false) as Button
		if copy_button != null:
			var color := copy_button.get_global_rect()
			_motion(color.get_center(), Vector2.ZERO)
			_pointer(color.get_center(), true)
			_pointer(color.get_center(), false)
			await _settle()
		_check(copy_button != null and DisplayServer.clipboard_get() == ProjectSettings.globalize_path(Library.root_dir()),
			"%s 素材の場所をその場でコピーできる" % str(window_size))
		var collapse := ed.find_child("AssetToolsToggle", true, false) as Button
		var strip: Control = ed._tool_strip.get_parent()
		if collapse != null:
			_pointer(collapse.get_global_rect().get_center(), true)
			_pointer(collapse.get_global_rect().get_center(), false)
			await _settle()
		_check(collapse != null and collapse.is_visible_in_tree() and not strip.is_visible_in_tree(),
			"%s 素材の道具を畳んでも開くボタンが残る" % str(window_size))
		if collapse != null:
			_pointer(collapse.get_global_rect().get_center(), true)
			_pointer(collapse.get_global_rect().get_center(), false)
			await _settle()
		_check(strip.is_visible_in_tree(), "%s 畳んだ道具を戻せる" % str(window_size))
		await _material_numbers(ed, inspector, window_size)
		ed.set_inspector_width(ed.INSPECTOR_W, false)
		ed.set_mode("height")
		ed._height_ui.panels.set_state("right", "normal", false)
		await _settle()
		var work_grip: Control = ed._height_ui.panels._grips.right
		_check(work_grip.is_visible_in_tree() and not handle.is_visible_in_tree(), "高さの右欄には区切りが一つ")
		var edge := work_grip.get_global_rect().get_center()
		_motion(edge, Vector2.ZERO)
		_pointer(edge, true)
		_motion(edge + Vector2(-50, 0), Vector2(-50, 0), MOUSE_BUTTON_MASK_LEFT)
		await _settle()
		_pointer(edge + Vector2(-50, 0), false)
		await _settle()
		_check(is_equal_approx(inspector.size.x, ed.INSPECTOR_W + 50), "高さの境目もマウスで幅を変えられる")
		ed._height_ui.panels.set_state("right", "hidden", false)
		await _settle()
		_check(not work_grip.is_visible_in_tree() and not handle.is_visible_in_tree(), "高さの右欄を隠すと幅の区切りも消える")
		ed.set_mode("assets")
		await _settle()
		_check(is_equal_approx(inspector.size.x, ed.INSPECTOR_W + 50), "素材に戻っても右欄の幅を引き継ぐ")
		ed.set_inspector_width(ed.INSPECTOR_W, false)
	DisplayServer.clipboard_set(clipboard)


# 素材を選んだときの入力欄は横に競合せず、最小幅でも右端に収まる。
func _material_numbers(ed, inspector: Control, window_size: Vector2i) -> void:
	var shelf = ed.tools[ed.tool_i]
	var records: Dictionary = shelf._lib().objects
	for id: String in records:
		if not records[id].has("block") and records[id].has("foot"):
			shelf.selected = id
			break
	ed._select_tool(ed.tool_i)
	ed.set_inspector_width(ed.INSPECTOR_MIN_W, false)
	await _settle()
	var controls: Array[Control] = []
	for key: String in ["AssetShelfCreateWorld", "AssetShelfFootX", "AssetShelfFootY",
			"AssetShelfOccupiedWidth", "AssetShelfOccupiedDepth"]:
		var node := ed.find_child(key, true, false) as Control
		if node != null and node.is_visible_in_tree():
			controls.append(node)
	var within := controls.size() == 5
	var right := inspector.get_global_rect().end.x
	for node: Control in controls:
		within = within and node.get_global_rect().end.x <= right + 0.5
	_check(within, "%s 最小幅でも作るボタンと4つの数値欄の右端が切れない" % str(window_size))
	if within:
		_check(controls[1].global_position.y < controls[2].global_position.y
			and controls[3].global_position.y < controls[4].global_position.y,
			"%s 足元と占めるマスをそれぞれ一行ずつ読める" % str(window_size))
		var capture := OS.get_environment("VAHREN_INSPECTOR_SHOT")
		if not capture.is_empty() and window_size.x == 1366:
			var scroll := ed._options.get_parent() as ScrollContainer
			scroll.ensure_control_visible(controls[4])
			await _settle()
			_check(root.get_texture().get_image().save_png(capture) == OK, "1366×768の画面を記録する")


func _settle() -> void:
	for i in 3:
		await process_frame


# 表示された窓のポインター位置をGodotの入力配信に渡す。
func _motion(pos: Vector2, delta: Vector2, mask := 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.relative = delta
	motion.button_mask = mask
	root.push_input(motion, true)


func _pointer(pos: Vector2, down: bool, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.double_click = double
	root.push_input(event, true)


func _press(grip: Control, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	grip.gui_input.emit(event)


func _move(grip: Control, dx: float) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(dx, 0)
	grip.gui_input.emit(event)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
