# obj.setanchor の点を下見に重ね、ドラッグで動かして script_values に保存する（#2673 段階5f）。
# 出すのは、選んでいる帯に付けたスクリプト制御の点（pose["script_anchors"] の band が ""）だけ。
# 点の当たりの外は入力を受けないので、下の操作枠（移動・拡大・回転）はそのまま使える。
# 書き込みは右パネルの欄と同じ入口（上限・施錠の守り）を通し、ドラッグ1回を履歴1件にまとめる。
extends Control

const ScriptSettings := preload("cutscene_script_settings_rows.gd")
const Header := preload("cutscene_script_header.gd")
const ObjectGeometry := preload("cutscene_object_geometry.gd")
const ObjectGuide := preload("cutscene_object_guide.gd")
const Canvas := preload("cutscene_canvas.gd")
const TITLE := "スクリプト制御"
# 画面の px。
const HIT_RADIUS := 8.0
const DRAW_RADIUS := 5.0
const SMALL_HIT_RADIUS := 5.0
const SMALL_DRAW_RADIUS := 3.0
const SNAP_RADIUS := 8.0
const DRAG_THRESHOLD := 3.0

var board: Control
# 表示中の点の組。1件は pose["script_anchors"] の記録に、screen_points（画面の位置）・center・basis を足したもの。
var records: Array[Dictionary] = []
var _track_id := ""
var _drag := {}


static func attach(editor: Control, stage: Control) -> Control:
	var guide: Control = new()
	guide.name = &"StoryScriptAnchorGuide"
	guide.board = editor
	guide.mouse_filter = Control.MOUSE_FILTER_PASS
	guide.clip_contents = true
	guide.hide()
	stage.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return guide


# 操作枠の出し入れと同じ時に呼ぶ。
func sync(track: Dictionary) -> void:
	var id := str(track.get("id", ""))
	if not _drag.is_empty() and (id != _track_id or not _allowed(track)):
		finish_gesture()
	var found: Array[Dictionary] = []
	if _allowed(track):
		found = _collect(track)
	# ドラッグ中に物が一時的に見えなくなっても、入力は持ったままにする。
	if found.is_empty() and not _drag.is_empty():
		return
	records = found
	_track_id = id
	visible = not records.is_empty()
	queue_redraw()


func _allowed(track: Dictionary) -> bool:
	return not track.is_empty() and not board.shot.is_empty() and not board._playing \
		and board._object_guide_mode.button_pressed and not board._camera_guide.visible \
		and board._can_edit_target(track) and not board._anchor_locks.has(track.get("id")) \
		and not board._preview_hidden_ids.has(track.get("id"))


