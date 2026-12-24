# 演出の下見で、描画された物の選択と変形の入力を受け持つ。
# 編集の値だけを送るので、キー・保存・履歴は演出エディターが扱う。
# つかみ方は AviUtl2 2.1.21a のプレビュー編集に合わせる（#1563 O3・O4・O9）。
#   本体のドラッグ＝移動、頂点のアンカー＝拡大、本体の Alt＋ドラッグ＝拡大、
#   頂点の Alt＋ドラッグ＝Z軸回転、本体の Ctrl＋Alt＋ドラッグ＝中心座標、
#   中央の回転アンカー＝X/Y軸回転（Alt で Z軸回転）、Alt＋ダブルクリック＝正面に向ける、
#   Shift＋ドラッグ＝吸着。囲んで選ぶ・重なりを奥へ選ぶ・端への吸着はこの作品で足した便利な所。
#   移動の見た目と操作は 2.1.21a の画面に合わせる：区間の開始（緑）・終了（赤）・ほかの中間点（灰）の
#   破線の枠、頂点の中空の丸、太さ2pxの軌跡と点。枠のドラッグでその中間点の X・Y を動かす。
#   本体のドラッグはすべての中間点の X・Y に同じ量を足す（実機で確認、PR #2537 のコメント）。
#   Ctrl を押して枠をつかむと本体をつかむ。重なった本体どうしは中心が近い物を先につかむ（解析、PR #2539）。
extends Control

const CommonOps := preload("cutscene_common_ops.gd")
const ObjectGeometry := preload("cutscene_object_geometry.gd")
const OVERLAP_PICK_HINT := "重なった絵は、同じ場所をもう一度クリックすると、奥の絵を順に選べます。"
const ALT_TAKEN_HINT := "Altを使う操作は『Altキー+左クリックで右クリック操作』がオフのときに使えます。"

signal selection_changed(ids: PackedStringArray, primary: String)
signal edit_started
signal values_changed(changes: Array[Dictionary])
signal edit_finished
signal section_pinned

# 色と大きさは AviUtl2 の style.conf の既定値。どこにどの色を使うかは推定（報告書参照）。
const ANCHOR := Color("c0c0c0")
const ANCHOR_LINE := Color("ffffff80")
const ANCHOR_IN := Color("a0ffa0")
const ANCHOR_OUT := Color("ffa0a0")
const ANCHOR_HOVER := Color("ffffff80")
const ANCHOR_SELECT := Color("c8c8c8")
const ANCHOR_EDGE := Color("00000080")
const CENTER_GROUP := Color("60c060")
const HANDLE_X := Color("f05050")
const HANDLE_Y := Color("208020")
const HANDLE_Z := Color("5050f0")
const HANDLE_X_HOVER := Color("ffa0a0")
const HANDLE_Y_HOVER := Color("70b070")
const HANDLE_Z_HOVER := Color("a0a0ff")
const ANCHOR_POINT_SIZE := 8.0
# AviUtl2 2.1.21a の画面（等倍表示）から測った大きさ。頂点は直径13pxほどの中空円、
# 軌跡は太さ2pxの線と直径6pxほどの点、区間の枠は4px刻みほどの破線。
const CORNER_RADIUS := 6.5
const PATH_LINE_WIDTH := 2.0
const PATH_DOT_RADIUS := 3.0
const DASH_LENGTH := 3.7
# 枠を選ぶとき、同じ値とみなす幅。
const PICK_TIE := 0.001
# 選んだ物の今の位置の枠の実線。AviUtl2 は style.conf の AnchorSelect（明るい灰）で描く。
const STILL_LINE := ANCHOR_SELECT
# 物の本体の印の番号。区間の枠（中間点の番号）より必ず大きい。
const BODY_PICK_INDEX := 100000000
# 単独テキストの通常輪と円盤の当たりは、頂点や複数選択の寸法と共有しない。
const SIMPLE_ROTATION_DRAW_RADIUS := 16.0
const SIMPLE_ROTATION_HIT_RADIUS := 16.0
const SIMPLE_ROTATION_AXIS_RADIUS := 60.0
const SIMPLE_ROTATION_AXIS_SEGMENTS := 32
const SIMPLE_ROTATION_AXIS_WIDTH := 6.0
# 回転アンカーを1px（画面）動かしたときの角度と、Shift で吸着する角度（どちらも推定）。
const TILT_DEGREES_PER_PIXEL := 0.5
const SNAP_DEGREES := 15.0

var items: Array[Dictionary] = []
var preview_time := -1.0
var selected := PackedStringArray()
var snap_enabled := true
# 表示の入切。既定は AviUtl2 の system.conf の既定値。右クリックの項目は別の担当（O5）。
var show_rotation := true # 回転アンカーの表示（既定 表示）
var show_center := true # DisplayObjectCenterPoint＝1：オブジェクトの中心点を表示
var show_move_points := true # DisplayObjectMovePoint＝1：オブジェクトの移動軌跡に点を表示
var section_anchor_at_center := false # 区間のアンカー表示をオブジェクトの中心位置にする（既定は不明）
var _stage := Rect2()
var _primary := ""
var _drag := {}
var _hover := {}
var _hover_viewport_point := Vector2.ZERO
var _hover_viewport_id := 0
var _last_click := Vector2.INF
var _snap_lines := Vector2.INF
var _images := {}
# つかんだ区間の枠。AviUtl2 の実機では、枠を離すと設定欄と枠の色がつかんだ中間点からの区間に切り替わる。
# 再生位置が変わるか選択が変わるまで有効（id・time は曲線の基準点からの秒・playhead は押したときの時刻）。
var section_pin := {}


