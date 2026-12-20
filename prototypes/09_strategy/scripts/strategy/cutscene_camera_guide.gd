# 停止中の舞台にカメラの経路・画角を重ね、注目点と画角の角を編集する。
extends Control

signal view_changed
signal point_selected(at: float)
signal edit_started(channel: String)
signal center_changed(center: Vector2)
signal zoom_changed(zoom: float)
signal edit_finished

const Cuts := preload("cutscene_sample.gd")
const STAGE := Cuts.STAGE_SIZE
const MID := STAGE * 0.5
const HANDLE := 10.0
const VIEW_COLOR := Color("#9eddfa")
const OUTSIDE_COLOR := Color("#ffbe59")

var world := Transform2D.IDENTITY
var frame := Rect2()
var exposed := false

var _view_scale := 0.52
var _view_center := MID
var _base_view := Transform2D.IDENTITY
var _track := {}
var _points: Array[Vector3] = []
var _path: Array[PackedVector2Array] = []
var _backgrounds: Array[Rect2] = []
var _at := 0.0
var _valid := false
var _drag := ""
var _editing := false
var _press := Vector2.ZERO
var _last := Vector2.ZERO
var _hold := Vector2.ZERO
var _zoom_corner := Vector2.ONE


# 下見の表示位置は編集したカメラの値から独立する。
func overview() -> Transform2D:
	return Transform2D(Vector2.RIGHT * _view_scale, Vector2.DOWN * _view_scale,
		MID - _view_center * _view_scale)


func reset_view() -> void:
	_view_scale = 0.52
	_view_center = MID
	view_changed.emit()


# 時刻と選択の変化だけで経路全体を計算し直さない。
func present(track: Dictionary, at: float, base_view: Transform2D, backgrounds: Array[Rect2]) -> void:
	_at = at
	_base_view = base_view
	world = base_view * overview()
	if _track != track:
		_track = track.duplicate(true)
		_rebuild_path(track)
	_valid = float(track.start) <= at and at <= float(track.end)
	var pose := Cuts.camera_at(track, clampf(at, float(track.start), float(track.end)))
	var center := Vector2(pose.x, pose.y)
	var screen_size := STAGE / clampf(pose.zoom, Cuts.CAMERA_ZOOM_MIN, Cuts.CAMERA_ZOOM_MAX)
	var next_frame := Rect2(center - screen_size * 0.5, screen_size)
	if next_frame != frame or _backgrounds != backgrounds:
		frame = next_frame
		_backgrounds = backgrounds
		exposed = _outside_background(frame, backgrounds)
	show()
	queue_redraw()


# キー間を既存イージングで補い、実際に通る位置を描く。
func _rebuild_path(track: Dictionary) -> void:
	var start := float(track.start)
	var end := float(track.end)
	var origin := Cuts.key_origin(track)
	var key_times := {}
	var jumps := {}
	for channel: String in Cuts.CHANNELS.camera:
		var keys: Array = track.get("keys", {}).get(channel, [])
		for i: int in keys.size():
			var key: Array = keys[i]
			var t := origin + float(key[0])
			if t < start or t > end:
				continue
			key_times[t] = true
			if channel != "zoom" and i > 0:
				var previous: Array = keys[i - 1]
				if previous.size() > 2 and previous[2] == "step" and previous[1] != key[1]:
					jumps[t] = true
	var times: Array[float] = []
	times.assign(key_times.keys())
	times.sort()
	_points.clear()
	for at: float in times:
		var pose := Cuts.camera_at(track, at)
		_points.append(Vector3(pose.x, pose.y, at))
	if not key_times.has(start):
		times.push_front(start)
	if not key_times.has(end):
		times.append(end)
	_path.clear()
	var steps := clampi(floori(192.0 / maxi(1, times.size() - 1)), 1, 12)
	var line := PackedVector2Array()
	for interval in range(times.size() - 1):
		var first := times[interval]
		var last := times[interval + 1]
		for i in steps:
			var at := lerpf(first, last, float(i) / steps)
			var pose := Cuts.camera_at(track, at)
			line.append(Vector2(pose.x, pose.y))
		# 瞬時に移動する区間の終端を別の線にし、通らない位置を経路にしない。
		if jumps.has(last):
			var before := Cuts.camera_at(track, last - minf((last - first) * 0.0001, 0.000001))
			line.append(Vector2(before.x, before.y))
			_path.append(line)
			line = PackedVector2Array()
	var finish := Cuts.camera_at(track, end)
	line.append(Vector2(finish.x, finish.y))
	if line.size() > 1:
		_path.append(line)


# 画角を各背景の端で縦長に区切り、その帯の高さ全体を覆うか調べる。
static func _outside_background(area: Rect2, backgrounds: Array[Rect2]) -> bool:
	var spans: Array[Rect2] = []
	var borders: Array[float] = [area.position.x, area.end.x]
	for art: Rect2 in backgrounds:
		if art.encloses(area):
			return false
		var inside := art.intersection(area)
		if inside.has_area():
			spans.append(inside)
			borders.append(inside.position.x)
			borders.append(inside.end.x)
	spans.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y)
	borders.sort()
	for i in range(borders.size() - 1):
		if borders[i + 1] - borders[i] <= 0.001:
			continue
		var x := (borders[i + 1] + borders[i]) * 0.5
		var y := area.position.y
		for span: Rect2 in spans:
			if x >= span.position.x and x <= span.end.x and span.position.y <= y + 0.001:
				y = maxf(y, span.end.y)
		if y < area.end.y - 0.001:
			return true
	return false


