
# #859: 左の段名だけを広げ、既存の時間と帯操作を保つ。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const WaveFixture := preload("res://tests/editor_cutscene_waveform.gd")
var _board: Control
var _line: Control
var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_passed += int(ok)
	_failed += int(not ok)
	print("LABEL_WIDTH ", label, " ", ok)


func _button(at: Vector2, pressed: bool, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.double_click = double
	_line._gui_input(event)


func _move(from: Vector2, to: Vector2, held := true) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.relative = to - from
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	_line._gui_input(event)


func _separator() -> Vector2:
	return Vector2(float(_line.LABELS) - 3.0, 8.0 + float(_line._scroll_y()))


func _drag_by(pixels: float) -> void:
	var start := _separator()
	var end := start + Vector2(pixels, 0.0)
	_button(start, true)
	_move(start, end)
	_button(end, false)


func _run() -> void:
	root.size = Vector2i(1360, 850)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var title := "薄明の港を見渡す灯台守と北の海から戻る夜の漁船"
	_board.edit_shot({"duration": 20.0, "layer_order": "free", "layer_names": {"1": title}, "tracks": []})
	await process_frame
	_line = _board._timeline
	_line.fit_view()
	var source := "user://timeline-label-width-%s-%s.mp3" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(source, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_buffer(Marshalls.base64_to_raw(WaveFixture.TONE_MP3))
	file.close()
	_board._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(source)]), {"layer": 1, "at": 8.0})
	var until := Time.get_ticks_msec() + 8000
	while _board._media_import_thread != null and Time.get_ticks_msec() < until:
		await process_frame
	_check(_board.shot.tracks.size() == 1, "通常ドロップ")
	if _board.shot.tracks.size() != 1:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
		quit(1)
		return
	var before: Dictionary = _board.shot.duplicate(true)
	var time: float = _board.time
	var initial_width: float = _line.LABELS
	var footer: Control = _board.find_child("StoryTimelineScale", true, false)
	var prior_footer_outside: String = footer._get_tooltip(Vector2(122.0, 5.0))
	var prior_footer_inside: String = footer._get_tooltip(Vector2(50.0, 5.0))
	_check(initial_width == 96.0 and _line._layer_label(1) == title, "既定幅と本来の段名")
	_check(_line.get_cursor_shape(_separator()) == Control.CURSOR_HSIZE, "見出し境界に左右矢印")
	var near := _separator()
	_check(_line.get_cursor_shape(near + Vector2(-15.0, 0.0)) == Control.CURSOR_ARROW, "見出しの普通の領域は矢印")
	var early_y: float = _line.HEADER + _line.layer_slot(1) * _line.row_height + _line.BAND_TOP + _line.band_height * 0.5
	var current_audio: Dictionary = _board.shot.tracks[0]
	_check(_line.get_cursor_shape(Vector2(_line.pixel(float(current_audio.start)) + 1.0, early_y)) == Control.CURSOR_HSIZE, "帯の端の既存形")
	_check(_line.get_cursor_shape(Vector2(_line.pixel(float(current_audio.start) + 0.5), early_y)) == Control.CURSOR_MOVE, "帯の胴体の既存形")
	_check(_line.get_cursor_shape(Vector2(_line.pixel(float(current_audio.start) + 0.5), early_y + _line.row_height)) == Control.CURSOR_ARROW, "帯の外の既存形")
	_drag_by(240)
	_check(is_equal_approx(float(_line.LABELS), 336.0), "見出しのドラッグで左幅を拡張")
	_check(footer._get_tooltip(Vector2(122.0, 5.0)) == prior_footer_outside \
		and footer._get_tooltip(Vector2(50.0, 5.0)) == prior_footer_inside, "下端の倍率操作領域は固定")
	_check(_board.shot == before and _board.time == time, "幅変更だけで作品や再生位置を変更しない")
	_check(absf(float(_line.time_at(_line.pixel(8.0))) - 8.0) < 0.0001, "拡張後も時間座標を往復")
	var original_start: float = _board.shot.tracks[0].start
	var y: float = _line.HEADER + _line.layer_slot(1) * _line.row_height + _line.BAND_TOP + _line.band_height * 0.5
	var start := Vector2(_line.pixel(original_start + 0.3), y)
	var end := Vector2(_line.pixel(original_start + 0.7), y)
	_button(start, true)
	_move(start, end)
	_button(end, false)
	_check(absf(float(_board.shot.tracks[0].start) - original_start - 0.4) < 0.035, "拡張後も通常の帯移動")
	var button := _separator()
	_button(button, true, true)
	_button(button, false)
	_check(is_equal_approx(float(_line.LABELS), 96.0), "同じ見出しのダブルクリックで既定幅")
	_drag_by(2000)
	_check(float(_line.LABELS) <= 420.0 and float(_line.LABELS) > 96.0, "広げても時間軸を残す")
	_drag_by(-2000)
	_check(is_equal_approx(float(_line.LABELS), 96.0), "狭める限界")
	_board.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
	print("LABEL_WIDTH_RESULT ", _passed, "/", _passed + _failed)
	quit(int(_failed > 0))