func present(geometry: Array[Dictionary], ids: PackedStringArray, primary: String, stage: Rect2) -> void:
	items = geometry
	if ids != selected:
		section_pin = {}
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


func _center(quad: PackedVector2Array) -> Vector2:
	return (quad[0] + quad[2]) * 0.5


# 中心座標の点（拡大・回転の支点）。標準描画の無い物は枠の中央。
func _pivot(item: Dictionary) -> Vector2:
	return item.get("pivot", _center(item.quad))


func _pixel_scale() -> float:
	return maxf(0.01, get_viewport().get_final_transform().x.length())


func _item(id: String) -> Dictionary:
	for item in items:
		if item.id == id:
			return item
	return {}


# マウスと試験は同じアンカーを使う。scale は右下の頂点、rotate は中央の回転アンカー。
func handle_points(id: String) -> Dictionary:
	var item := _item(id)
	if item.is_empty() or not selected.has(id):
		return {}
	var points := {"center": _pivot(item)}
	if item.has("scale"):
		points["scale"] = item.quad[2]
		points["vertices"] = item.quad
	if show_rotation and item.has("rotation_x"):
		points["rotate"] = _pivot(item)
	return points


# 回転の輪は、描画もつかめる範囲も同じ半径にする。
func _rotation_radius() -> float:
	return ANCHOR_POINT_SIZE / _pixel_scale()


func _uses_simple_rotation(item: Dictionary, single: bool) -> bool:
	return single and selected.size() == 1 and bool(item.get("xyz_simple_rotation", false))


func _rotation_hit_radius(item: Dictionary, single: bool) -> float:
	return SIMPLE_ROTATION_HIT_RADIUS / _pixel_scale() if _uses_simple_rotation(item, single) else _rotation_radius()


# 選んだ物のアンカーのうち、押した所にいちばん近いもの。手前の物を先に見る。
func _anchor_at(point: Vector2) -> Dictionary:
	if selected.size() >= 100:
		return _anchor_at_many(point)
	var best := {}
	var vertex_limit := (ANCHOR_POINT_SIZE * 0.5 + 3.0) / _pixel_scale()
	var limit := INF
	var group := _group()
	for i in range(group.size() - 1, -1, -1):
		var item := group[i]
		var points := handle_points(item.id)
		var quad: PackedVector2Array = points.get("vertices", PackedVector2Array())
		for corner in quad.size():
			var distance := point.distance_to(quad[corner])
			if distance <= minf(limit, vertex_limit):
				limit = distance
				best = {"id": item.id, "part": "vertex", "index": corner}
		if points.has("rotate"):
			var distance := point.distance_to(points.rotate)
			if distance <= minf(limit, _rotation_hit_radius(item, group.size() == 1)):
				limit = distance
				best = {"id": item.id, "part": "rotate"}
	return best


# たくさん選んだときだけ、現在の入力向けに順序付き候補と最初の形状を集める。
func _anchor_at_many(point: Vector2) -> Dictionary:
	var selected_ids := {}
	for id in selected:
		selected_ids[id] = true
	var first_geometry := {}
	var group: Array[Dictionary] = []
	for item in items:
		var id: String = item.id
		if not selected_ids.has(id):
			continue
		group.append(item)
		# 同じIDがあれば _item と同じ、最初に描画一覧に現れた形状。
		if not first_geometry.has(id):
			first_geometry[id] = item

	var best := {}
	var vertex_limit := (ANCHOR_POINT_SIZE * 0.5 + 3.0) / _pixel_scale()
	var limit := INF
	for i in range(group.size() - 1, -1, -1):
		var item := group[i]
		var geometry: Dictionary = first_geometry[item.id]
		if geometry.has("scale"):
			var quad: PackedVector2Array = geometry.quad
			for corner in quad.size():
				var distance := point.distance_to(quad[corner])
				if distance <= minf(limit, vertex_limit):
					limit = distance
					best = {"id": item.id, "part": "vertex", "index": corner}
		if show_rotation and geometry.has("rotation_x"):
			var distance := point.distance_to(_pivot(geometry))
			if distance <= minf(limit, _rotation_hit_radius(item, group.size() == 1)):
				limit = distance
				best = {"id": item.id, "part": "rotate"}
	return best


func _get_cursor_shape(point: Vector2) -> CursorShape:
	if _drag.get("editing", false):
		return CURSOR_DRAG
	var anchor := _anchor_at(point)
	if anchor.get("part") == "vertex":
		return CURSOR_FDIAGSIZE if int(anchor.index) % 2 == 0 else CURSOR_BDIAGSIZE
	if anchor.get("part") == "rotate":
		return CURSOR_CROSS
	return CURSOR_MOVE if not hit_test(point).is_empty() or not _section_at(point).is_empty() else CURSOR_ARROW