func _draw() -> void:
	if _base_view.x.x <= 0.0:
		return
	var line := Color("#111a23")
	var output := world * frame
	var color := OUTSIDE_COLOR if exposed else VIEW_COLOR
	if not _valid:
		color.a = 0.55
	var stage := _base_view * Rect2(Vector2.ZERO, STAGE)
	draw_rect(stage, line, false, 1.0)
	var stage_corners := _corners(world * Rect2(Vector2.ZERO, STAGE))
	for i: int in stage_corners.size():
		draw_dashed_line(stage_corners[i], stage_corners[(i + 1) % stage_corners.size()],
			Color(0.84, 0.89, 0.94, 0.35), 1.0, 6.0)
	for segment: PackedVector2Array in _path:
		var projected := PackedVector2Array()
		for p: Vector2 in segment:
			projected.append(world * p)
		draw_polyline(projected, line, 5, true)
		draw_polyline(projected, VIEW_COLOR, 2, true)
	for key: Vector3 in _points:
		var pos := world * Vector2(key.x, key.y)
		draw_circle(pos, 6, line, true, -1, true)
		draw_circle(pos, 3.5, VIEW_COLOR, true, -1, true)
	draw_rect(output.grow(1.0), line, false, 4, true)
	draw_rect(output, color, false, 2, true)
	var center := output.get_center()
	draw_circle(center, 9, line, true, -1, true)
	draw_circle(center, 5, color, true, -1, true)
	if _valid:
		for corner: Vector2 in _corners(output):
			draw_rect(Rect2(corner - Vector2(4, 4), Vector2(8, 8)), color)
	var label := "%.2f 秒　画角" % _at
	if exposed:
		label += "　背景の範囲外を含む"
	var font := get_theme_default_font()
	var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var label_pos := (output.position + Vector2(0, -23)).clamp(Vector2(6, 4), size - Vector2(text_width + 14, 24))
	draw_rect(Rect2(label_pos, Vector2(text_width + 12, 20)), line)
	draw_string(font, label_pos + Vector2(6, 15), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func _corners(box: Rect2) -> Array[Vector2]:
	return [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]


func _mouse_world(local: Vector2) -> Vector2:
	return world.affine_inverse() * local


func _zoom_view(at: Vector2, factor: float) -> void:
	var anchor := _mouse_world(at)
	_view_scale = clampf(_view_scale * factor, 0.08, 4.0)
	var fitted_delta := _base_view.affine_inverse() * at - MID
	_view_center = anchor - fitted_delta / _view_scale
	view_changed.emit()


func _gui_input(event: InputEvent) -> void:
	if _base_view.x.x <= 0.0:
		return
	if event is InputEventMouseMotion:
		_move(event.position)
		return
	if not event is InputEventMouseButton:
		return
	var at: Vector2 = event.position
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			finish_drag()
			_drag = "view"
			_last = at
		elif _drag == "view":
			finish_drag()
		accept_event()
	elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _drag.is_empty():
			_zoom_view(at, 1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2)
		accept_event()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin(at)
		else:
			finish_drag()
		accept_event()


func _corner_at(at: Vector2, output: Rect2) -> Vector2:
	if _valid:
		for corner: Vector2 in _corners(output):
			if at.distance_to(corner) <= HANDLE:
				return corner
	return Vector2.INF


func _get_cursor_shape(at: Vector2) -> CursorShape:
	if not _drag.is_empty():
		return CURSOR_DRAG
	var output := world * frame
	var corner := _corner_at(at, output)
	if corner != Vector2.INF:
		var side := (corner - output.get_center()).sign()
		return CURSOR_FDIAGSIZE if side.x == side.y else CURSOR_BDIAGSIZE
	elif (_valid and at.distance_to(output.get_center()) <= HANDLE) or not is_nan(_marker(at)):
		return CURSOR_MOVE
	return CURSOR_ARROW


func _begin(at: Vector2) -> void:
	finish_drag()
	var output := world * frame
	_press = at
	var corner := _corner_at(at, output)
	if corner != Vector2.INF:
		_drag = "zoom"
		var reference := _mouse_world(corner)
		_zoom_corner = (reference - frame.get_center()).sign()
		_hold = _mouse_world(at) - reference
		return
	var chosen := _marker(at)
	if not is_nan(chosen):
		point_selected.emit(chosen)
		output = world * frame
	if (_valid and at.distance_to(output.get_center()) <= HANDLE) or not is_nan(chosen):
		_drag = "center"
		_hold = _mouse_world(at) - frame.get_center()


# 重なったキーは現在時刻に近いものを選び、別時刻は定規からも選べる。
func _marker(at: Vector2) -> float:
	var best := NAN
	var gap := HANDLE + 0.001
	for key: Vector3 in _points:
		var dist := at.distance_to(world * Vector2(key.x, key.y))
		if dist < gap - 0.01 or (dist <= HANDLE and absf(dist - gap) <= 0.01 and absf(key.z - _at) < absf(best - _at)):
			best = key.z
			gap = dist
	return best


func _move(at: Vector2) -> void:
	if _drag == "view":
		_view_center -= (at - _last) / world.x.x
		_last = at
		view_changed.emit()
		accept_event()
	elif not _drag.is_empty() and (_editing or at.distance_to(_press) >= 3.0):
		if not _editing:
			_editing = true
			edit_started.emit("zoom" if _drag == "zoom" else "x")
		var aim := _mouse_world(at) - _hold
		if _drag == "center":
			center_changed.emit(aim)
		else:
			var scale := (aim - frame.get_center()).dot(_zoom_corner * MID) / MID.length_squared()
			zoom_changed.emit(clampf(1.0 / maxf(scale, 0.001), Cuts.CAMERA_ZOOM_MIN, Cuts.CAMERA_ZOOM_MAX))
		accept_event()


func finish_drag() -> void:
	if _editing:
		_editing = false
		edit_finished.emit()
	_drag = ""
