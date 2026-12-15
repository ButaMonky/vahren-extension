# 帯のマウス操作で、配置・キー・履歴・再生位置の対応を確認する。
extends SceneTree

const CutEditor := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var passed := 0
var failed := 0
var graphical := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)
	return ok


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var work := CutEditor.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var track := {"id":"first", "kind": "text", "title":"港の灯", "start":1.0, "end":4.0,
		# テキストの文はキーを打てない（TEXT_NO_KEY）ので、帯と一緒に運ぶキーは不透明度で確かめる。
		"keys":{"opacity":[[0.8, 0.0], [1.2, 1.0]]}}
	var shot := {"duration":9.0, "tracks":[track,
		{"id":"second", "kind": "text", "title":"港の灯", "start":2.0, "end":6.0},
		{"id":"vista", "kind":"background", "title":"水門の夕暮れ", "start":0.0, "end":9.0,
			"source":"res://assets/illustrations/river_gate_twilight.png"}],
		"markers":[{"id":"light", "name":"灯す", "time":2.0}]}
	work.edit_shot(shot)
	await process_frame
	await process_frame
	var line: Control = work.get("_timeline")
	var first := CutEditor.KeyTools.track_index(work.shot, "first")
	var row := float(line.HEADER + (first + 0.5) * line.ROW)
	var center := Vector2(line.pixel(2.5), row)
	var edge := Vector2(line.pixel(4.0), row)
	_check(line._get_cursor_shape(center) == Control.CURSOR_MOVE, "帯の中は移動カーソル")
	_check(line._get_cursor_shape(edge) == Control.CURSOR_HSIZE, "帯の右端は左右カーソル")
	_check(line._get_cursor_shape(Vector2(line.pixel(2.0), 34.0)) == Control.CURSOR_HSIZE,
		"目印は左右カーソル")
	_check(not line._get_tooltip(edge).is_empty(), "端から伸ばせる説明が出る")
	var split := work.find_child("StoryTimelineSplit", true, false) as VSplitContainer
	_check(split != null and split.get_drag_area_controls()[0].mouse_default_cursor_shape == Control.CURSOR_VSIZE,
		"下見とタイムラインを上下カーソルの境目で調整できる")
	_drag(line, center, Vector2(line.pixel(3.5), row))
	var changed: Dictionary = work.shot.tracks[first]
	_check(is_equal_approx(float(changed.start), 2.0) and is_equal_approx(float(changed.end), 5.0)
		and is_equal_approx(Cuts.key_origin(changed) + float(changed.keys.opacity[0][0]), 2.8),
		"帯とキーを1秒移動する")
	_check(int(work.get_edit_history().position) == 1 and work.undo_edit(), "ドラッグは一度で取り消せる")
	_check(is_equal_approx(float(work.shot.tracks[first].start), 1.0) and work.redo_edit(),
		"元の開始時刻に戻り、やり直せる")
	# 端のShiftドラッグは長さを保つ。本体のShiftドラッグだけ目盛りに吸着する。
	edge.x = line.pixel(5.0)
	_drag(line, edge, Vector2(line.pixel(6.13), row), true)
	_check(absf(float(work.shot.tracks[first].start) - 3.13) < 0.004
		and absf(float(work.shot.tracks[first].end) - 6.13) < 0.004, "Shiftで端を動かすと帯全体が移動する")
	_check(work.undo_edit(), "端からの移動を取り消す")
	center.x = line.pixel(3.5)
	_drag(line, center, Vector2(line.pixel(4.63), row), true, false, false, true)
	_check(is_equal_approx(float(work.shot.tracks[first].start), 3.25)
		and is_equal_approx(float(work.shot.tracks[first].end), 6.25), "本体のShiftで目盛りに吸着する")
	_check(work.undo_edit(), "目盛りへの移動を取り消す")
	_drag(line, center, Vector2(line.pixel(4.63), row), true, true, false, true)
	_check(absf(float(work.shot.tracks[first].start) - 3.13) < 0.004
		and absf(float(work.shot.tracks[first].end) - 6.13) < 0.004, "同じ位置でもAltを押すと吸着しない")
	_check(work.undo_edit(), "吸着なしの移動を取り消す")
	_drag(line, edge, Vector2(line.pixel(6.37), row))
	_check(is_equal_approx(float(work.shot.tracks[first].start), 2.0)
		and absf(float(work.shot.tracks[first].end) - 6.37) < 0.004, "通常の右端操作では終端だけが伸びる")
	var left := Vector2(line.pixel(2.0), row)
	_drag(line, left, Vector2(line.pixel(1.5), row))
	_check(absf(float(work.shot.tracks[first].start) - 1.5) < 0.004, "帯の左端でも長さを変えられる")
	_drag(line, Vector2(line.pixel(7.0), 12), Vector2(line.pixel(2.9), 12))
	_check(absf(work.time - 2.9) < 0.004, "目盛りのドラッグはその場で再生位置を戻す")
	var center_x: float = line.pixel(4.0)
	var playhead: float = line.pixel(work.time)
	_wheel(line, center_x, true, MOUSE_BUTTON_WHEEL_UP)
	_check(absf(line.pixel(work.time) - playhead) < line._fixed_scale() + 0.01 and line.pixel(4.0) > center_x,
		"Ctrl＋ホイールで再生線を1コマ以内に保って拡大する")
	var before_pan: float = line.time_at(center_x)
	_wheel(line, center_x, false, MOUSE_BUTTON_WHEEL_DOWN)
	_check(line.time_at(center_x) > before_pan, "ホイールで右へ送る")
	if split != null:
		var bottom := line.get_parent().get_parent() as Control
		var handle := split.get_drag_area_controls()[0]
		var start := handle.size * 0.5
		var original_height := bottom.size.y
		_drag(handle, start, start + Vector2(0.0, -90.0), false, false, true)
		await create_timer(0.1).timeout
		_check(bottom.size.y > original_height + 30.0, "下の時間軸を境目のドラッグで縦に広げられる")
	var capture := OS.get_environment("VAHREN_TIMELINE_492_CAPTURE")
	if graphical and not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "画面写真を保存")
	await _check_split_media(work, line)
	await _check_optional_properties_history(work, line)
	work.queue_free()
	await process_frame
	print("演出タイムラインのマウス操作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 分割済みの音声を移しても、素材の読み始めとキーの値は同じ相対位置に残る。
func _check_split_media(work: Control, line: Control) -> void:
	var audio := {"id":"bell", "kind":"audio", "start":2.0, "end":5.0,
		"source_in":0.5, "keys":{"volume":[[0.0, 0.5], [1.5, 0.8]]}}
	var clips := {"duration":9.0, "tracks":[audio]}
	var cut := Cuts.split_track(clips, 0, 3.5, "other")
	if not _check(String(cut.problem).is_empty(), "分割済みの音声帯を用意できる"):
		return
	work.edit_shot(cut.shot)
	await process_frame
	var right: Dictionary = work.shot.tracks[1]
	var original: Array = right.source_clock.duplicate()
	var y := 86.0
	_drag(line, Vector2(line.pixel(4.25), y), Vector2(line.pixel(5.25), y))
	_check(is_equal_approx(float(right.start), 4.5) and is_equal_approx(float(right.end), 6.0)
		and is_equal_approx(float(right.source_clock[0]), float(original[0]) + 1.0)
		and is_equal_approx(float(right.source_clock[1]), float(original[1]))
		and is_equal_approx(Cuts.key_origin(right), 3.0) and Cuts.validate(work.shot).is_empty(),
		"分割した音声の曲線と素材の読み始めを帯と一緒に運ぶ")
	var before: Dictionary = work.shot.duplicate(true)
	_drag(line, Vector2(line.pixel(5.25), y), Vector2(line.pixel(3.0), y))
	var after: Dictionary = work.shot.duplicate(true)
	var moved: Dictionary = after.tracks[1]
	_check(after.tracks[0] == before.tracks[0] and is_equal_approx(float(moved.start), 2.25)
		and is_equal_approx(float(moved.end), 3.75) and Cuts.validate(after).is_empty(),
		"別段の分割音声を元の片に重ねても、元の片は動かない")
	_check(moved.get("split_group", "bell") != "bell" and moved.get("motion_origin_id") == "bell"
		and is_equal_approx(Cuts._media_time(moved, moved.start), 2.0)
		and is_equal_approx(Cuts.key_origin(moved), 0.75) and moved.keys == before.tracks[1].keys,
		"再生IDを分けても音声の読み始めと音量曲線を保つ")
	_check(work.undo_edit() and work.shot == before, "重ねる前の再生IDと時刻に一度で戻る")
	_check(work.redo_edit() and work.shot == after, "重ねた分割音声の再生IDと時刻が再現される")



# 旧作品の省略欄は、右の設定を開き直しても履歴の外から書き足さない。
func _check_optional_properties_history(work: CutEditor, line: CutEditor.Timeline) -> void:
	for kind: String in ["text", "message_window", "choice"]:
		var band := {"id": "legacy_band", "kind": kind, "start": 1.0, "end": 7.0, "layer": 100}
		if kind == "choice":
			band.items = [CutEditor.Choice.default_item(0, 1, "continue", "続ける")]
		var shot := {"duration": 9.0, "tracks": [band]}
		if not _check(Cuts.validate(shot).is_empty(), "%s の省略欄を保存形式が受け入れる" % kind):
			continue
		work.edit_shot(shot)
		await process_frame
		var scroll := work._timeline_scroll
		scroll.scroll_vertical = roundi(scroll.get_v_scroll_bar().max_value)
		await process_frame
		var from := Vector2(line.pixel(4.0), line.HEADER + (line.layer_slot(100) + 0.5) * line.ROW)
		var to := Vector2(from.x, from.y + line.ROW)
		_drag(line, from, to)
		if not _check(work.shot.tracks[0].layer == 101, "%s の帯を101段目へ移せる" % kind):
			continue
		var undone := work.undo_edit()
		_check(undone and work.shot.tracks[0].layer == 100
			and not work.shot.tracks[0].has("properties") and line.layer_slot(104) < 0,
			"%s の取り消しで段と省略した設定が戻る" % kind)
		var redone := work.redo_edit()
		_check(redone and work.shot.tracks[0].layer == 101
			and not work.shot.tracks[0].has("properties") and line.layer_slot(104) >= 0,
			"%s のやり直しで帯と予備行が戻る" % kind)

func _drag(line: Control, from: Vector2, to: Vector2, shift := false, alt := false, grabber := false,
		after_press := false) -> void:
	var transform := line.get_global_transform_with_canvas()
	if graphical or grabber:
		var hover := InputEventMouseMotion.new()
		hover.position = transform * from
		hover.global_position = hover.position
		root.push_input(hover, true)
	# 本体で押下前からShiftを押すと範囲選択。帯をつかんだ後で修飾キーを押す。
	_button(line, from, MOUSE_BUTTON_LEFT, true, shift and not after_press, alt and not after_press, false, grabber)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.shift_pressed = shift
	motion.alt_pressed = alt
	if graphical or grabber:
		motion.position = transform * to
		motion.global_position = motion.position
		motion.relative = transform.basis_xform(to - from)
		root.push_input(motion, true)
		to = line.get_global_transform_with_canvas().affine_inverse() * motion.position
	else:
		line._gui_input(motion)
	_button(line, to, MOUSE_BUTTON_LEFT, false, shift, alt, false, grabber)


func _wheel(line: Control, x: float, control: bool, button: MouseButton) -> void:
	_button(line, Vector2(x, 12.0), button, true, false, false, control)
	_button(line, Vector2(x, 12.0), button, false, false, false, control)


func _button(line: Control, at: Vector2, button: MouseButton, down: bool,
		shift: bool, alt: bool, control: bool, grabber := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = down
	event.shift_pressed = shift
	event.alt_pressed = alt
	event.ctrl_pressed = control
	if graphical or grabber:
		event.position = line.get_global_transform_with_canvas() * at
		event.global_position = event.position
		root.push_input(event, true)
	else:
		line._gui_input(event)