func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	tooltip_text = "ドラッグで移動（軌跡ごと平行に動かす）。区間の枠（緑・赤・灰の破線）のドラッグでその中間点の位置。Ctrl＋枠のドラッグで軌跡ごと移動。頂点で拡大。Alt＋ドラッグで拡大、頂点の Alt＋ドラッグでZ軸回転、" \
		+ "Ctrl＋Alt＋ドラッグで中心座標。中央の回転アンカーで縦横の軸回転（Altで奥行きの軸）、" \
		+ "Alt＋ダブルクリックで正面に向ける。Shift＋ドラッグで吸着。矢印で1px、Shift＋矢印で10px。" \
		+ "\n" + OVERLAP_PICK_HINT


# 回転輪を指したときは、そこで使える操作を案内する。
# Alt＋左クリックを右クリックにする設定の間は、どの場所でも Alt の操作を案内しない。
func _get_tooltip(at: Vector2) -> String:
	if not is_visible_in_tree():
		return tooltip_text
	var alt_taken := CommonOps.enabled(CommonOps.ALT)
	if _anchor_at(at).get("part") == "rotate":
		if alt_taken:
			return "ドラッグ : 縦横軸回転\n" + ALT_TAKEN_HINT
		return "ドラッグ : 縦横軸回転\nAlt+ドラッグ : 奥行き軸回転\nAlt+ダブルクリック : 正面に向ける"
	if alt_taken:
		return "ドラッグで移動（軌跡ごと平行に動かす）。区間の枠（緑・赤・灰の破線）のドラッグでその中間点の位置。Ctrl＋枠のドラッグで軌跡ごと移動。頂点で拡大。" \
			+ "中央の回転アンカーで縦横の軸回転。Shift＋ドラッグで吸着。矢印で1px、Shift＋矢印で10px。" \
			+ "\n" + ALT_TAKEN_HINT + "\n" + OVERLAP_PICK_HINT
	return tooltip_text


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
	elif event is InputEventMouseMotion:
		var anchor := _anchor_at(event.position)
		# 同じ帯でもシークで消えた輪に戻った場合は、再び描画する。
		var reentered: bool = anchor == _hover and anchor.get("part") == "rotate" \
			and not _rotation_is_highlighted(anchor.id)
		_hover_viewport_point = get_global_transform_with_canvas() * event.position
		_hover_viewport_id = get_viewport().get_instance_id()
		if anchor.is_empty():
			anchor = _outline_hover(event.position)
		_set_hover(anchor)
		if reentered:
			queue_redraw()
	elif event is InputEventKey and event.pressed and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		_key(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover_viewport_id = 0
		_set_hover({})


func _set_hover(anchor: Dictionary) -> void:
	if anchor != _hover:
		_hover = anchor
		queue_redraw()


func _press(event: InputEventMouseButton) -> void:
	if event.double_click and event.alt_pressed and _face_front(event.position):
		return
	var anchor := _anchor_at(event.position)
	var target := {}
	if not anchor.is_empty():
		target = _item(anchor.id)
		if anchor.part == "vertex":
			_drag = {"mode": "spin" if event.alt_pressed else "scale", "anchor": anchor}
		else:
			_drag = {"mode": "turn" if event.alt_pressed else "tilt", "anchor": anchor}
	else:
		var hits := _bodies_by_pick(event.position)
		var box := _box_at(event.position, hits)
		if not box.is_empty() and event.ctrl_pressed and not event.alt_pressed:
			# AviUtl2 の解析（PR #2539）：Ctrl を押して区間の枠をつかむと、その物の本体をつかんだ扱いになる。
			_drag = {"mode": "move", "click_id": box.id, "box": box}
			target = _item(box.id)
		elif not box.is_empty():
			# 区間の枠（AviUtl2 の緑・赤・白の破線）をつかむと、その中間点の X・Y を動かす。
			_drag = {"mode": "section", "box": box}
			target = _item(box.id)
		elif hits.is_empty():
			_drag = {"mode": "marquee", "add": event.ctrl_pressed, "cursor": event.position}
		else:
			var closest := hits[0]
			if event.ctrl_pressed and not event.alt_pressed:
				var ids := selected.duplicate()
				var found := ids.find(closest)
				if found >= 0:
					ids.remove_at(found)
				else:
					ids.append(closest)
				selection_changed.emit(ids, ids[-1] if not ids.is_empty() else "")
				return
			# 同じ所の短い再クリックで奥の物を選ぶ。Alt は AviUtl2 の拡大・中心の操作に使うので順送りしない。
			var cycle := not event.alt_pressed and _last_click.distance_to(event.position) <= 4.0 / _pixel_scale()
			# 順送りは選択に左右されない順にする（選択中を優先すると、同じ位置の3枚目に届かない）。
			var ring := _bodies_by_pick(event.position, false)
			var click_id := ring[(ring.find(_primary) + 1) % ring.size()] if cycle else closest
			# AviUtl2 と同じく、つかむ順の先頭（中心が押した所に近い物）をつかむ。選んでいれば選んだ物がいっしょに動く。
			var grabbed := closest
			if not selected.has(grabbed):
				selection_changed.emit(PackedStringArray([closest]), closest)
			var mode := "move"
			if event.alt_pressed:
				mode = "center" if event.ctrl_pressed else "scale"
			_drag = {"mode": mode, "click_id": click_id}
			target = _item(grabbed)
	var group := _group()
	if _drag.mode != "marquee":
		if group.is_empty() or target.is_empty() or not selected.has(target.id):
			_drag.clear()
			return
	_drag["start"] = event.position
	_drag["group"] = group
	_drag["target"] = target
	_drag["editing"] = false
	if _drag.mode == "move":
		_drag["preview_time"] = preview_time
	queue_redraw()


# Alt＋ダブルクリック：選んだ物の X/Y/Z軸回転を 0 にして正面に向ける。一度の編集として履歴に積む。
func _face_front(point: Vector2) -> bool:
	var anchor := _anchor_at(point)
	var on_selected := not anchor.is_empty()
	if not on_selected:
		for id in hit_test(point):
			on_selected = on_selected or selected.has(id)
	if not on_selected:
		return false
	face_front_selected()
	return true


# 選択中の物の X・Y・Z 軸回転を0にする。Alt＋ダブルクリックと「メディアを正面に向ける」が使う。
func face_front_selected() -> bool:
	var changes: Array[Dictionary] = []
	for item in _group():
		var values := {}
		for prop: String in ["rotation_x", "rotation_y", "rotation"]:
			if item.has(prop):
				values[prop] = 0.0
		if not values.is_empty():
			# 正面に向けるのは決まった値なので、区間の値に動かした量を足さず、そのまま書く。
			changes.append({"id": item.id, "values": values, "absolute": true})
	_drag.clear()
	if changes.is_empty():
		return false
	edit_started.emit()
	values_changed.emit(changes)
	edit_finished.emit()
	return true


# 「メディアを画面にフィット」：選択中の物の拡大率を、絵の縦横比を保ったまま画面の枠に収まる値にする。
# 枠の辺の長さ（回転していても辺に沿って測る）と画面の枠を同じ画面座標で比べるので、Z の遠近も含めて収まる。
# 位置と回転は変えない。拡大率を持たない物（骨組みの立ち絵など）は対象外。
func fit_selected() -> bool:
	var changes: Array[Dictionary] = []
	for item in _group():
		if not item.has("scale") or not _stage.has_area():
			continue
		var quad: PackedVector2Array = item.quad
		var width := quad[0].distance_to(quad[1])
		var height := quad[0].distance_to(quad[3])
		if width <= 0.0 or height <= 0.0:
			continue
		var ratio := minf(_stage.size.x / width, _stage.size.y / height)
		changes.append({"id": item.id, "values": {"scale": float(item.scale) * ratio}, "absolute": true})
	_drag.clear()
	if changes.is_empty():
		return false
	edit_started.emit()
	values_changed.emit(changes)
	edit_finished.emit()
	return true


# メニューから実行できるか。拡大率または回転を持つ選択中の物があるとき。
func can_edit_selected(prop: String) -> bool:
	for item in _group():
		if item.has(prop):
			return true
	return false


# 画面の移動量を、物の作品の座標の移動量へ直す（Z で縮んだ分も戻す）。
func _to_stage(item: Dictionary, delta: Vector2) -> Vector2:
	var world: Transform2D = item.world
	var basis := Transform2D(world.x, world.y, Vector2.ZERO)
	if is_zero_approx(basis.determinant()):
		return Vector2.ZERO
	return basis.affine_inverse() * delta / float(item.get("depth", 1.0))


func _snapped_degrees(original: float, change: float, snap: bool) -> float:
	return snappedf(original + change, SNAP_DEGREES) - original if snap else change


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
	var target: Dictionary = _drag.target
	var snap: bool = event.shift_pressed
	var screen := delta * _pixel_scale()
	_snap_lines = Vector2.INF
	match String(_drag.mode):
		"move":
			# AviUtl2 2.1.21a の実機：区間の途中でも、すべての中間点の X・Y に同じ量を足して
			# 軌跡ごと平行に動かす（今の位置はマウスに付いて動く）。
			if snap_enabled or snap:
				delta = _snap_move(group, delta)
			for item in group:
				var position: Vector2 = item.position + _to_stage(item, delta)
				changes.append({"id": item.id, "values": {"x": position.x, "y": position.y}, "translate": true})
		"section":
			var box: Dictionary = _drag.box
			if snap_enabled or snap:
				delta = _snap_move([{"quad": box.quad}], delta)
			var shift := _to_stage(target, delta)
			changes.append({"id": target.id, "section_time": float(box.time), "shift": {"x": shift.x, "y": shift.y}})
		"center":
			# 物の見た目をマウスに付いて動かし、変わるのは中心X・中心Yだけ（位置の X・Y はそのまま）。
			if snap_enabled or snap:
				delta = _snap_move(group, delta)
			for item in group:
				var basis: Transform2D = item.get("local_basis", Transform2D())
				if not item.has("center_x") or is_zero_approx(basis.determinant()):
					continue
				var center := Vector2(item.center_x, item.center_y) - basis.affine_inverse() * delta
				changes.append({"id": item.id, "values": {"center_x": center.x, "center_y": center.y}})
		"scale":
			var pivot := _pivot(target)
			var old := from - pivot
			var next := event.position - pivot
			var ratio := 1.0
			if old.length() * _pixel_scale() < ANCHOR_POINT_SIZE:
				# 支点のすぐそばをつかんだときは、右・上へ引くと大きくする。
				ratio = maxf(0.01, 1.0 + (screen.x - screen.y) / 100.0)
			else:
				ratio = clampf(next.dot(old) / old.length_squared(), 0.01, 100.0)
			for item in group:
				if not item.has("scale"):
					continue
				var current := float(item.scale)
				var scale := minf(current * ratio, maxf(10000.0, current))
				var values := {"scale": scale}
				var shift: Vector2 = item.get("scale_shift", Vector2.ZERO)
				if shift != Vector2.ZERO:
					var position: Vector2 = item.position - shift * (scale - current)
					values["x"] = position.x
					values["y"] = position.y
				changes.append({"id": item.id, "values": values})
		"spin", "turn":
			var angle := 0.0
			if _drag.mode == "spin":
				angle = rad_to_deg((from - _pivot(target)).angle_to(event.position - _pivot(target)))
			else:
				angle = screen.x * TILT_DEGREES_PER_PIXEL
			angle = _snapped_degrees(float(target.get("rotation", 0.0)), angle, snap)
			for item in group:
				if item.has("rotation"):
					changes.append({"id": item.id, "values": {"rotation": float(item.rotation) + angle}, "snap": snap})
		"tilt":
			# 横へ引くと縦の軸（Y軸）、縦へ引くと横の軸（X軸）で回す。向きは実機で未確認。
			var turn_y := _snapped_degrees(float(target.get("rotation_y", 0.0)), screen.x * TILT_DEGREES_PER_PIXEL, snap)
			var turn_x := _snapped_degrees(float(target.get("rotation_x", 0.0)), screen.y * TILT_DEGREES_PER_PIXEL, snap)
			for item in group:
				if item.has("rotation_x"):
					changes.append({"id": item.id, "values": {"rotation_x": float(item.rotation_x) + turn_x,
						"rotation_y": float(item.rotation_y) + turn_y}, "snap": snap})
	values_changed.emit(changes)
	queue_redraw()


func _axis_points(bounds: Rect2, axis: int) -> Array[float]:
	return [bounds.position[axis], bounds.get_center()[axis], bounds.end[axis]]


# 枠の端と中心を、画面や他の物の端・中心に吸着させる。
func _snap_move(group: Array[Dictionary], delta: Vector2) -> Vector2:
	var bounds := _bounds(group[0].quad)
	for item in group:
		bounds = bounds.merge(_bounds(item.quad))
	bounds.position += delta
	var targets: Array[Rect2] = [_stage]
	for item in items:
		if not selected.has(item.id):
			targets.append(_bounds(item.quad))
	for axis in 2:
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
	elif _drag.mode == "move" and not _drag.editing and not _drag.has("box"):
		var id: String = _drag.click_id
		selection_changed.emit(PackedStringArray([id]), id)
	elif _drag.mode == "section" or (_drag.has("box") and not _drag.editing):
		# 枠を押して離すと、その中間点から始まる区間に切り替える（再生位置は変えない）。
		var box: Dictionary = _drag.box
		section_pin = {"id": box.id, "time": float(box.time), "playhead": preview_time}
		section_pinned.emit()
	_last_click = Vector2.INF if _drag.editing else point
	finish_gesture()


# 座標の通知は表示座標のまま。単独の立ち絵本体を動かす入力だけを編集側で区別する。
func body_portrait_drag_id() -> String:
	if not _drag.get("editing", false) or _drag.get("mode", "") != "move" \
			or float(_drag.get("preview_time", -1.0)) != preview_time:
		return ""
	var group: Array = _drag.get("group", [])
	if group.size() != 1:
		return ""
	var item: Dictionary = group[0]
	if item.get("kind", "") != "portrait":
		return ""
	var current := _item(String(item.id))
	# 押してから移動が始まるまでに表示が変わった場合は、旧位置を補正の基準にしない。
	if current.is_empty() or not Vector2(item.position).is_equal_approx(current.position) \
			or not Transform2D(item.world).is_equal_approx(current.world):
		return ""
	return String(item.id)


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
		changes.append({"id": item.id, "values": {"x": position.x, "y": position.y}, "translate": true})
	edit_started.emit()
	values_changed.emit(changes)
	edit_finished.emit()
	accept_event()


func toggle_rotation() -> void:
	show_rotation = not show_rotation
	queue_redraw()


func _draw() -> void:
	var group := _group()
	var line := 1.0 / _pixel_scale()
	var half := ANCHOR_POINT_SIZE * 0.5 / _pixel_scale()
	for item in group:
		_draw_move_path(item, line)
	# 枠の描き分け（AviUtl2 2.1.21a の解析）：選んだ物の今の位置の枠は、動く物も動かない物も
	# AnchorSelect（白に近い c8c8c8）の実線。動く物はさらに中間点ごとの枠を破線で重ね、今の区間の開始は
	# AnchorIn（緑）、終了は AnchorOut（赤）、ほかは Anchor。動かない物には中間点の枠が無い。
	for item in group:
		if item.get("quad", PackedVector2Array()).size() == 4:
			var frame: PackedVector2Array = item.quad.duplicate()
			frame.append(frame[0])
			_edged_polyline(frame, STILL_LINE, line)
		for box: Dictionary in section_boxes(item.id):
			_dashed_outline(box.quad, box.color, line)
	# マウスを乗せた印は一番手前に実線で描く。色は AnchorHover（半透明の白）。選んだ物の本体は AnchorSelect。
	if _drag.is_empty() and _hover.get("part") in ["section", "body"]:
		var outline := PackedVector2Array()
		var color := ANCHOR_HOVER
		if _hover.part == "body":
			outline = _item(_hover.id).get("quad", PackedVector2Array())
			if selected.has(_hover.id):
				color = STILL_LINE
		else:
			for box: Dictionary in section_boxes(_hover.id):
				if box.index == _hover.index:
					outline = box.quad
		if outline.size() == 4:
			outline = outline.duplicate()
			outline.append(outline[0])
			_edged_polyline(outline, color, line)
	var dragged: Dictionary = _drag.get("anchor", {})
	for item in group:
		var points := handle_points(item.id)
		var quad: PackedVector2Array = points.get("vertices", PackedVector2Array())
		for corner in quad.size():
			var here := {"id": item.id, "part": "vertex", "index": corner}
			var stroke := ANCHOR_SELECT if dragged == here else ANCHOR
			_anchor_circle(quad[corner], line, stroke)
			if _hover == here and dragged.is_empty():
				draw_circle(quad[corner], CORNER_RADIUS * line, ANCHOR_HOVER)
		var simple_rotation := points.has("rotate") and _uses_simple_rotation(item, group.size() == 1)
		# 従来輪は手前。新しい投影輪は中心を通るので、十字を後で描いて隠さない。
		if show_center and group.size() == 1 and not simple_rotation:
			_draw_single_center(_pivot(item), line)
		if points.has("rotate"):
			if simple_rotation:
				_draw_simple_rotation(points.rotate, item, line)
			else:
				_rotation_anchor(points.rotate, item.id, line)
		if show_center and simple_rotation:
			_draw_single_center(_pivot(item), line)
		if show_center and group.size() > 1:
			var center := _pivot(item)
			draw_circle(center, half * 0.5 + line, ANCHOR_EDGE)
			draw_circle(center, half * 0.5, CENTER_GROUP)
	if _drag.get("mode") == "marquee":
		draw_rect(Rect2(_drag.start, _drag.cursor - _drag.start).abs(), ANCHOR, false, line)
	if is_finite(_snap_lines.x):
		_edged_polyline(PackedVector2Array([Vector2(_snap_lines.x, _stage.position.y),
			Vector2(_snap_lines.x, _stage.end.y)]), ANCHOR_LINE, line)
	if is_finite(_snap_lines.y):
		_edged_polyline(PackedVector2Array([Vector2(_stage.position.x, _snap_lines.y),
			Vector2(_stage.end.x, _snap_lines.y)]), ANCHOR_LINE, line)


# 線は AnchorEdge の縁を下に敷き、明るい絵の上でも見えるようにする。
func _edged_polyline(points: PackedVector2Array, color: Color, line: float) -> void:
	draw_polyline(points, ANCHOR_EDGE, line * 3.0)
	draw_polyline(points, color, line)


# 通常の中心点は、従来の色で支点を通る十字と中空円を描く。
func _draw_single_center(center: Vector2, line: float) -> void:
	var arm := 8.0 * line
	var radius := 4.0 * line
	for edge in [true, false]:
		var stroke: Color = ANCHOR_EDGE if edge else ANCHOR
		var width: float = (3.0 if edge else 2.4) * line
		draw_line(center + Vector2.LEFT * arm, center + Vector2.RIGHT * arm, stroke, width, true)
		draw_line(center + Vector2.UP * arm, center + Vector2.DOWN * arm, stroke, width, true)
		draw_arc(center, radius, 0.0, TAU, 33, stroke, width, true)


# 単独テキストの通常輪は中空円。強調時だけ姿勢を画面に直交投影した軸輪を重ねる。
func _draw_simple_rotation(center: Vector2, item: Dictionary, line: float) -> void:
	var radius := SIMPLE_ROTATION_DRAW_RADIUS * line
	var highlighted := _rotation_is_highlighted(item.id)
	var front_width := 2.4 if highlighted else 1.2
	draw_arc(center, radius, 0.0, TAU, 65, ANCHOR_EDGE, (front_width + 0.6) * line, true)
	draw_arc(center, radius, 0.0, TAU, 65, ANCHOR, front_width * line, true)
	if not highlighted:
		return
	var basis := Basis(Vector3.RIGHT, deg_to_rad(float(item.rotation_x))) \
		* Basis(Vector3.UP, deg_to_rad(float(item.rotation_y)))
	var axis_radius := SIMPLE_ROTATION_AXIS_RADIUS * line
	for plane: Array in [[Vector3.RIGHT, Vector3.UP, HANDLE_Z], [Vector3.RIGHT, Vector3.BACK, HANDLE_Y],
			[Vector3.UP, Vector3.BACK, HANDLE_X]]:
		var points := PackedVector2Array()
		for i in SIMPLE_ROTATION_AXIS_SEGMENTS:
			var angle := TAU * i / SIMPLE_ROTATION_AXIS_SEGMENTS
			var local: Vector3 = plane[0] * cos(angle) + plane[1] * sin(angle)
			var projected := basis * local
			points.append(center + Vector2(projected.x, projected.y) * axis_radius)
		points.append(points[0])
		draw_polyline(points, plane[2], SIMPLE_ROTATION_AXIS_WIDTH * line, true)


func _rotation_is_highlighted(id: String) -> bool:
	var active: Dictionary = _drag.get("anchor", {})
	if active.get("id") == id and active.get("part") == "rotate":
		return true
	if _hover.get("id") != id or _hover.get("part") != "rotate":
		return false
	if _hover_viewport_id == 0 or not _uses_simple_rotation(_item(id), true):
		return true
	# 単独XYZ輪だけ、最後のマウス位置で現在の支点を取り直す。
	if _hover_viewport_id != get_viewport().get_instance_id():
		return false
	var anchor := _anchor_at(make_canvas_position_local(_hover_viewport_point))
	return anchor.get("id") == id and anchor.get("part") == "rotate"


# 回転アンカー：Z軸の円、X軸（縦へ引く）とY軸（横へ引く）の楕円。Alt で奥行きの軸を強調する。
func _rotation_anchor(point: Vector2, id: String, line: float) -> void:
	var radius := _rotation_radius()
	var hovered := _rotation_is_highlighted(id)
	var depth: bool = Input.is_key_pressed(KEY_ALT) or _drag.get("mode") == "turn"
	var rings := [[Vector2(radius, radius), HANDLE_Z, HANDLE_Z_HOVER, depth],
		[Vector2(radius, radius * 0.4), HANDLE_X, HANDLE_X_HOVER, not depth],
		[Vector2(radius * 0.4, radius), HANDLE_Y, HANDLE_Y_HOVER, not depth]]
	for ring: Array in rings:
		var shape := PackedVector2Array()
		for i in 25:
			var angle := TAU * i / 24.0
			shape.append(point + Vector2(cos(angle), sin(angle)) * ring[0])
		draw_polyline(shape, ANCHOR_EDGE, line * 3.0)
		draw_polyline(shape, ring[2] if hovered and ring[3] else ring[1], line)


# 移動軌跡（AviUtl2 2.1.21a の画面に合わせる）：線は AnchorLine の太さ2px、
# 線の上の点は Anchor の丸（帯を16に分けたフレームごと。ObjectGeometry.move_path）。
func _draw_move_path(item: Dictionary, line: float) -> void:
	var path: PackedVector2Array = item.get("path", PackedVector2Array())
	if path.size() < 2:
		return
	var offset := _section_offset(item)
	var shown := path.duplicate()
	for i in shown.size():
		shown[i] += offset
	draw_polyline(shown, ANCHOR_EDGE, (PATH_LINE_WIDTH + 2.0) * line, true)
	draw_polyline(shown, ANCHOR_LINE, PATH_LINE_WIDTH * line, true)
	if show_move_points:
		for point: Vector2 in item.get("path_dots", PackedVector2Array()):
			draw_circle(point + offset, (PATH_DOT_RADIUS + 1.0) * line, ANCHOR_EDGE, true, -1.0, true)
			draw_circle(point + offset, PATH_DOT_RADIUS * line, ANCHOR, true, -1.0, true)


# 区間のアンカー表示をオブジェクトの中心位置にするときは、軌跡と枠を操作枠の中央へずらす。
func _section_offset(item: Dictionary) -> Vector2:
	return _center(item.quad) - _pivot(item) if section_anchor_at_center else Vector2.ZERO


# 選んだ物の中間点ごとの枠。今いる区間の開始は AnchorIn（緑）、終了は AnchorOut（赤）、ほかは Anchor。
# 枠の形は今の操作枠を、その中間点の中心座標の点まで平行に動かしたもの。後ろほど手前に描く。
func section_boxes(id: String) -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var item := _item(id)
	if item.is_empty() or not selected.has(id):
		return boxes
	var points: PackedVector2Array = item.get("path_points", PackedVector2Array())
	var times: PackedFloat64Array = item.get("path_key_times", PackedFloat64Array())
	if points.size() < 2 or points.size() != times.size():
		return boxes
	var now := preview_time - float(item.get("path_origin", 0.0))
	if section_pin.get("id", "") == id and is_equal_approx(float(section_pin.playhead), preview_time):
		now = float(section_pin.time)
	var left := ObjectGeometry.section_index(Array(times), now, 0.5 / 60.0)
	var order: Array[int] = []
	for i in points.size():
		if i != left and i != left + 1:
			order.append(i)
	order.append_array([left + 1, left])
	var shown: PackedByteArray = item.get("path_shown", PackedByteArray())
	for i in order:
		if i < shown.size() and shown[i] == 0:
			continue
		var quad: PackedVector2Array = item.quad.duplicate()
		for corner in quad.size():
			quad[corner] += points[i] - _pivot(item)
		var color := ANCHOR_IN if i == left else (ANCHOR_OUT if i == left + 1 else ANCHOR)
		boxes.append({"id": id, "index": i, "time": times[i], "quad": quad, "color": color})
	return boxes


# マウスを乗せた印（区間の枠か物の本体）。選ぶ順番は押すときと同じ（_box_at）。
func _outline_hover(point: Vector2) -> Dictionary:
	var hits := _bodies_by_pick(point)
	var box := _box_at(point, hits)
	if not box.is_empty():
		return {"id": box.id, "part": "section", "index": box.index}
	if not hits.is_empty():
		return {"id": hits[0], "part": "body"}
	return {}


# 押した所でつかむ区間の枠（AviUtl2 2.1.21a の解析：枠も物の本体も同じ「多角形の印」として扱う）。
# 押した所を含む印を集め、「押した所から印の重心までの距離の2乗＋重心から一番遠い角までの距離の2倍」が
# 小さいものを選ぶ。同じ値なら番号の小さいもの（中間点の枠。本体は一番大きい番号）を選ぶ。
# つまり、重心が押した所に近い小さな印が勝つ。本体と区間の枠が同じ所に重なるときは区間の枠が勝ち、
# 開始と終了の枠が重なるときは開始の枠が勝つ。本体が勝ったときは空を返し、本体の操作に任せる。
func _box_at(point: Vector2, hits: PackedStringArray) -> Dictionary:
	var best := {}
	var best_score := INF
	var best_index := BODY_PICK_INDEX
	for item in _group():
		for box: Dictionary in section_boxes(item.id):
			if not Geometry2D.is_point_in_polygon(point, box.quad):
				continue
			var score := _pick_score(point, box.quad)
			if score < best_score - PICK_TIE or (absf(score - best_score) <= PICK_TIE and int(box.index) < best_index):
				best = box
				best_score = score
				best_index = int(box.index)
	if best.is_empty():
		return best
	for id in hits:
		var quad: PackedVector2Array = _item(id).get("quad", PackedVector2Array())
		if quad.size() == 4 and _pick_score(point, quad) < best_score - PICK_TIE:
			return {}
	return best


# 印を選ぶ順番の値。重心は角の平均、大きさは重心から一番遠い角までの距離（画面の画素で測る）。
func _pick_score(point: Vector2, quad: PackedVector2Array) -> float:
	var scale := _pixel_scale()
	var center := _center(quad)
	var reach := 0.0
	for corner in quad:
		reach = maxf(reach, corner.distance_to(center) * scale)
	return (point - center).length_squared() * scale * scale + reach * 2.0


# 押した所にある物の本体を、つかむ順に並べる（AviUtl2 2.1.21a の解析）。区間の枠と同じ _pick_score が
# 小さい物を先にし、同じ値なら選んでいる物、それでも同じなら手前に描いた物を先にする。
func _bodies_by_pick(point: Vector2, prefer_selected := true) -> PackedStringArray:
	var hits := hit_test(point)
	var order: Array[Dictionary] = []
	for i in hits.size():
		var quad: PackedVector2Array = _item(hits[i]).get("quad", PackedVector2Array())
		var score := _pick_score(point, quad) if quad.size() == 4 else INF
		order.append({"id": hits[i], "score": score, "layer": i})
	order.sort_custom(_body_pick_before.bind(prefer_selected))
	var sorted := PackedStringArray()
	for entry: Dictionary in order:
		sorted.append(entry.id)
	return sorted


# _bodies_by_pick の並べ方。a を b より先につかむなら true。
func _body_pick_before(a: Dictionary, b: Dictionary, prefer_selected := true) -> bool:
	if absf(float(a.score) - float(b.score)) > PICK_TIE:
		return float(a.score) < float(b.score)
	if prefer_selected and selected.has(a.id) != selected.has(b.id):
		return selected.has(a.id)
	return int(a.layer) < int(b.layer)


# 押した所にある区間の枠（カーソルの形だけに使う）。
func _section_at(point: Vector2) -> Dictionary:
	for item in _group():
		for box: Dictionary in section_boxes(item.id):
			if Geometry2D.is_point_in_polygon(point, box.quad):
				return box
	return {}


func _dashed_outline(quad: PackedVector2Array, color: Color, line: float) -> void:
	for corner in quad.size():
		var from := quad[corner]
		var to := quad[(corner + 1) % quad.size()]
		draw_dashed_line(from, to, ANCHOR_EDGE, line * 3.0, DASH_LENGTH * line, false)
		draw_dashed_line(from, to, color, line, DASH_LENGTH * line, false)


# 頂点の拡大縮小アンカー：AviUtl2 の画面と同じ中空の丸。
func _anchor_circle(point: Vector2, line: float, stroke: Color) -> void:
	draw_arc(point, CORNER_RADIUS * line, 0.0, TAU, 33, ANCHOR_EDGE, line * 3.0, true)
	draw_arc(point, CORNER_RADIUS * line, 0.0, TAU, 33, stroke, line * 1.2, true)
