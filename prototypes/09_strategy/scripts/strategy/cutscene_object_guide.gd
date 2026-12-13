# 演出の下見で、描画された物の選択と変形の入力を受け持つ。
# 編集の値だけを送るので、キー・保存・履歴は演出エディターが扱う。
extends Control

signal selection_changed(ids: PackedStringArray, primary: String)
signal edit_started
signal values_changed(changes: Array[Dictionary])
signal edit_finished

const HANDLE_RADIUS := 5.0
const INK := Color("#74dbff")
const GUIDE := Color("#ffc978")
var items: Array[Dictionary] = []
var selected := PackedStringArray()
var snap_enabled := true
var show_rotation := true
var show_center := true
var _stage := Rect2()
var _primary := ""
var _drag := {}
var _last_click := Vector2.INF
var _snap_lines := Vector2.INF
var _images := {}


func present(geometry: Array[Dictionary], ids: PackedStringArray, primary: String, stage: Rect2) -> void:
	items = geometry
	selected = ids
	_primary = primary
	_stage = stage
	var active_images := {}
	for item in items:
		if item.has("texture"):
			var texture_id: int = item.texture.get_instance_id()
			if _images.has(texture_id):
				active_images[texture_id] = _images[texture_id]
	_images = active_images
	queue_redraw()


# 画像の透明な所は奥の帯を選べる。骨の絵などは合成後の枠を使う。
func hit_test(point: Vector2) -> PackedStringArray:
	var hits := PackedStringArray()
	if not _stage.has_point(point):
		return hits
	for i in range(items.size() - 1, -1, -1):
		var item := items[i]
		if Geometry2D.is_point_in_polygon(point, item.quad) and _opaque_at(item, point):
			hits.append(item.id)
	return hits


func _opaque_at(item: Dictionary, point: Vector2) -> bool:
	if not item.has("texture") or not item.has("source_rect"):
		return true
	var texture: Texture2D = item.texture
	var key := texture.get_instance_id()
	if not _images.has(key):
		_images[key] = texture.get_image()
	var image: Image = _images[key]
	if image == null or image.is_empty():
		return true
	var quad: PackedVector2Array = item.quad
	var placement := Transform2D(quad[1] - quad[0], quad[3] - quad[0], quad[0])
	if is_zero_approx(placement.determinant()):
		return false
	var uv := placement.affine_inverse() * point
	var source: Rect2 = item.source_rect
	var pixel := Vector2i((source.position + uv * source.size).floor())
	if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
		return false
	return image.get_pixelv(pixel).a >= 0.05


func _group() -> Array[Dictionary]:
	return items.filter(func(item: Dictionary) -> bool: return selected.has(item.id))


func _bounds(points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds


func _control_quad(group: Array[Dictionary]) -> PackedVector2Array:
	if group.size() == 1:
		return group[0].quad
	var bounds := _bounds(group[0].quad)
	for item in group:
		bounds = bounds.merge(_bounds(item.quad))
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])


func _rotation_handle(quad: PackedVector2Array) -> Vector2:
	var edge := (quad[0] + quad[1]) * 0.5
	return edge + (edge - _center(quad)).normalized() * 24.0 / _pixel_scale()


func _center(quad: PackedVector2Array) -> Vector2:
	return (quad[0] + quad[2]) * 0.5


func _pixel_scale() -> float:
	return maxf(0.01, get_viewport().get_final_transform().x.length())


# マウスと試験は同じつまみを使う。
func handle_points(id: String) -> Dictionary:
	var group := _group()
	if group.is_empty() or not selected.has(id):
		return {}
	var quad := _control_quad(group)
	var points := {}
	if group.all(func(item: Dictionary) -> bool: return item.has("scale")):
		points["scale"] = quad[2]
	if show_rotation and group.all(func(item: Dictionary) -> bool: return item.has("rotation")):
		points["rotate"] = _rotation_handle(quad)
	return points


func _handle(point: Vector2, group: Array[Dictionary]) -> Dictionary:
	if group.is_empty():
		return {}
	var points := handle_points(group[0].id)
	var quad := _control_quad(group)
	var radius := (HANDLE_RADIUS + 3.0) / _pixel_scale()
	if points.has("rotate") and point.distance_to(points.rotate) <= radius:
		return {"mode": "rotate", "quad": quad}
	if points.has("scale"):
		for i in quad.size():
			if point.distance_to(quad[i]) <= radius:
				return {"mode": "scale", "quad": quad, "corner": i}
	return {}


