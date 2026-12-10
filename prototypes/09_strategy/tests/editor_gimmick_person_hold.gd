# 真上と斜めを表示した作者画面で待機と解除を作り、時刻を動かして保存する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const MAP := "res://data/strategy/north_ferry_hold/assets/ferry.json"
var save_path := "user://gimmick-person-hold-%d-%d.work.json" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	editor.split_view.set_enabled(true)
	await process_frame
	_check(editor.split_view.pane("top").is_visible_in_tree() and editor.split_view.pane("iso").is_visible_in_tree(),
		"真上と斜めを同時に開く")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	var event_index: int = tool.doc_i
	var index := Schema.TYPES.find(Schema.info("person_hold"))
	if _check(index >= 0 and tool._add_track.get_popup().get_item_text(index).contains("待機"), "追加メニューから待機を選べる"):
		await _edit(editor, tool, index, event_index)
		var capture := OS.get_environment("VAHREN_PERSON_HOLD_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "二画面の作者画面を記録")
	editor.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		_check(DirAccess.remove_absolute(save_path) == OK, "試験用の作業地図を片付ける")
	print("部隊待機の作者画面 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _edit(editor, tool, index: int, event_index: int) -> void:
	for at: float in [1.0, 2.0]:
		tool.seek(at)
		tool._add_track.get_popup().id_pressed.emit(index)
		var person := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
		var hold := tool._props.find_child("GimmickTrack_hold", true, false) as CheckBox
		if not _check(person != null and hold != null and hold.button_pressed, "人材欄と初期値オンの待機欄がある"):
			return
		person.text = "nagi"
		person.text_submitted.emit(person.text)
		if at == 2.0:
			hold.button_pressed = false
	_check(tool.tracks()[0].person == "nagi" and tool.tracks()[0].hold == true and tool.tracks()[1].hold == false,
		"同じ人材に待機と解除を指定")
	var timeline = tool._timeline
	timeline.set_display_mode("bands")
	timeline.px_per_sec = 80.0
	timeline.scroll = 0.0
	var row: int = timeline._rows().find([1, ""])
	var y: float = timeline.RULER_H + (row - timeline.scroll_row + 0.5) * timeline.ROW_H
	var start := Vector2(timeline.t_to_x(2.0), y)
	var end := Vector2(timeline.t_to_x(3.4), y)
	if not _check(row >= 0 and timeline.hit_kind(start) == "mark", "解除時刻にドラッグできる印がある"):
		return
	timeline._gui_input(_click(start, true))
	var motion := InputEventMouseMotion.new()
	motion.position = end
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)
	timeline._gui_input(_click(end, false))
	_check(is_equal_approx(tool.tracks()[1].at, 3.4) and is_equal_approx(tool.tracks()[0].at, 1.0),
		"解除の印を2.0秒から3.4秒に動かし、待機は1.0秒を保つ")
	if not _check(editor._save(save_path) and editor._read_tab(save_path, false) >= 0, "作業地図を保存して開き直す"):
		return
	tool.select_event(event_index)
	tool.select(1)
	editor.split_view.set_enabled(true)
	await process_frame
	await process_frame
	_check(editor.split_view.pane("top").is_visible_in_tree() and editor.split_view.pane("iso").is_visible_in_tree(),
		"再読した地図も真上と斜めに表示")
	var tracks: Array = tool.tracks()
	_check(tracks.size() == 2 and _matches(tracks[0], 1.0, true) and _matches(tracks[1], 3.4, false),
		"待機・解除の時刻、人材ID、チェック状態を保存から復元")
	var reopened := tool._props.find_child("GimmickTrack_hold", true, false) as CheckBox
	_check(reopened != null and not reopened.button_pressed, "再読した解除を画面で確認")
	if reopened != null:
		var ancestor := reopened.get_parent()
		while ancestor != null and not ancestor is ScrollContainer:
			ancestor = ancestor.get_parent()
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(reopened)


func _matches(track: Dictionary, at: float, hold: bool) -> bool:
	return track.type == "person_hold" and track.person == "nagi" and track.hold == hold and is_equal_approx(track.at, at)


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
