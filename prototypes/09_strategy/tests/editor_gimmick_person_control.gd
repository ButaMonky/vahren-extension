# 操作権を禁止して戻す台本を作り、二画面で作業地図を開き直す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const MAP := "res://data/strategy/north_ferry_hold/assets/ferry.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	editor._open_dict(Loader.load_json(MAP))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	var save_path := "user://person-control-%d-%d.work.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await _author(editor, tool, save_path)
	editor.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		_check(DirAccess.remove_absolute(save_path) == OK, "試験用の作業地図を片付ける")
	print("部隊の操作権の作者画面 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _author(editor, tool, save_path: String) -> void:
	var event_index: int = tool.doc_i
	var index := Schema.TYPES.find(Schema.info("person_control"))
	if not _check(index >= 0 and tool._add_track.get_popup().get_item_text(index).begins_with("部隊の操作権"),
			"台本の追加メニューに部隊の操作権がある"):
		return
	for at: float in [1.0, 2.0]:
		tool.seek(at)
		tool._add_track.get_popup().id_pressed.emit(index)
		var person := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
		var allow := tool._props.find_child("GimmickTrack_allow", true, false) as CheckBox
		if not _check(person != null and allow != null and not allow.button_pressed,
				"人材IDと、初期値が禁止の操作権を入力できる"):
			return
		person.text = "nagi"
		person.text_submitted.emit(person.text)
		if at == 2.0:
			allow.button_pressed = true
	var timeline = tool._timeline
	timeline.set_display_mode("bands")
	timeline.px_per_sec = 80.0
	timeline.scroll = 0.0
	var row: int = timeline._rows().find([1, ""])
	var y: float = timeline.RULER_H + (row - timeline.scroll_row + 0.5) * timeline.ROW_H
	var start := Vector2(timeline.t_to_x(2.0), y)
	var end := Vector2(timeline.t_to_x(4.5), y)
	if not _check(row >= 0 and timeline.hit_kind(start) == "mark", "許可する時刻の印をつかめる"):
		return
	timeline._gui_input(_click(start, true))
	var motion := InputEventMouseMotion.new()
	motion.position = end
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)
	timeline._gui_input(_click(end, false))
	_check(_expected(tool.tracks()), "操作禁止は1.0秒のまま、許可の印だけ2.0秒から4.5秒へ移す")
	if not _check(editor._save(save_path) and editor._read_tab(save_path, false) >= 0, "作業地図を保存して開き直す"):
		return
	tool.select_event(event_index)
	tool.select(1)
	editor.split_view.set_enabled(true)
	await process_frame
	await process_frame
	_check(editor.split_view.pane("top").is_visible_in_tree() and editor.split_view.pane("iso").is_visible_in_tree(),
		"開き直した地図を真上と斜めに表示")
	_check(_expected(tool.tracks()), "2つの操作権、出撃人材IDと切替時刻を読み戻す")
	var reopened := tool._props.find_child("GimmickTrack_allow", true, false) as CheckBox
	if not _check(reopened != null and reopened.button_pressed, "許可のチェックが作者画面に戻る"):
		return
	var parent := reopened.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	if parent is ScrollContainer:
		parent.ensure_control_visible(reopened)
	var capture := OS.get_environment("VAHREN_PERSON_CONTROL_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "二画面の作者画面を記録")


func _expected(tracks: Array) -> bool:
	if tracks.size() != 2:
		return false
	for i in 2:
		var track: Dictionary = tracks[i]
		if track.get("type") != "person_control" or track.get("person") != "nagi" \
				or track.get("allow") != (i == 1) or not is_equal_approx(track.get("at", -1), [1.0, 4.5][i]):
			return false
	return true


func _click(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	return event


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
