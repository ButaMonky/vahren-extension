# AviUtl2と同じく秒とフレームを相互に反映し、OKで一度だけ履歴に入れる。
extends Window

const Cuts := preload("cutscene_sample.gd")
const UiFont := preload("cutscene_ui_font.gd")
const EPS := 0.000001
var board: Control
var track: Dictionary
var _row := -1
var _ids: Dictionary
var interval := false
var first := 0.0
var last := 0.0
var seconds := LineEdit.new()
var frames := LineEdit.new()
var ok := Button.new()
var _length := 0.0


static func show_for(editor: Control, owner_control: Control, section := false) -> void:
	var current: Dictionary = editor._current()
	if current.is_empty() or current.get("locked", false) or editor._timeline._points.dragging():
		return
	var ids: Dictionary = {current.id: true} if section else editor._command_band_ids(false)
	if ids.is_empty() or editor.BandGroups.protected_group(editor.shot, ids):
		return
	var dialog := new()
	dialog._ids = ids.duplicate()
	dialog.board = editor
	# Ctrlで明示した帯があれば設定欄と違う段でもそちらを基準にする。
	dialog._row = editor.selected if ids.has(current.id) else editor.KeyTools.track_index(editor.shot, ids.keys()[0])
	if dialog._row < 0:
		dialog.free()
		return
	dialog.track = editor.shot.tracks[dialog._row]
	dialog.interval = section
	editor.pause()
	owner_control.get_window().add_child(dialog)
	dialog._open()


func _open() -> void:
	name = &"StoryLengthDialog"
	title = "選択区間の長さを変更" if interval else "オブジェクトの長さを変更"
	exclusive = true
	transient = true
	unresizable = true
	first = track.start
	last = track.end
	if interval:
		var points: Array[float] = board._timeline._points.visible_times(track)
		var segment := points.bsearch(board.time, false)
		if segment > 0:
			first = points[segment - 1]
		if segment < points.size():
			last = points[segment]
	var border := StyleBoxFlat.new()
	border.bg_color = Color("68778c")
	border.expand_margin_top = 31
	border.expand_margin_bottom = 1
	border.set_corner_radius_all(6)
	add_theme_stylebox_override("embedded_border", border)
	add_theme_font_override("title_font", UiFont.regular())
	add_theme_font_size_override("title_font_size", 13)
	var background := ColorRect.new()
	background.color = Color("efefef")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_field(seconds, "秒数指定", 12)
	_field(frames, "フレーム数指定", 39)
	ok.text = "OK"
	ok.position = Vector2(313, 73)
	_style(ok)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("fbfbfb") if state == "normal" else Color("deebfa")
		box.border_color = Color("c8c8c8") if state == "normal" else Color("2979c5")
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		if state == "focus":
			box.draw_center = false
		ok.add_theme_stylebox_override(state, box)
	ok.add_theme_color_override("font_disabled_color", Color("808080"))
	add_child(ok)
	ok.size = Vector2(82, 20)
	_length = last - first
	seconds.text = String.num(_length, 6).trim_suffix(".0")
	frames.text = str(roundi(_length * board.MARKER_FPS))
	seconds.text_changed.connect(_input_length.bind(false))
	frames.text_changed.connect(_input_length.bind(true))
	ok.pressed.connect(_submit)
	close_requested.connect(_dismiss)
	popup_centered(Vector2i(409, 106))
	seconds.grab_focus()
	seconds.select_all()


func _style(control: Control) -> void:
	control.add_theme_font_override("font", UiFont.regular())
	control.add_theme_font_size_override("font_size", 13)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "caret_color"]:
		control.add_theme_color_override(key, Color.BLACK)


