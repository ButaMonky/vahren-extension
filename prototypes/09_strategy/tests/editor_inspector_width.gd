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
	again.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	if had_settings:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
	print("右の欄の幅　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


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
