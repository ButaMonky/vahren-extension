extends SceneTree

const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := MapEditor.new()
	map.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(map)
	await process_frame
	map._open_events()
	var editor: Control = map.get_child(map.get_child_count() - 1)
	var timeline = editor._shot._timeline
	await process_frame
	_scrub(timeline, 0.45, 1.6)
	var one: float = editor._shot._canvas._pose.portraits[0].pose.x
	_scrub(timeline, 1.6, 0.45)
	var two: float = editor._shot._canvas._pose.portraits[0].pose.x
	_check(two < one and absf(editor._shot.time - 0.45) < 0.002, "dragging backwards updates the visible pose immediately")
	editor._shot.select_track(1)
	editor._shot.seek(0.8)
	var added := false
	for control in editor._shot._fields.get_children():
		if control is Button and control.text == "再生位置にキーを足す":
			control.pressed.emit()
			added = true
			break
	var keys: Array = editor._shot.shot.tracks[1].keys.x
	_check(added and keys.size() == 3 and is_equal_approx(keys[1][0], 0.8), "choose a channel and place an independent key")
	var graph := false
	for control in editor._shot._fields.get_children():
		if control.has_method("set_segment"):
			control.changed.emit("curve", [0.2, 0.1, 0.7, 0.9])
			graph = true
			break
	_check(graph and keys[1][2] == "curve" and keys[1][3].size() == 4, "reuse the Bezier editor for the selected segment")
	editor._shot.seek(0.9)
	editor._shot._toggle()
	await process_frame
	var audio: AudioStreamPlayer = editor._shot._canvas._playing.get("rain")
	_check(audio != null and audio.stream != null and audio.playing, "preview starts the imported sound at the current time")
	editor._shot.pause()
	_check(editor._shot._canvas._playing.is_empty(), "pause stops active preview audio")
	editor.add_event()
	_check(editor.scenario.events.size() == 2 and editor.scenario.events[0].start == "opening",
		"multiple independent events in a scenario")
	editor.add_node("battle")
	_check(editor._node().kind == "battle" and editor._node().base == "workshop_west",
		"can add and configure a battle scene")
	var file := "user://event-workshop-%d.json" % Time.get_ticks_usec()
	var saved: bool = map.doc.save(file) == OK
	var read := MapEditor.Document.new()
	_check(saved and read.open(file) == OK and read.data.events == editor.scenario.events,
		"edited graph, independent key, and Bezier controls reopen")
	DirAccess.remove_absolute(file)
	map.free()
	await process_frame
	print("戦略イベント編集　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _scrub(timeline: Control, before: float, after: float) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = Vector2(timeline.pixel(before), 12)
	mouse.pressed = true
	timeline._gui_input(mouse)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(timeline.pixel(after), 12)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)
	mouse.position = motion.position
	mouse.pressed = false
	timeline._gui_input(mouse)


func _check(ok: bool, failure: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + failure)
