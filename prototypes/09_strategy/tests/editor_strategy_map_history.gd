# 地図の一筆と接続の履歴を、戦略地図の画面で操作して確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	await process_frame
	var undo := editor.find_child("StrategyMapUndo", true, false) as Button
	var redo := editor.find_child("StrategyMapRedo", true, false) as Button
	if not _check(undo != null and redo != null, "戦略地図に元に戻すとやり直すがある"):
		await _finish(editor)
		return
	var canvas = editor.map_canvas
	var original_count: int = editor.doc.data.bases.size()
	var first: String = editor.doc.data.bases[0].id
	var added_at := Vector2(725.0, 510.0)
	editor.set_action("add")
	_click(canvas, canvas.map_to_local(added_at))
	var added: String = editor.selected
	_check(editor.doc.data.bases.size() == original_count + 1 and not undo.disabled, "拠点を足すと履歴ができる")
	editor.set_action("select")
	var start: Vector2 = _position(editor, added)
	var moved := start + Vector2(38.0, 28.0)
	_mouse(canvas, canvas.map_to_local(start), true)
	for factor in [0.25, 0.75, 1.0]:
		var motion := InputEventMouseMotion.new()
		motion.position = canvas.map_to_local(start.lerp(moved, factor))
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		canvas._gui_input(motion)
	_mouse(canvas, canvas.map_to_local(moved), false)
	_check(_position(editor, added).is_equal_approx(moved), "拠点を何コマか動かして離す")
	_key(canvas, KEY_Z)
	_check(_position(editor, added).is_equal_approx(start), "Ctrl+Zを一度押すとドラッグ前に戻る")
	_key(canvas, KEY_Y)
	_check(_position(editor, added).is_equal_approx(moved), "Ctrl+Yで同じ終点へ進む")

	editor.set_action("road")
	editor.map_pressed(added, moved)
	editor.map_pressed(first, _position(editor, first))
	editor.set_action("select")
	editor.map_pressed("", Vector2.ZERO)
	editor.set_action("retreat")
	editor.map_pressed(added, moved)
	editor.map_pressed(first, _position(editor, first))
	var roads: Array = editor.doc.data.roads.duplicate(true)
	var retreats: Array = editor.doc.data.retreat_routes.duplicate(true)
	_check([added, first] in roads and [added, first] in retreats, "道と退却路を追加できる")
	undo.pressed.emit()
	_check(editor.doc.data.get("retreat_routes", []).size() + 1 == retreats.size()
		and editor.doc.data.roads == roads, "退却路だけ先に取り消す")
	undo.pressed.emit()
	_check(editor.doc.data.roads.size() + 1 == roads.size(), "道の取り消しが独立する")
	redo.pressed.emit()
	redo.pressed.emit()
	_check(editor.doc.data.roads == roads and editor.doc.data.retreat_routes == retreats, "接続を順序と向きまで復元する")
	editor.set_action("select")
	editor.map_pressed(added, moved)
	for button: Button in editor.find_children("*", "Button", true, false):
		if button.text == "この拠点を削除…":
			button.pressed.emit()
			break
	for child: Node in editor.get_children():
		if child is ConfirmationDialog:
			child.confirmed.emit()
			break
	await process_frame
	_check(editor.doc.get_base(added).is_empty() and [added, first] not in editor.doc.data.roads,
		"一つの編集で拠点と接続を削除する")
	undo.pressed.emit()
	_check(editor.selected == added and _position(editor, added).is_equal_approx(moved)
		and editor.doc.data.roads == roads and editor.doc.data.retreat_routes == retreats, "削除を戻すと拠点と全接続が戻る")

	var name_field: LineEdit = editor._inspector.find_children("*", "LineEdit", true, false)[0]
	name_field.grab_focus()
	name_field.edit()
	name_field.caret_column = name_field.text.length()
	var previous_text := name_field.text
	var type_key := InputEventKey.new()
	type_key.keycode = KEY_X
	type_key.unicode = "x".unicode_at(0)
	type_key.pressed = true
	root.push_input(type_key)
	await process_frame
	var entered := name_field.text == previous_text + "x"
	var text_undo := InputEventKey.new()
	text_undo.keycode = KEY_Z
	text_undo.ctrl_pressed = true
	text_undo.pressed = true
	root.push_input(text_undo)
	await process_frame
	_check(entered and name_field.text == previous_text and editor.doc.data.retreat_routes == retreats,
		"文字入力中のCtrl+Zを地図の履歴が奪わない")

	var path := "user://strategy-map-history-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	_check(not editor._dirty, "保存後は未保存表示が消える")
	redo.pressed.emit()
	_check(editor._dirty, "保存後にやり直すと変更になる")
	undo.pressed.emit()
	_check(not editor._dirty and editor.doc.data.roads == roads, "保存した位置まで戻ると保存済みに戻る")

	editor.set_action("add")
	editor.map_pressed("", Vector2(680, 570))
	var used: String = editor.selected
	editor.doc.get_base(used).name = "見張り場"
	var person: Dictionary = editor.doc.data.persons[0]
	var home: String = person.base
	person.base = used
	editor.mark_dirty()
	undo.pressed.emit()
	_check(not editor.doc.get_base(used).is_empty() and person.base == used and redo.disabled,
		"あとで人材が使う拠点を取り消しで消さない")
	person.base = home
	undo.pressed.emit()
	_check(editor.doc.get_base(used).is_empty() and editor._dirty, "地図だけを戻しても別の未保存編集を保つ")
	redo.pressed.emit()
	_check(editor.doc.get_base(used).name == "見張り場", "やり直しで拠点の改名も保持する")
	editor._load(path)
	_check(editor._path == path and undo.disabled and redo.disabled
		and editor.doc.data.roads == roads and editor.doc.data.retreat_routes == retreats,
		"再読込で保存した接続を保ち、前の履歴を持ち込まない")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var capture := OS.get_environment("VAHREN_STRATEGY_MAP_HISTORY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		editor.set_action("retreat")
		editor.map_pressed(added, _position(editor, added))
		editor.map_pressed(first, _position(editor, first))
		undo.pressed.emit()
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "履歴の操作画面を記録する")
	await _finish(editor)


func _position(editor: Control, id: String) -> Vector2:
	var base: Dictionary = editor.doc.get_base(id)
	return Vector2(base.get("x", 0), base.get("y", 0))


func _click(canvas: Control, point: Vector2) -> void:
	_mouse(canvas, point, true)
	_mouse(canvas, point, false)


func _mouse(canvas: Control, point: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = point
	click.pressed = down
	canvas._gui_input(click)


func _key(canvas: Control, key: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = key
	press.ctrl_pressed = true
	press.pressed = true
	canvas._gui_input(press)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + label)
	return ok


func _finish(editor: Control) -> void:
	editor.queue_free()
	await process_frame
	print("戦略地図の履歴　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