func _field(field: LineEdit, caption: String, y: int) -> void:
	var label := Label.new()
	label.text = caption
	label.position = Vector2(13, y + 1)
	_style(label)
	add_child(label)
	_style(field)
	field.position = Vector2(96, y)
	field.add_theme_color_override("selection_color", Color("0078d7"))
	field.add_theme_color_override("font_selected_color", Color.WHITE)
	for state in ["normal", "read_only", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color("656565")
		box.set_border_width_all(1)
		box.content_margin_left = 3
		box.draw_center = state != "focus"
		field.add_theme_stylebox_override(state, box)
	field.text_submitted.connect(func(_value: String): _submit())
	add_child(field)
	field.size = Vector2(300, 21)


func _input_length(text: String, by_frame: bool) -> void:
	var value := text.strip_edges()
	var valid := value.is_valid_int() if by_frame else value.is_valid_float()
	var count := value.to_float() if valid else 0.0
	if not by_frame:
		count *= board.MARKER_FPS
	valid = is_finite(count) and count >= 0.5 and count <= (2147483647.0 if _ids.size() > 1 else float(board.shot.duration) * board.MARKER_FPS + EPS)
	_length = roundf(count) / board.MARKER_FPS if valid else 0.0
	if by_frame:
		seconds.text = String.num(_length, 6).trim_suffix(".0") if valid else ""
	else:
		frames.text = str(roundi(count)) if valid else ""
	ok.disabled = not valid or (_ids.size() == 1 and not is_finite(_end_position()))
	ok.tooltip_text = "指定した長さでは範囲に収まりません。" if ok.disabled else ""


func _same_target() -> bool:
	return _row >= 0 and _row < board.shot.tracks.size() and is_same(board.shot.tracks[_row], track) \
		and (not interval or is_same(board._current(), track))


func _end_position() -> float:
	if not _same_target() or track.get("locked", false):
		return NAN
	var end := float(track.end) + (_length - (last - first))
	var plan: Dictionary = board._aligned_edge_plan(track, false, end, {_row: false})
	return plan.guide[1] if not plan.locked and absf(plan.guide[1] - end) <= EPS else NAN


func _submit() -> void:
	if not visible or ok.disabled:
		return
	if not interval and board._command_band_ids(false) != _ids:
		return
	if _ids.size() > 1:
		_submit_many()
		return
	var end := _end_position()
	if not is_finite(end):
		return
	var shift := end - float(track.end)
	if absf(shift) > EPS:
		var before: Dictionary = board._edit_view()
		if interval:
			var origin := Cuts.key_origin(track)
			var offsets: Array = track.get("midpoints", [])
			for i in offsets.size():
				if origin + float(offsets[i]) >= last - EPS:
					offsets[i] += shift
		board._apply_track_edge(track, "end", end)
		board._rebuild()
		board._changed(title, before)
	_dismiss()


# 開始位置は固定。後ろから走査して、選択外も含む次の帯までの余白を段ごとに求める。
func _submit_many() -> void:
	if not _same_target() or board.BandGroups.protected_group(board.shot, _ids):
		return
	var draft: Dictionary = board.shot.duplicate()
	var tracks: Array = board.shot.tracks.duplicate()
	draft.tracks = tracks
	var order := range(tracks.size())
	order.sort_custom(func(a: int, b: int) -> bool: return tracks[a].start > tracks[b].start)
	var layers := {}
	var splits := {}
	var changed := false
	for i: int in order:
		var item: Dictionary = tracks[i]
		var start := float(item.start)
		var layer: int = board.Layers.layer_of(item)
		var split: String = item.get("split_group", item.id)
		if _ids.has(item.id):
			var minimum: float = board._aligned_minimum(item)
			var end := start + maxf(_length, minimum)
			# 1.2 - 1.0 が 0.2 を割る場合などは最終キーを範囲内に残す。
			if end - start < minimum:
				end = minf(item.end, end + maxf(1.0, item.end) * 2.220446049250313e-16)
			if item.has("layer"):
				end = minf(end, layers.get(layer, INF))
			if item.has("split_group"):
				end = minf(end, splits.get(split, INF))
			if absf(end - item.end) > EPS:
				tracks[i] = item.duplicate()
				board._apply_track_edge(tracks[i], "end", end)
				draft.duration = maxf(draft.duration, end)
				changed = true
		layers[layer] = start
		splits[split] = start
	if changed:
		var problem := Cuts.validate(draft)
		if not problem.is_empty():
			ok.tooltip_text = problem
			return
		var before: Dictionary = board._edit_view()
		board.shot.tracks = tracks
		board.shot.duration = draft.duration
		board._rebuild()
		board._changed(title, before)
	_dismiss()


func _dismiss() -> void:
	hide()
	queue_free()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_dismiss()
