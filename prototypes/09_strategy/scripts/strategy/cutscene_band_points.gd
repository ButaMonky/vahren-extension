# 帯の中間点は分割・トリム後も元の素材の時間を基準にする。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Keys := preload("cutscene_key_tools.gd")
const HIT := 6.0
const EPS := 0.000001
var _track: Dictionary = {}
var _index := -1
var _last_x := 0.0
var _x := 0.0
var _at := 0.0
var _preview := 0.0
var _strip_drag := false


static func inside(track: Dictionary, at: float) -> bool:
	return at > float(track.start) + EPS and at < float(track.end) - EPS


static func nearest(line: Control, track: Dictionary, seconds: float) -> int:
	var offsets: Array = track.get("midpoints", [])
	var best := HIT
	var found := -1
	for i in offsets.size():
		var at := Cuts.key_origin(track) + float(offsets[i])
		var distance := absf(line.pixel(at) - line.pixel(seconds))
		if inside(track, at) and distance <= best:
			best = distance
			found = i
	return found


static func can_add(track: Dictionary, at: float) -> bool:
	if not inside(track, at):
		return false
	for offset: float in track.get("midpoints", []):
		if absf(Cuts.key_origin(track) + offset - at) < EPS:
			return false
	return true


static func edit(board: Control, track: Dictionary, at: float, remove: bool) -> void:
	var offsets: Array = track.get("midpoints", [])
	var index := nearest(board._timeline, track, at) if remove else -1
	if (remove and index < 0) or (not remove and not can_add(track, at)):
		return
	var before: Dictionary = board._edit_view()
	if remove:
		offsets.remove_at(index)
		if offsets.is_empty():
			track.erase("midpoints")
	else:
		offsets.insert(offsets.bsearch(at - Cuts.key_origin(track)), at - Cuts.key_origin(track))
		track.midpoints = offsets
	board._changed("中間点を削除" if remove else "中間点を追加", before)


func draw(line: Control, track: Dictionary, top: float) -> void:
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		var active := i == _index and is_same(track, _track)
		var at := _preview if active else Cuts.key_origin(track) + float(offsets[i])
		if not inside(track, at):
			continue
		var x: float = roundf(line.pixel(at))
		if x < line.LABELS or x > line.size.x:
			continue
		line.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, top), Vector2(x + 5, top),
			Vector2(x, top + 5)]), Color.WHITE if active else Color("bfbfbf"))


func dragging() -> bool:
	return _index >= 0


func cancel() -> void:
	_index = -1
	_strip_drag = false
	_track = {}


func hit_track(line: Control, point: Vector2) -> int:
	var row: Dictionary = line._row_data(point)
	if row.is_empty() or row.prop != "" or point.x < line.LABELS \
			or fposmod(point.y - line.HEADER, line.row_height) > 8.0:
		return -1
	for member: int in row.members:
		var track: Dictionary = line.workbench.shot.tracks[member]
		if not track.get("locked", false) and track.has("midpoints") and nearest(line, track, line.time_at(point.x)) >= 0:
			return member
	return -1


func handle(line: Control, event: InputEvent) -> bool:
	var board: Control = line.workbench
	if _index < 0:
		if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return false
		var member := hit_track(line, event.position)
		if member < 0:
			return false
		var track: Dictionary = board.shot.tracks[member]
		var hit := nearest(line, track, line.time_at(event.position.x))
		line.grab_focus()
		if board.selected != member:
			board._select_band(member, false, not line.select_group_on_click)
		_begin(line, track, hit, event.position.x)
		return true
	if _strip_drag:
		return false
	return _drag(line, event, 0.0)


func _begin(line: Control, track: Dictionary, index: int, x: float) -> void:
	_track = track
	_index = index
	_x = x
	_last_x = x
	_at = Cuts.key_origin(track) + float(track.midpoints[index])
	_preview = _at
	line.queue_redraw()
	line.workbench._inspector.strip.queue_redraw()


