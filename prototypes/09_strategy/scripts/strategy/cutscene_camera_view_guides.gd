# プレビューに重ねる、カメラ制御とクリッピングの確かめ用の線（#1563、表示＞の3項目）。表示状態は作品に含めない。
#  - グリッド(カメラ制御)の表示：今効いているカメラ制御から見た床（3D の XZ 面、Y=0）の格子。100 px ごと、X 軸は赤・Z 軸は青。
#  - 編集視点(カメラ制御)表示：右下に、上から見た小さな図（カメラの位置・目標点・見えている範囲、舞台の面）。
#  - クリッピングオブジェクトの視覚化：「上のオブジェクトでクリッピング」で切り抜かれている物を橙、土台の物を水色の点線で囲む。
# どれも下見の絵（作品の描画）には手を入れず、上に線を描くだけ。
extends Control

const Cuts := preload("cutscene_sample.gd")
const Lens := preload("cutscene_camera_control.gd")
const ObjectGeometry := preload("cutscene_object_geometry.gd")
const GRID_STEP := 100.0
const GRID_REACH := 1500.0
const GRID_INK := Color(0.75, 0.75, 0.75, 0.55)
const X_AXIS_INK := Color(1.0, 0.35, 0.35, 0.9)
const Z_AXIS_INK := Color(0.35, 0.6, 1.0, 0.9)
const CLIP_INK := Color("#ffbe59")
const BASE_INK := Color("#9eddfa")
const MAP_SIZE := Vector2(300, 200)
const MAP_MARGIN := 12.0

var show_grid := false
var show_view := false
var show_clipping := false
var _board: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func setup(board: Control) -> void:
	_board = board


func toggle(which: String) -> void:
	match which:
		"grid":
			show_grid = not show_grid
		"view":
			show_view = not show_view
		"clipping":
			show_clipping = not show_clipping
	var active := show_grid or show_view or show_clipping
	# 再生やシークで絵が変わるので、出している間は毎コマ描き直す。
	set_process(active)
	visible = active
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


# 今の時刻で効いているカメラ制御（段の順）。
func cameras() -> Array[Dictionary]:
	if _board == null or _board.shot.is_empty():
		return []
	var shot: Dictionary = _board._canvas.shot
	return Cuts._active_cameras(shot, float(_board.time), float(shot.get("duration", 0.0)), {})


# 舞台の座標 → この線の座標。
func _view() -> Transform2D:
	var canvas: Control = _board._canvas
	var view: Transform2D = canvas._stage_view()
	view.origin += canvas.position
	return view


func _draw() -> void:
	if _board == null or not size.x or not size.y:
		return
	if show_clipping:
		_draw_clipping()
	var active: Array[Dictionary] = []
	if show_grid or show_view:
		active = cameras()
	if show_grid:
		for camera: Dictionary in active:
			_draw_grid(camera.state)
	if show_view:
		_draw_map(active)


# ---- 床の格子 ----

func _draw_grid(camera: Dictionary) -> void:
	var view := _view()
	var steps := int(GRID_REACH / GRID_STEP)
	for i in range(-steps, steps + 1):
		var at := i * GRID_STEP
		_draw_3d_line(camera, view, Vector3(at, 0, -GRID_REACH), Vector3(at, 0, GRID_REACH), Z_AXIS_INK if i == 0 else GRID_INK)
		_draw_3d_line(camera, view, Vector3(-GRID_REACH, 0, at), Vector3(GRID_REACH, 0, at), X_AXIS_INK if i == 0 else GRID_INK)


# 3D の線を小分けにして写す。カメラの後ろに回った所は描かない。
func _draw_3d_line(camera: Dictionary, view: Transform2D, from: Vector3, to: Vector3, ink: Color) -> void:
	var pieces := 24
	var last: Dictionary = Lens.project(camera, from)
	for i in range(1, pieces + 1):
		var next: Dictionary = Lens.project(camera, from.lerp(to, float(i) / pieces))
		if last.visible and next.visible:
			draw_line(view * Vector2(last.point), view * Vector2(next.point), ink, 1.0, true)
		last = next


# ---- 上から見た図 ----

