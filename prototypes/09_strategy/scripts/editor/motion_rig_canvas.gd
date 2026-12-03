# 骨・画像パーツ・槍の軌跡を同じ座標に描く。軸と槍の始点・終点はドラッグで編集する。
extends Control

const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const BACK := Color("#151c25")
const GRID := Color("#242f3d")
const BONE := Color("#78d9dc")
const GOLD := Color("#f7c87b")
const ONION_BEFORE := Color("#71aaff")
const ONION_AFTER := Color("#ff799c")

var maker
var _textures: Dictionary = {}
var _handles: Array[Dictionary] = []
var _drag: Dictionary = {}
var _drag_offset := Vector2.ZERO
var _zoom := 1.0

func _ready() -> void:
	clip_contents = true
	texture_filter = TEXTURE_FILTER_NEAREST

func reset_textures() -> void:
	_textures.clear()


# ドラッグ中の座標計算にも、同じ画像の寸法を使う。
func texture_for_path(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = maker.part_texture(path)
	return _textures[path]


# 足元を原点にして、画面の余白に全身と槍を並べて表示する。
func _view() -> Transform2D:
	var ppu := clampf(minf(size.x / 130.0, size.y / 100.0), 2.0, 10.0) * _zoom
	return Transform2D(Vector2(ppu, 0), Vector2(0, ppu), size * Vector2(0.47, 0.70))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if maker == null or maker.draft.is_empty():
		return
	var view := _view()
	var spacing := view.x.x * 8.0
	var horizontal := fposmod(view.origin.y, spacing)
	var vertical := fposmod(view.origin.x, spacing)
	while horizontal < size.y:
		draw_line(Vector2(0, horizontal), Vector2(size.x, horizontal), GRID)
		horizontal += spacing
	while vertical < size.x:
		draw_line(Vector2(vertical, 0), Vector2(vertical, size.y), GRID)
		vertical += spacing
	draw_line(Vector2(0, view.origin.y), Vector2(size.x, view.origin.y), Color("#434d5a"))
	draw_line(view.origin - Vector2(9, 0), view.origin + Vector2(9, 0), GOLD, 2)
	draw_line(view.origin - Vector2(0, 9), view.origin + Vector2(0, 9), GOLD, 2)

	_draw_onion(view)
	var pose: Dictionary = maker.current_pose()
	var bones: Dictionary = pose.get("bones", {})
	_handles.clear()
	for part: Dictionary in pose.get("parts", []):
		if not maker.part_preview_visible(part.id):
			continue
		var texture := texture_for_path(part.image)
		if texture != null:
			RigArt.draw_part(self, part, texture, view)
			_draw_angle_vertex(part, texture.get_size(), view)
			if not maker.moving and part.id == maker.part_id:
				if part.has("topology_transforms"):
					_draw_topology(part, texture.get_size(), view)
				elif not maker.has_corners(part.id) and not maker.has_mesh(part.id):
					draw_set_transform_matrix(view * part.transform)
					draw_rect(Rect2(-part.pivot, texture.get_size()), GOLD, false, 0.3)
					draw_set_transform_matrix(Transform2D.IDENTITY)
		if not maker.moving and part.id == maker.part_id and maker.part_editable(part.id):
			var anchor: Vector2 = view * part.transform.origin
			_add_handle("part", part.id, anchor, GOLD)
	for bone: Dictionary in maker.draft.bones:
		if not bones.has(bone.id):
			continue
		var basis: Transform2D = view * bones[bone.id]
		if bones.has(bone.parent):
			var parent: Transform2D = view * bones[bone.parent]
			draw_line(parent.origin, basis.origin, BONE.darkened(0.25), 2)
		draw_circle(basis.origin, 3, BONE if bone.id == maker.bone_id else BONE.darkened(0.3))
		if not maker.moving:
			_add_handle("bone", bone.id, basis.origin, GOLD if bone.id == maker.bone_id and maker.part_id.is_empty() else BONE)
	_draw_corner_handles(pose.get("parts", []), view)
	_draw_mesh_handles(pose.get("parts", []), view)
	if pose.has("spear") and not pose.spear.is_empty():
		var spear: Dictionary = pose.spear
		var origin: Vector2 = view * spear.origin
		var target: Vector2 = view * spear.target
		var tip: Vector2 = view * spear.tip
		draw_dashed_line(origin, target, Color("#c9a767"), 1.0, 5.0)
		draw_line(origin, tip, GOLD, 3.0)
		if spear.active:
			draw_circle(tip, 10.0, Color(1, 0.27, 0.16, 0.30))
		draw_circle(tip, 4.0, GOLD)
		_add_handle("from", "", origin, BONE)
		_add_handle("to", "", target, GOLD)
		var font := get_theme_default_font()
		draw_string(font, origin + Vector2(-15, -12), "始点", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BONE)
		draw_string(font, target + Vector2(-13, -12), "終点", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	var in_ik := _draw_ik_marker(view, bones)
	var hint := "骨の組み立て   ·   軸をドラッグ"
	if in_ik:
		hint = "手先・足先でポーズ   ·   目標をドラッグ"
	elif maker.moving:
		hint = "動きの下見"
	elif maker.has_corners(maker.part_id):
		hint = "四隅の変形   ·   枠の角をドラッグ"
	elif maker.has_mesh(maker.part_id):
		hint = "格子の変形   ·   ピンをドラッグ"
	hint += "   ·   ホイールで拡大"
	draw_string(get_theme_default_font(), Vector2(16, 26), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#a1afc1"))
	draw_string(get_theme_default_font(), view.origin + Vector2(10, 19), "足元 (0, 0)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a1afc1"))

func _draw_topology(part: Dictionary, texture_size: Vector2, view: Transform2D) -> void:
	var points := Rig.topology_positions(part, texture_size)
	var indices: PackedInt32Array = part.topology_indices
	for i in range(0, indices.size(), 3):
		var a: Vector2 = view * points[indices[i]]
		var b: Vector2 = view * points[indices[i + 1]]
		var c: Vector2 = view * points[indices[i + 2]]
		draw_polyline(PackedVector2Array([a, b, c, a]), BONE, 1.0)
	for point in points:
		draw_circle(view * point, 3.0, GOLD)


# 選んだ頂点を画像と照合できるよう、動きの下見でも番号を表示する。
func _draw_angle_vertex(part: Dictionary, size_px: Vector2, view: Transform2D) -> void:
	var vertex: int = maker.angle_preview_vertex(part.id)
	if vertex < 0:
		return
	var points := Rig.topology_positions(part, size_px) if part.has("topology_transforms") else Rig.mesh_positions(part, size_px)
	if vertex < points.size():
		var at := view * points[vertex]
		draw_arc(at, 7.0, 0.0, TAU, 16, GOLD, 2.0)
		draw_string(get_theme_default_font(), at + Vector2(9, -8), str(vertex + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, GOLD)


# 前後の姿勢は現在の絵より奥に描く。ポインター操作用の取っ手は作らない。
func _draw_onion(view: Transform2D) -> void:
	for sample: Dictionary in maker.onion_samples():
		var color := Color(ONION_BEFORE if sample.before else ONION_AFTER, sample.opacity)
		for part: Dictionary in sample.pose.get("parts", []):
			if not maker.part_preview_visible(part.id):
				continue
			var texture := texture_for_path(part.image)
			if texture != null:
				RigArt.draw_part(self, part, texture, view, color)
		var bones: Dictionary = sample.pose.get("bones", {})
		for bone: Dictionary in maker.draft.bones:
			if not bones.has(bone.id):
				continue
			var basis: Transform2D = bones[bone.id]
			var point := view * basis.origin
			if bones.has(bone.parent):
				var parent: Transform2D = bones[bone.parent]
				draw_line(view * parent.origin, point, color, 2.0, true)
			draw_circle(point, 3.0, color, true, -1, true)


# 目標に届かないときは、ドラッグ中も実際の先端と目標のずれを表示する。
func _draw_ik_marker(view: Transform2D, bones: Dictionary) -> bool:
	var marker: Dictionary = maker.ik_marker()
	if marker.is_empty() or not bones.has(marker.end):
		return false
	var target: Vector2 = view * Vector2(marker.target)
	var end: Transform2D = bones[marker.end]
	var actual: Vector2 = view * end.origin
	var color := GOLD if marker.reach else Color("#ff9886")
	if not marker.reach:
		draw_dashed_line(actual, target, color, 1.5)
		draw_circle(actual, 4.0, BONE, false, 1.5, true)
		draw_string(get_theme_default_font(), Vector2(16, 48), "目標に届きません", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)
	_handles.append({"kind": "ik", "id": marker.end, "point": target})
	draw_circle(target, 10.0, color, false, 2.0, true)
	draw_line(target - Vector2(15, 0), target - Vector2(5, 0), color, 1.5, true)
	draw_line(target + Vector2(5, 0), target + Vector2(15, 0), color, 1.5, true)
	draw_line(target - Vector2(0, 15), target - Vector2(0, 5), color, 1.5, true)
	draw_line(target + Vector2(0, 5), target + Vector2(0, 15), color, 1.5, true)
	draw_string(get_theme_default_font(), target + Vector2(13, 17), "目標", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
	return true


# 骨より手前に四隅を描き、編集できる組み立てモードでだけドラッグを受け付ける。
func _draw_corner_handles(parts: Array, view: Transform2D) -> void:
	if not maker.part_preview_visible(maker.part_id) or not maker.part_editable(maker.part_id) or not maker.has_corners(maker.part_id):
		return
	for part: Dictionary in parts:
		if part.id != maker.part_id:
			continue
		var texture := texture_for_path(part.image)
		if texture == null:
			return
		var points := Rig.corner_positions(part, texture.get_size())
		for i in points.size():
			points[i] = view * points[i]
		points.append(points[0])
		draw_polyline(points, Color(GOLD, 0.65), 1.0, true)
		for i in 4:
			var color := GOLD if maker.corner_index == i else BONE
			if not maker.moving:
				_handles.append({"kind": "corner", "id": part.id, "point": points[i], "corner": i})
			var p := points[i]
			var marker := PackedVector2Array([p + Vector2(0, -6), p + Vector2(6, 0),
				p + Vector2(0, 6), p + Vector2(-6, 0)])
			draw_colored_polygon(marker, color if not maker.moving else Color(color, 0.55))
		return


# 組み立てでは9点を直接つかめる。動きの下見では網と位置だけを表示する。
func _draw_mesh_handles(parts: Array, view: Transform2D) -> void:
	if not maker.part_preview_visible(maker.part_id) or not maker.part_editable(maker.part_id) or not maker.has_mesh(maker.part_id):
		return
	for part: Dictionary in parts:
		if part.id != maker.part_id:
			continue
		var texture := texture_for_path(part.image)
		if texture == null:
			return
		var points := Rig.mesh_positions(part, texture.get_size())
		for i in points.size():
			points[i] = view * points[i]
		for i in 3:
			var row := i * 3
			draw_polyline(PackedVector2Array([points[row], points[row + 1], points[row + 2]]), Color(GOLD, 0.55), 1, true)
			draw_polyline(PackedVector2Array([points[i], points[i + 3], points[i + 6]]), Color(GOLD, 0.55), 1, true)
		for i in points.size():
			var ink := GOLD if maker.mesh_index == i else BONE
			if not maker.moving:
				_handles.append({"kind":"mesh", "id":part.id, "point":points[i], "corner":i})
			draw_circle(points[i], 4.5, Color("#1b242b"), true, -1, true)
			draw_circle(points[i], 3.2, Color(ink, 0.55) if maker.moving else ink, true, -1, true)
		return


func _add_handle(kind: String, id: String, point: Vector2, color: Color) -> void:
	_handles.append({"kind": kind, "id": id, "point": point})
	draw_arc(point, 6.0, 0.0, TAU, 16, color, 2.0, true)

func _handle_at(point: Vector2) -> Dictionary:
	# 手前の軸が重なっても、選んだ画像パーツの軸をつかめる。
	var found := {}
	var distance := 11.0
	for handle: Dictionary in _handles:
		var candidate: float = point.distance_to(handle.point)
		if candidate < distance or (candidate == distance and handle.kind in ["corner", "mesh", "ik"]):
			distance = candidate
			found = handle
	return found

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15), 0.35, 5.0)
			queue_redraw()
			accept_event()
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			_drag = _handle_at(event.position)
			if _drag.is_empty():
				return
			_drag_offset = _drag.point - event.position
			maker.pause()
			if _drag.kind != "ik":
				maker.select_handle(_drag.kind, _drag.id, _drag.get("corner", -1))
				maker.begin_edit()
		elif not _drag.is_empty():
			if _drag.kind != "ik":
				maker.finish_drag()
			_drag = {}
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion:
		mouse_default_cursor_shape = CURSOR_MOVE if not _drag.is_empty() or not _handle_at(event.position).is_empty() else CURSOR_ARROW
		if not _drag.is_empty():
			var point: Vector2 = _view().affine_inverse() * (event.position + _drag_offset)
			if _drag.kind == "ik":
				maker.set_ik_target(point)
			else:
				maker.drag_handle(_drag.kind, _drag.id, point, _drag.get("corner", -1))
			accept_event()

# PNG 上で骨に重ねる画素を指定する。拡大率は支点や作品には書き込まない。
class PartAnchorPicture extends Control:
	signal anchor_picked(value: Vector2)

	var image: Texture2D
	var anchor := Vector2.ZERO
	var _dragging := false

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		resized.connect(queue_redraw)

	func image_rect() -> Rect2:
		var source := image.get_size()
		var available := (size - Vector2(42, 42)).max(Vector2.ONE)
		var extent := source * minf(available.x / source.x, available.y / source.y)
		return Rect2((size - extent) * 0.5, extent)

	func show_anchor(value: Vector2) -> void:
		anchor = value
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BACK)
		if image == null:
			return
		var rect := image_rect()
		draw_rect(rect.grow(1), GRID.lightened(0.3))
		draw_rect(rect, GRID)
		draw_texture_rect(image, rect, false)
		var position_in_image := rect.position + rect.size * anchor / image.get_size()
		var mark := position_in_image.clamp(Vector2(12, 12), size.max(Vector2(24, 24)) - Vector2(12, 12))
		for axis: Vector2 in [Vector2(11, 0), Vector2(0, 11)]:
			draw_line(mark - axis, mark + axis, BACK, 4.0)
			draw_line(mark - axis, mark + axis, GOLD, 2.0)
		if mark != position_in_image:
			draw_string(get_theme_default_font(), mark + Vector2(7, -9), "枠外", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)

	func _gui_input(event: InputEvent) -> void:
		if image == null:
			return
		var rect := image_rect()
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and rect.grow(1).has_point(event.position)
			if _dragging:
				_pick(rect, event.position)
		elif event is InputEventMouseMotion and _dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pick(rect, event.position)

	func _pick(rect: Rect2, point: Vector2) -> void:
		anchor_picked.emit((point - rect.position) * image.get_size() / rect.size)
		accept_event()


# 元画像の上で UV を直接編集する。姿勢の時間や画像の画素は変更しない。
class TopologyPicture extends Control:
	var editor
	var image: Texture2D
	var _dragging := false

	func _ready() -> void:
		focus_mode = Control.FOCUS_CLICK
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		resized.connect(queue_redraw)

	func image_rect() -> Rect2:
		var extent := image.get_size()
		var factor := minf((size.x - 38.0) / extent.x, (size.y - 48.0) / extent.y)
		extent *= maxf(0.0, factor)
		return Rect2((size - extent) * 0.5, extent)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BACK)
		if image == null or editor.topology.is_empty():
			return
		var rect := image_rect()
		_draw_image(rect)
		var points := vertex_points(rect)
		for i in editor.topology.triangles.size():
			var face: Array = editor.topology.triangles[i]
			var a := points[int(face[0])]
			var b := points[int(face[1])]
			var c := points[int(face[2])]
			if i == editor.face:
				if absf((b - a).cross(c - a)) > 0.01:
					draw_colored_polygon(PackedVector2Array([a, b, c]), Color(GOLD, 0.19))
				draw_polyline(PackedVector2Array([a, b, c, a]), GOLD, 2.0)
			else:
				draw_polyline(PackedVector2Array([a, b, c, a]), BONE, 1.0)
		for i in points.size():
			var chosen: bool = i == editor.vertex
			draw_circle(points[i], 7.0 if chosen else 5.0, BACK)
			draw_circle(points[i], 5.0 if chosen else 3.0, GOLD if chosen else BONE)
			draw_string(get_theme_default_font(), points[i] + Vector2(7, -6), str(i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD if chosen else Color.WHITE)

	func _draw_image(rect: Rect2, tint := Color.WHITE) -> void:
		const CHECK := 16.0
		for y in range(ceili(rect.size.y / CHECK)):
			for x in range(ceili(rect.size.x / CHECK)):
				var cell := Rect2(rect.position + Vector2(x, y) * CHECK, Vector2.ONE * CHECK)
				draw_rect(cell.intersection(rect), GRID if (x + y) % 2 == 0 else BACK.lightened(0.08))
		draw_texture_rect(image, rect, false, tint)

	func vertex_points(rect: Rect2) -> PackedVector2Array:
		var points := PackedVector2Array()
		for pin: Dictionary in editor.topology.vertices:
			points.append(rect.position + Vector2(pin.uv[0], pin.uv[1]) * rect.size)
		return points

	func _nearest_vertex(points: PackedVector2Array, at: Vector2) -> int:
		var nearest := -1
		var distance := 13.0
		for i in points.size():
			var gap := points[i].distance_to(at)
			if gap < distance:
				nearest = i
				distance = gap
		return nearest

	func _gui_input(event: InputEvent) -> void:
		if image == null:
			return
		var rect := image_rect()
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_dragging = false
				return
			if editor.placing and rect.grow(1.0).has_point(event.position):
				editor.append_vertex(_uv(rect, event.position))
				accept_event()
				return
			var nearest := _nearest_vertex(vertex_points(rect), event.position)
			if nearest >= 0:
				editor.select_vertex(nearest)
				_dragging = true
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			editor.move_vertex(_uv(rect, event.position))
			accept_event()

	func _uv(rect: Rect2, point: Vector2) -> Vector2:
		return ((point - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)

# 元画像の上に選んだ骨の影響を重ねる。位置や面は重みを塗っても変えない。
class WeightBrushPicture extends TopologyPicture:
	const LOW := Color("#4787ee")
	const HIGH := Color("#ffd065")
	var _previous := Vector2.ZERO
	var _cursor := Vector2.INF

	func _ready() -> void:
		super._ready()
		mouse_exited.connect(func():
			_cursor = Vector2.INF
			queue_redraw())

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BACK)
		if image == null or editor.topology.is_empty():
			return
		var rect := image_rect()
		_draw_image(rect, Color(0.4, 0.4, 0.4))
		var points := vertex_points(rect)
		var colors := PackedColorArray()
		for pin: Dictionary in editor.topology.vertices:
			colors.append(LOW.lerp(HIGH, Rig.pin_weight(pin, editor.bone)))
		for face: Array in editor.topology.triangles:
			var ids := Vector3i(int(face[0]), int(face[1]), int(face[2]))
			var a := points[ids.x]
			var b := points[ids.y]
			var c := points[ids.z]
			draw_polygon(PackedVector2Array([a, b, c]), PackedColorArray([
				Color(colors[ids.x], 0.68), Color(colors[ids.y], 0.68), Color(colors[ids.z], 0.68)]))
			draw_polyline(PackedVector2Array([a, b, c, a]), Color(0.65, 0.8, 0.9, 0.6), 1.0)
		for i in points.size():
			draw_circle(points[i], 7.0 if i == editor.vertex else 5.0, BACK)
			draw_circle(points[i], 5.0 if i == editor.vertex else 3.5, colors[i])
		if _cursor.is_finite() and editor.brush_mode != 2:
			var radius: float = editor.radius_px(rect)
			draw_arc(_cursor, radius, 0.0, TAU, 44, Color.WHITE, 1.0, true)
			if editor.symmetry.button_pressed:
				var opposite := Vector2(2.0 * rect.get_center().x - _cursor.x, _cursor.y)
				draw_arc(opposite, radius, 0.0, TAU, 44, BONE, 1.0, true)

	func _gui_input(event: InputEvent) -> void:
		if image == null:
			return
		var rect := image_rect()
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				if _dragging:
					_dragging = false
					editor.end_stroke()
					accept_event()
				return
			if not rect.grow(12.0).has_point(event.position):
				return
			var points := vertex_points(rect)
			var near := _nearest_vertex(points, event.position)
			if near >= 0:
				editor.select_vertex(near)
			if editor.brush_mode != 2:
				_dragging = true
				_previous = event.position
				_cursor = event.position
				editor.begin_stroke()
				editor.paint(_previous, _previous, rect, points)
			accept_event()
		elif event is InputEventMouseMotion:
			_cursor = event.position
			if _dragging:
				editor.paint(_previous, event.position, rect, vertex_points(rect))
				_previous = event.position
				accept_event()
			queue_redraw()