func _get_cursor_shape(point: Vector2) -> CursorShape:
	if _drag.get("editing", false):
		return CURSOR_DRAG
	var handle := _handle(point, _group())
	if handle.get("mode") == "scale":
		return CURSOR_FDIAGSIZE if int(handle.corner) % 2 == 0 else CURSOR_BDIAGSIZE
	if handle.get("mode") == "rotate":
		return CURSOR_CROSS
	return CURSOR_MOVE if not hit_test(point).is_empty() else CURSOR_ARROW


func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	tooltip_text = "ドラッグで移動、角で拡大、丸で回転。Shiftで方向を固定、Altで吸着を外す。矢印で1px、Shift＋矢印で10px。"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			_press(event)
		elif not _drag.is_empty():
			_drag_to(event)
			_release(event.position)
		accept_event()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		_drag_to(event)
		accept_event()
	elif event is InputEventKey and event.pressed and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		_key(event)


func _press(event: InputEventMouseButton) -> void:
	var group := _group()
	var mode := _handle(event.position, group)
	if not mode.is_empty():
		_drag = mode
	else:
		var hits := hit_test(event.position)
		if hits.is_empty():
			_drag = {"mode": "marquee", "add": event.ctrl_pressed, "cursor": event.position}
		else:
			var closest := hits[0]
			if event.ctrl_pressed:
				var ids := selected.duplicate()
				var found := ids.find(closest)
				if found >= 0:
					ids.remove_at(found)
				else:
					ids.append(closest)
				selection_changed.emit(ids, ids[-1] if not ids.is_empty() else "")
				return
			var cycle := event.alt_pressed or _last_click.distance_to(event.position) <= 4.0 / _pixel_scale()
			var click_id := hits[(hits.find(_primary) + 1) % hits.size()] if cycle else closest
			# 奥を選ぶのは短いクリックのときだけ。Altを押して動かすと選んだ物の吸着を外す。
			if not Array(hits).any(func(id: String) -> bool: return selected.has(id)):
				selection_changed.emit(PackedStringArray([closest]), closest)
			_drag = {"mode": "move", "click_id": click_id}
			group = _group()
			if group.is_empty():
				_drag.clear()
				return
	_drag["start"] = event.position
	_drag["group"] = group
	_drag["editing"] = false


func _drag_to(event: InputEventMouse) -> void:
	var from: Vector2 = _drag.start
	var delta := event.position - from
	if _drag.mode == "marquee":
		_drag.cursor = event.position
		queue_redraw()
		return
	if not _drag.editing:
		if delta.length() < 3.0 / _pixel_scale():
			return
		_drag.editing = true
		edit_started.emit()
	var changes: Array[Dictionary] = []
	var group: Array[Dictionary] = _drag.group
	_snap_lines = Vector2.INF
	if _drag.mode == "move":
		var fixed := -1
		if event.shift_pressed:
			fixed = 1 if absf(delta.x) >= absf(delta.y) else 0
			delta[fixed] = 0.0
		if snap_enabled and not event.alt_pressed:
			delta = _snap_move(group, delta, fixed)
		for item in group:
			var inv: Transform2D = item.world.affine_inverse()
			var position: Vector2 = inv * (item.anchor + delta)
			changes.append({"id": item.id, "values": {"x": position.x, "y": position.y}})
	else:
		var quad: PackedVector2Array = _drag.quad
		var pivot := _center(quad)
		if _drag.mode == "scale" and event.ctrl_pressed:
			pivot = quad[(int(_drag.corner) + 2) % 4]
		var old := from - pivot
		var next := event.position - pivot
		var angle := old.angle_to(next)
		if _drag.mode == "rotate" and event.shift_pressed:
			var index := group.find_custom(func(item: Dictionary) -> bool: return item.id == _primary)
			var original := deg_to_rad(float(group[maxi(0, index)].rotation))
			angle = snappedf(original + angle, deg_to_rad(15.0)) - original
		var ratio := clampf(next.dot(old) / maxf(old.length_squared(), 0.000001), 0.01, 100.0)
		for item in group:
			var offset: Vector2 = item.anchor - pivot
			var values := {}
			if _drag.mode == "scale":
				var current_scale := float(item.scale)
				var new_scale := minf(current_scale * ratio, maxf(10000.0, current_scale))
				values["scale"] = new_scale
				offset *= new_scale / current_scale
			else:
				values["rotation"] = float(item.rotation) + rad_to_deg(angle)
				offset = offset.rotated(angle)
			var position: Vector2 = item.world.affine_inverse() * (pivot + offset)
			values["x"] = position.x
			values["y"] = position.y
			changes.append({"id": item.id, "values": values})
	values_changed.emit(changes)
	queue_redraw()


