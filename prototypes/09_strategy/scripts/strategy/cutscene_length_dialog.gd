# AviUtl2と同じく秒とフレームを相互に反映し、OKで一度だけ履歴に入れる。
extends "cutscene_time_dialog.gd"

const Points := preload("cutscene_band_points.gd")
const Cuts := preload("cutscene_sample.gd")
const EPS := 0.000001
const _RANGE_WARNING := "指定した長さでは範囲に収まりません。"
var track: Dictionary
var _row := -1
var _ids: Dictionary
var interval := false
var first := 0.0
var last := 0.0
var _length := 0.0
var _negative := false


static func show_for(editor: Control, owner_control: Control, section := false) -> void:
	var current: Dictionary = editor._current() if section else editor._command_track()
	if current.is_empty() or current.get("locked", false) or editor._timeline._points.dragging():
		return
	var ids: Dictionary = {current.id: true} if section else editor._command_band_ids(false)
	if ids.is_empty() or editor.BandGroups.protected_group(editor.shot, ids):
		return
	var dialog := new()
	dialog._ids = ids.duplicate()
	dialog.board = editor
	# Ctrlで明示した帯があれば設定欄と違う段でもそちらを基準にする。
	dialog._row = editor.KeyTools.track_index(editor.shot, current.id)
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
	first = track.start
	last = track.end
	if interval:
		var points: Array[float] = board._timeline._points.visible_times(track)
		var segment := points.bsearch(board.time, false)
		if segment > 0:
			first = points[segment - 1]
		if segment < points.size():
			last = points[segment]
	_length = last - first
	var extent := Vector2i(407, 105) if _single_object() else Vector2i(409, 106)
	_show_time(_length, _input_length, _submit, extent)


func _single_object() -> bool:
	return not interval and _ids.size() == 1


func _input_length(text: String, by_frame: bool) -> void:
	var value := text.strip_edges()
	if _single_object():
		_input_object(value, by_frame)
		return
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
	var had_warning := interval and ok.disabled and ok.tooltip_text == _RANGE_WARNING
	ok.disabled = not valid or (_ids.size() == 1 and not is_finite(_end_position()))
	ok.tooltip_text = _RANGE_WARNING if ok.disabled else ""
	if had_warning and not ok.disabled:
		_hide_interval_warning()


# マウスが静止中は文字列の更新だけでは消えないため、このOK直下に表示中の旧警告だけを閉じる。
func _hide_interval_warning() -> void:
	for panel in ok.get_children(true):
		if not panel is PopupPanel or not panel.visible or panel.theme_type_variation != &"TooltipPanel":
			continue
		for label in panel.get_children(true):
			if label is Label and label.theme_type_variation == &"TooltipLabel" and label.text == _RANGE_WARNING:
				panel.queue_free()
				return


# 0は入力欄では0のまま。OKで初めて1コマに補正する。
func _input_object(value: String, by_frame: bool) -> void:
	var count: float = value.to_float() * (1.0 if by_frame else board.MARKER_FPS)
	var valid := value.is_valid_float() and is_finite(count) and absf(count) <= 2147483647.0
	var whole := int(count if by_frame else count + 0.000001) if valid else 0
	_negative = count < 0
	_length = maxi(1, whole) / board.MARKER_FPS
	if by_frame:
		seconds.text = String.num(whole / board.MARKER_FPS, 6).trim_suffix(".0") if valid else ""
	else:
		frames.text = str(whole) if valid else ""
	ok.disabled = not valid
	ok.tooltip_text = ""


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
	if not interval:
		if _negative:
			_dismiss()
		else:
			_submit_objects()
		return
	var end := _end_position()
	if not is_finite(end):
		return
	var shift := end - float(track.end)
	if absf(shift) > EPS:
		var before: Dictionary = board._edit_view()
		var origin := Cuts.key_origin(track)
		var offsets: Array = track.get("midpoints", [])
		var points_before := offsets.duplicate()
		for i in offsets.size():
			if origin + float(offsets[i]) >= last - EPS:
				offsets[i] += shift
		board._apply_track_edge(track, "end", end)
		Points.sync_keys(track, points_before)
		board._rebuild()
		board._changed(title, before)
	_dismiss()


# 開始位置は固定。後ろから走査して、選択外も含む次の帯までの余白を段ごとに求める。
func _submit_objects() -> void:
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
				end = Points.resize_points(tracks[i], end, board.MARKER_FPS)
				if absf(end - item.end) > EPS or tracks[i] != item:
					board._apply_track_edge(tracks[i], "end", end)
					draft.duration = maxf(draft.duration, end)
					changed = true
		layers[layer] = start
		splits[split] = start
	if changed:
		# 元の場面がこの帯で終わる場合のみ短縮。明示的に空けた末尾を残す。
		if _single_object() and absf(last - board.shot.duration) <= EPS and tracks[_row].end < last:
			var tail := 0.0
			for item: Dictionary in tracks:
				tail = maxf(tail, item.end)
			for marker: Dictionary in board._markers():
				if marker.get("kind") != preload("cutscene_clock.gd").KIND_MEMO:
					tail = maxf(tail, marker.time)
			draft.duration = tail
		var problem := Cuts.validate(draft)
		if not problem.is_empty():
			ok.tooltip_text = problem
			return
		var before: Dictionary = board._edit_view()
		board.shot.tracks = tracks
		var shortened: bool = draft.duration < board.shot.duration
		board.shot.duration = draft.duration
		if shortened and board.time >= draft.duration:
			var line: Control = board._timeline
			board.time = line.frame_range._frame(line, draft.duration) / board.MARKER_FPS
			line.reveal_time(board.time)
		board._rebuild()
		board._changed(title, before)
	_dismiss()