func handle_strip(panel: Control, event: InputEvent) -> bool:
	var line: Control = panel.board._timeline
	var track: Dictionary = panel.board._current()
	if _index < 0:
		if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return false
		var hit: int = panel.point_at(event.position)
		if hit < 0 or track.get("locked", false):
			return false
		panel.strip.grab_focus()
		panel.board.pause()
		_strip_drag = true
		_begin(line, track, hit, event.position.x)
		return true
	if not _strip_drag:
		return false
	if not is_same(track, _track):
		cancel()
		line.queue_redraw()
		return false
	return _drag(line, event, panel.duration / panel._time_width())


func _drag(line: Control, event: InputEvent, seconds_per_pixel: float) -> bool:
	var board: Control = line.workbench
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel()
	elif event is InputEventKey and event.pressed and event.get_modifiers_mask() == 0:
		if event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_preview += (1.0 if event.keycode == KEY_RIGHT else -1.0) / line.FPS
			_limit(line.FPS)
		elif event.keycode == KEY_S and not event.echo and is_same(board._current(), _track):
			var index := _index
			var at := _preview
			cancel()
			board._split_current_track(at, index)
	elif event is InputEventMouseMotion or (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		var delta: float = event.position.x - _x
		if event.position.x != _last_x:
			_last_x = event.position.x
			var target: float = _at + delta * seconds_per_pixel if _strip_drag else line.time_at(line.pixel(_at) + delta)
			_preview = _at if absf(delta) < 2 else roundf(target * line.FPS) / line.FPS
		_limit(line.FPS)
		if event is InputEventMouseButton:
			var member := Keys.track_index(board.shot, _track.id)
			if member >= 0 and is_same(board.shot.tracks[member], _track) and not _track.get("locked", false) and absf(_preview - _at) > EPS:
				var before: Dictionary = board._edit_view()
				_track.midpoints[_index] = _preview - Cuts.key_origin(_track)
				cancel()
				board._changed("中間点を移動", before)
			else:
				cancel()
	line.queue_redraw()
	board._inspector.strip.queue_redraw()
	return true


func _limit(fps: float) -> void:
	var origin := Cuts.key_origin(_track)
	var offsets: Array = _track.midpoints
	var low := float(_track.start)
	var high := float(_track.end)
	if _index > 0:
		low = maxf(low, origin + float(offsets[_index - 1]))
	if _index + 1 < offsets.size():
		high = minf(high, origin + float(offsets[_index + 1]))
	_preview = clampf(_preview, minf(_at, (floorf(low * fps + EPS) + 1) / fps),
		maxf(_at, (ceilf(high * fps - EPS) - 1) / fps))


func visible_times(track: Dictionary) -> Array[float]:
	var result: Array[float] = []
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		var at := _preview if i == _index and is_same(track, _track) else Cuts.key_origin(track) + float(offsets[i])
		if inside(track, at):
			result.append(at)
	return result


# 先頭と末尾も区切りに含める。分割前から残る範囲外の印は変更しない。
static func evenly(board: Control, track: Dictionary) -> void:
	var offsets: Array = track.get("midpoints", [])
	var origin := Cuts.key_origin(track)
	var slots: Array[int] = []
	for i in offsets.size():
		if inside(track, origin + float(offsets[i])):
			slots.append(i)
	var count := slots.size() + 1
	var frames := roundi((float(track.end) - float(track.start)) * board.MARKER_FPS)
	if count <= 1 or frames < count:
		return
	var before: Dictionary = board._edit_view()
	var changed := false
	for i in slots.size():
		var frame := roundi(float(frames) * (i + 1) / count)
		var at: float = float(track.start) - origin + frame / board.MARKER_FPS
		if absf(at - float(offsets[slots[i]])) > EPS:
			offsets[slots[i]] = at
			changed = true
	if changed:
		board._changed("中間点を均等配置", before)