func _axis_points(bounds: Rect2, axis: int) -> Array[float]:
	return [bounds.position[axis], bounds.get_center()[axis], bounds.end[axis]]


# 枠の端と中心を、画面や他の物の端・中心に吸着させる。
func _snap_move(group: Array[Dictionary], delta: Vector2, fixed: int) -> Vector2:
	var bounds := _bounds(_control_quad(group))
	bounds.position += delta
	var targets: Array[Rect2] = [_stage]
	for item in items:
		if not selected.has(item.id):
			targets.append(_bounds(item.quad))
	for axis in 2:
		if axis == fixed:
			continue
		var best := 8.0 / _pixel_scale()
		var correction := 0.0
		for target in targets:
			for to in _axis_points(target, axis):
				for from in _axis_points(bounds, axis):
					if absf(to - from) < best:
						best = absf(to - from)
						correction = to - from
						_snap_lines[axis] = to
		delta[axis] += correction
	return delta


func _release(point: Vector2) -> void:
	if _drag.mode == "marquee":
		var box := Rect2(_drag.start, point - _drag.start).abs()
		var ids := selected.duplicate() if _drag.add else PackedStringArray()
		for item in items:
			if box.has_area() and box.encloses(_bounds(item.quad)) and not ids.has(item.id):
				ids.append(item.id)
		selection_changed.emit(ids, ids[-1] if not ids.is_empty() else "")
	elif _drag.mode == "move" and not _drag.editing:
		var id: String = _drag.click_id
		selection_changed.emit(PackedStringArray([id]), id)
	_last_click = Vector2.INF if _drag.editing else point
	finish_gesture()


func finish_gesture() -> void:
	var edited: bool = _drag.get("editing", false)
	_drag.clear()
	_snap_lines = Vector2.INF
	queue_redraw()
	if edited:
		edit_finished.emit()


func _key(event: InputEventKey) -> void:
	if event.keycode == KEY_ESCAPE:
		finish_gesture()
		selection_changed.emit(PackedStringArray(), "")
		accept_event()
		return
	var direction: Vector2 = {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT,
		KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}.get(event.keycode, Vector2.ZERO)
	var group := _group()
	if direction == Vector2.ZERO or group.is_empty():
		return
	var changes: Array[Dictionary] = []
	for item in group:
		var position: Vector2 = item.position + direction * (10.0 if event.shift_pressed else 1.0)
		changes.append({"id": item.id, "values": {"x": position.x, "y": position.y}})
	edit_started.emit()
	values_changed.emit(changes)
	edit_finished.emit()
	accept_event()


func toggle_rotation() -> void:
	show_rotation = not show_rotation
	queue_redraw()


func _draw() -> void:
	var group := _group()
	for item in group:
		var outline: PackedVector2Array = item.quad.duplicate()
		outline.append(outline[0])
		draw_polyline(outline, INK, 1.0 / _pixel_scale())
	if not group.is_empty():
		var points := handle_points(group[0].id)
		var quad := _control_quad(group)
		var radius := HANDLE_RADIUS / _pixel_scale()
		if show_center:
			var center := _center(quad)
			draw_arc(center, radius, 0, TAU, 20, INK, 1.0 / _pixel_scale(), true)
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(center - axis * radius, center + axis * radius, INK, 1.0 / _pixel_scale())
		if points.has("scale"):
			for point in quad:
				draw_rect(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), INK)
		if points.has("rotate"):
			draw_line((quad[0] + quad[1]) * 0.5, points.rotate, INK)
			draw_circle(points.rotate, radius, INK)
	if _drag.get("mode") == "marquee":
		draw_rect(Rect2(_drag.start, _drag.cursor - _drag.start).abs(), INK, false, 1.0)
	if is_finite(_snap_lines.x):
		draw_line(Vector2(_snap_lines.x, _stage.position.y), Vector2(_snap_lines.x, _stage.end.y), GUIDE)
	if is_finite(_snap_lines.y):
		draw_line(Vector2(_stage.position.x, _snap_lines.y), Vector2(_stage.end.x, _snap_lines.y), GUIDE)