# 図の範囲（3D の X と Z）。舞台の面とカメラ・目標点が入るように広げる。
static func map_bounds(active: Array[Dictionary]) -> Rect2:
	var box := Rect2(-Lens.MID.x, -200, Lens.STAGE.x, 400)
	for camera: Dictionary in active:
		var state: Dictionary = camera.state
		box = box.expand(Vector2(state.eye.x, state.eye.z)).expand(Vector2(state.target.x, state.target.z))
	return box.grow(box.size.length() * 0.08)


func _draw_map(active: Array[Dictionary]) -> void:
	var area := Rect2(size - MAP_SIZE - Vector2(MAP_MARGIN, MAP_MARGIN), MAP_SIZE)
	draw_rect(area, Color(0.05, 0.07, 0.1, 0.82))
	draw_rect(area, Color(1, 1, 1, 0.35), false, 1.0)
	var font := get_theme_default_font()
	draw_string(font, area.position + Vector2(6, 16), "編集視点（上から）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))
	var box := map_bounds(active)
	var fit := minf((area.size.x - 16) / box.size.x, (area.size.y - 28) / box.size.y)
	var center := area.position + Vector2(area.size.x * 0.5, 22 + (area.size.y - 22) * 0.5)
	# X は右、Z（奥）は上へ。
	var to_map := func(x: float, z: float) -> Vector2:
		return center + Vector2(x - box.get_center().x, -(z - box.get_center().y)) * fit
	# 舞台の面（Z=0）。
	draw_line(to_map.call(-Lens.MID.x, 0.0), to_map.call(Lens.MID.x, 0.0), Color(1, 1, 1, 0.75), 2.0)
	if active.is_empty():
		draw_string(font, area.position + Vector2(6, area.size.y - 8), "カメラ制御なし", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.6))
		return
	for camera: Dictionary in active:
		var state: Dictionary = camera.state
		var eye: Vector2 = to_map.call(state.eye.x, state.eye.z)
		var target: Vector2 = to_map.call(state.target.x, state.target.z)
		# 見えている横の範囲：焦点距離と舞台の幅の半分から。
		var forward := Vector2(state.forward.x, state.forward.z)
		if forward.length() > 0.0001:
			var half := atan(Lens.MID.x / maxf(1.0, float(state.focal)))
			var reach := (target - eye).length() + 40.0
			var ahead := Vector2(forward.x, -forward.y).normalized()
			draw_line(eye, eye + ahead.rotated(half) * reach, Color(BASE_INK, 0.6), 1.0, true)
			draw_line(eye, eye + ahead.rotated(-half) * reach, Color(BASE_INK, 0.6), 1.0, true)
		draw_line(eye, target, Color(1, 1, 1, 0.5), 1.0, true)
		draw_circle(target, 3.5, CLIP_INK)
		draw_circle(eye, 5.0, BASE_INK)


# ---- クリッピング ----

# 切り抜かれている物の id → 土台の物の id（上のオブジェクトでクリッピング、と古いクリッピング帯）。
func clip_pairs() -> Dictionary:
	var canvas: Control = _board._canvas
	var pairs: Dictionary = canvas._upper_base_of.duplicate()
	for track: Dictionary in _board.shot.get("tracks", []):
		if track.get("clip_base") is String and not String(track.clip_base).is_empty():
			pairs[track.id] = track.clip_base
	return pairs


func _draw_clipping() -> void:
	var pairs := clip_pairs()
	if pairs.is_empty():
		return
	var quads := {}
	for item: Dictionary in ObjectGeometry.items(_board._canvas, _board._canvas.shot, false):
		quads[item.id] = item.quad
	var offset: Vector2 = _board._canvas.position
	var bases := {}
	for id: String in pairs:
		bases[pairs[id]] = true
	for id: String in bases:
		if quads.has(id):
			_dashed(quads[id], offset, BASE_INK)
	for id: String in pairs:
		if quads.has(id):
			_dashed(quads[id], offset, CLIP_INK)


func _dashed(quad: PackedVector2Array, offset: Vector2, ink: Color) -> void:
	# 画素の境に合わせて、線がにじまないようにする。
	for i in quad.size():
		draw_dashed_line((quad[i] + offset).round(), (quad[(i + 1) % quad.size()] + offset).round(), ink, 2.0, 8.0)
