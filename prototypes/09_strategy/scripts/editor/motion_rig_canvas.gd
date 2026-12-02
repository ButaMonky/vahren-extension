# 骨・画像パーツ・槍の軌跡を同じ座標に描く。軸と槍の始点・終点はドラッグで編集する。
extends Control

const BACK := Color("#151c25")
const GRID := Color("#242f3d")
const BONE := Color("#78d9dc")
const GOLD := Color("#f7c87b")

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

	var pose: Dictionary = maker.current_pose()
	var bones: Dictionary = pose.get("bones", {})
	_handles.clear()
	for part: Dictionary in pose.get("parts", []):
		var path: String = part.image
		if not _textures.has(path):
			_textures[path] = maker.part_texture(path)
		var texture: Texture2D = _textures[path]
		var basis: Transform2D = view * part.transform
		if texture != null:
			draw_set_transform_matrix(basis)
			draw_texture(texture, -part.pivot)
			if not maker.moving and part.id == maker.part_id:
				draw_rect(Rect2(-part.pivot, texture.get_size()), GOLD, false, 0.3)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		if not maker.moving and not maker.part_id.is_empty() and part.id == maker.part_id:
			_add_handle("part", part.id, basis.origin, GOLD)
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
	var hint := "動きの下見   ·   ホイールで拡大" if maker.moving else "骨の組み立て   ·   軸をドラッグ   ·   ホイールで拡大"
	draw_string(get_theme_default_font(), Vector2(16, 26), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#a1afc1"))
	draw_string(get_theme_default_font(), view.origin + Vector2(10, 19), "足元 (0, 0)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a1afc1"))

func _add_handle(kind: String, id: String, point: Vector2, color: Color) -> void:
	_handles.append({"kind": kind, "id": id, "point": point})
	draw_arc(point, 6.0, 0.0, TAU, 16, color, 2.0, true)

func _handle_at(point: Vector2) -> Dictionary:
	# 手前の軸が重なっても、選んだ画像パーツの軸をつかめる。
	var found := {}
	var distance := 11.0
	for handle: Dictionary in _handles:
		var candidate: float = point.distance_to(handle.point)
		if candidate < distance:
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
			maker.select_handle(_drag.kind, _drag.id)
			maker.begin_edit()
		elif not _drag.is_empty():
			maker.finish_drag()
			_drag = {}
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion:
		mouse_default_cursor_shape = CURSOR_MOVE if not _drag.is_empty() or not _handle_at(event.position).is_empty() else CURSOR_ARROW
		if not _drag.is_empty():
			maker.drag_handle(_drag.kind, _drag.id, _view().affine_inverse() * (event.position + _drag_offset))
			accept_event()