func _collect(track: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var canvas: Canvas = board._canvas
	var anchors: Array = []
	for group: String in ["backgrounds", "portraits", "texts", "message_windows"]:
		for frame: Dictionary in canvas._pose.get(group, []):
			if frame.get("id") == track.id and not frame.has("trail_key"):
				anchors = frame.pose.get("script_anchors", [])
	anchors = anchors.filter(func(anchor: Dictionary) -> bool: return str(anchor.get("band", "")).is_empty())
	if anchors.is_empty():
		return found
	# 操作枠が作れない種類の物には点を出さない。
	var item := {}
	for one: Dictionary in ObjectGeometry.items(canvas, board.shot, false):
		if one.id == track.id:
			item = one
	if item.is_empty() or not item.has("local_basis"):
		return found
	var view := canvas._stage_view()
	var basis: Transform2D = item.local_basis
	var pivot: Vector2 = item.pivot
	var shift := Vector2(float(item.get("center_x", 0.0)), float(item.get("center_y", 0.0)))
	for anchor: Dictionary in anchors:
		var record := anchor.duplicate()
		var screen := bool(record.screen)
		var matrix := Transform2D(view.x, view.y, Vector2.ZERO) if screen else basis
		# 物の座標の原点（中心座標の分は pivot からずれる）と、点を置く基準。
		var center: Vector2 = view * (Canvas.FRAME * 0.5) if screen else pivot - basis * shift
		var offset: Array = record.offset
		var moved := Vector2.ZERO if offset.size() < 2 else Vector2(offset[0], offset[1])
		var points: Array = record.points
		var stride := maxi(2, int(record.stride))
		var placed := PackedVector2Array()
		for i in floori(float(points.size()) / stride):
			placed.append(center + matrix * (Vector2(points[i * stride], points[i * stride + 1]) + moved))
		record["screen_points"] = placed
		record["center"] = center
		record["matrix"] = matrix
		found.append(record)
	return found


func _pixel_scale() -> float:
	return maxf(0.01, get_viewport().get_final_transform().x.length())


# つかめる点。重なる時は番号の小さい方。直接渡された表（fixed）は動かせない。
func _point_at(at: Vector2) -> Dictionary:
	for r in records.size():
		var record := records[r]
		if record.source == "fixed":
			continue
		var radius := (SMALL_HIT_RADIUS if record.small else HIT_RADIUS) / _pixel_scale()
		var placed: PackedVector2Array = record.screen_points
		for i in placed.size():
			if at.distance_to(placed[i]) <= radius:
				return {"record": r, "point": i}
	return {}


func _has_point(at: Vector2) -> bool:
	return not _drag.is_empty() or not _point_at(at).is_empty()


func _get_cursor_shape(_at: Vector2) -> CursorShape:
	return CURSOR_MOVE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		else:
			if not _drag.is_empty():
				_drag_to(event.position)
			finish_gesture()
		accept_event()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		_drag_to(event.position)
		accept_event()


func _press(at: Vector2) -> void:
	var hit := _point_at(at)
	if hit.is_empty():
		return
	var record: Dictionary = records[hit.record]
	var matrix: Transform2D = record.matrix
	if is_zero_approx(matrix.determinant()):
		return
	# 吸い付き先も押した瞬間の位置で覚える（書き込みと同じ基準。点で物が動く文でもずれない）。
	_drag = {"record": record.duplicate(true), "point": int(hit.point), "start": at, "editing": false,
		"records": records.duplicate(true)}


func _drag_to(at: Vector2) -> void:
	var record: Dictionary = _drag.record
	var delta: Vector2 = at - _drag.start
	if not _drag.editing:
		if delta.length() < DRAG_THRESHOLD / _pixel_scale():
			return
		_drag.editing = true
		board._begin_edit_group()
	var index: int = _drag.point
	var placed: PackedVector2Array = record.screen_points
	var target := placed[index] + delta
	if record.snap:
		target = _snapped(target, record, index, _drag.records)
	var stride := maxi(2, int(record.stride))
	var old := Vector2(record.points[index * stride], record.points[index * stride + 1])
	var matrix: Transform2D = record.matrix
	var next := old + matrix.affine_inverse() * (target - placed[index])
	_write(record, index, next)


# target の付いた点の近くでは、その位置に吸い付く。
func _snapped(at: Vector2, record: Dictionary, index: int, pressed: Array) -> Vector2:
	var best := SNAP_RADIUS / _pixel_scale()
	var result := at
	for other: Dictionary in pressed:
		if not other.target:
			continue
		var same: bool = other.order == record.order and other.name == record.name
		var placed: PackedVector2Array = other.screen_points
		for i in placed.size():
			if same and i == index:
				continue
			if at.distance_to(placed[i]) <= best:
				best = at.distance_to(placed[i])
				result = placed[i]
	return result


# 記録の order 番目（有効なスクリプト制御を上から数える）の効果と、その配列の添字。
func _effect_of(order: int) -> Array:
	var effects: Array = board._current().get("attached_effects", [])
	var count := 0
	for i in effects.size():
		var effect: Variant = effects[i]
		if effect is Dictionary and str(effect.get("filter_name")) == TITLE \
				and typeof(effect.get("enabled")) == TYPE_BOOL and effect.enabled:
			if count == order:
				return [effect, i]
			count += 1
	return []


static func _number(value: float) -> float:
	var rounded := snappedf(value, 0.01)
	return 0.0 if rounded == 0.0 else rounded


func _write(record: Dictionary, index: int, next: Vector2) -> void:
	if str(board._current().get("id", "")) != _track_id:
		return
	var found := _effect_of(int(record.order))
	if found.is_empty():
		return
	var item: Dictionary = found[0]
	var ctx := {"board": board, "item": item, "block": str(record.block), "box": null}
	var keys: Array = record.keys
	if record.source == "sliders":
		var saved: Variant = item.get("script_values")
		var selected := ""
		if saved is Dictionary and saved.get("@") is String:
			selected = saved.get("@")
		var parsed := Header.parse(str(item.filter_options.get("スクリプト", "")), selected)
		for axis in mini(2, keys.size()):
			for entry: Dictionary in parsed.items:
				if str(entry.type) != "track" or str(entry.name) != str(keys[axis]):
					continue
				var value := clampf(snappedf(next[axis], float(entry.step)), float(entry.min), float(entry.max))
				ScriptSettings._write(ctx, str(keys[axis]), value)
		return
	if keys.is_empty():
		return
	var points: Array = record.points.duplicate()
	var stride := maxi(2, int(record.stride))
	points[index * stride] = next.x
	points[index * stride + 1] = next.y
	var parts := PackedStringArray()
	for value: float in points:
		parts.append(str(_number(value)))
	ScriptSettings._write(ctx, str(keys[0]), "{%s}" % ",".join(parts))


func finish_gesture() -> void:
	if _drag.is_empty():
		return
	var edited: bool = _drag.editing
	var order: int = _drag.record.order
	_drag.clear()
	if not edited:
		return
	board._finish_edit_group()
	_refresh_panel(order)


# 右パネルの欄を、保存した値に合わせて作り直す。
func _refresh_panel(order: int) -> void:
	var found := _effect_of(order)
	if found.is_empty():
		return
	var group := "attached_%d" % int(found[1])
	var box := board._fields.find_child("StoryScriptSettings_" + group, true, false) as VBoxContainer
	if box == null:
		return
	box.remove_meta(&"signature")
	ScriptSettings.update(box, board, found[0], group)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		finish_gesture()


func _draw() -> void:
	var line := 1.0 / _pixel_scale()
	for record in records:
		var color: Color = ObjectGuide.ANCHOR if record.color == null else record.color
		var placed: PackedVector2Array = record.screen_points
		_draw_lines(record, placed, color, line)
		var radius := (SMALL_DRAW_RADIUS if record.small else DRAW_RADIUS) * line
		for point in placed:
			draw_circle(point, radius + line, ObjectGuide.ANCHOR_EDGE)
			draw_circle(point, radius, color)


func _draw_lines(record: Dictionary, placed: PackedVector2Array, color: Color, line: float) -> void:
	var mesh: Array = record.mesh
	if mesh.size() == 2:
		var across: int = mesh[0]
		for i in placed.size():
			if (i + 1) % across != 0 and i + 1 < placed.size():
				draw_line(placed[i], placed[i + 1], color, line)
			if i + across < placed.size():
				draw_line(placed[i], placed[i + across], color, line)
	var kind := str(record.line)
	if kind == "star" or kind == "arm":
		for point in placed:
			draw_line(record.center, point, color, line)
	elif kind == "line" or kind == "loop":
		var half := ceili(placed.size() * 0.5)
		var parts: Array[PackedVector2Array] = [placed]
		if record.inout:
			parts = [placed.slice(0, half), placed.slice(half)]
		for part in parts:
			if part.size() < 2:
				continue
			var drawn := part.duplicate()
			if kind == "loop":
				drawn.append(part[0])
			draw_polyline(drawn, color, line)
