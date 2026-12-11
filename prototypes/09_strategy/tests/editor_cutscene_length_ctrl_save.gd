# 演出の長さを入力中（Enter前）にCtrl+Sを押しても、表示中の数値が保存される（#1271）。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://length-save-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var target := ProjectSettings.globalize_path(folder.path_join("scenario.json"))
	var editor := Editor.new()
	editor.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	editor._save(target)
	editor._open_events()
	var events = editor.get_child(editor.get_child_count() - 1)
	events.add_event()
	events.add_node("shot")
	var shot_index: int = events._event().nodes.size() - 1
	for i in events._event().nodes.size():
		if events._event().nodes[i].kind == "shot":
			shot_index = i
	events.select_node(shot_index)
	await process_frame
	var length := _spin(events._shot._fields, "演出の長さ")
	_check(length != null and is_equal_approx(length.value, 4.0), "演出の長さの欄が4秒で出る")
	# 1) 有効な数値を入力中のまま Ctrl+S
	length.get_line_edit().grab_focus()
	length.get_line_edit().text = "6"
	_ctrl_s(editor)
	await process_frame
	_check(is_equal_approx(_saved_duration(target), 6.0), "入力中の6が保存される")
	_check(is_equal_approx(length.value, 6.0) and not editor._dirty, "欄の値と保存済み表示が一致する")
	# 2) 不正な文字は勝手に確定しない
	length.get_line_edit().grab_focus()
	length.get_line_edit().text = "あ"
	_ctrl_s(editor)
	await process_frame
	_check(is_equal_approx(_saved_duration(target), 6.0) and is_equal_approx(length.value, 6.0), "不正な入力は値を変えない")
	# 3) 帯の終端より短くしようとしても既存の制限が働く
	events._shot.add_track("background")
	var track: Dictionary = events._shot.shot.tracks.back()
	track.end = 5.0
	events._shot._rebuild()
	await process_frame
	length = _spin(events._shot._fields, "演出の長さ")
	length.get_line_edit().grab_focus()
	length.get_line_edit().text = "1"
	_ctrl_s(editor)
	await process_frame
	_check(_saved_duration(target) >= 5.0, "帯を切る長さには保存時もならない")
	editor.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("演出の長さとCtrl+S　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _ctrl_s(editor: Node) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_S
	key.ctrl_pressed = true
	key.pressed = true
	editor._shortcut_input(key)


func _saved_duration(path: String) -> float:
	for event: Dictionary in Data.load_json(path).get("events", []):
		if event.get("name", "") != "新しいイベント":
			continue
		for node: Dictionary in event.nodes:
			if node.kind == "shot":
				return float(node.shot.duration)
	return -1.0


func _spin(panel: Container, label: String) -> SpinBox:
	var nodes := panel.get_children()
	for i in range(nodes.size() - 1):
		if nodes[i] is Label and nodes[i].text == label and nodes[i + 1] is SpinBox:
			return nodes[i + 1]
		# 時間の欄は秒とフレームを横に並べた行に入っている。先頭が秒の欄。
		if nodes[i] is Label and nodes[i].text == label and nodes[i + 1] is HBoxContainer \
				and nodes[i + 1].get_child_count() > 0 and nodes[i + 1].get_child(0) is SpinBox:
			return nodes[i + 1].get_child(0)
	return null


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
