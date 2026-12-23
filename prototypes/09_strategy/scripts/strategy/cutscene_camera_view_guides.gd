# プレビューに重ねる、カメラ制御とクリッピングの確かめ用の線（#1563、表示＞の3項目）。表示状態は作品に含めない。
#  - グリッド(カメラ制御)の表示：今効いているカメラ制御から見た床（3D の XZ 面、Y=0）の格子。100 px ごと、X 軸は赤・Z 軸は青。
#  - 編集視点(カメラ制御)表示：右下に、上から見た小さな図（カメラの位置・目標点・見えている範囲、舞台の面）。
#  - クリッピングオブジェクトの視覚化：クリッピングオブジェクト（下見に出ない切り抜きの形）を橙、切り抜かれる物を水色の点線で囲む。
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
	# 作品の絵は重なり順で z_index を使うので、線はそれより上に出す。
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX - 1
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


# 下見が今のコマで使ったカメラ制御の状態（段の順）。時間制御・非表示の段・待ちの時計も下見と同じ。
# 画像合成の中だけで効くカメラ制御は入らない。
func cameras() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _board == null or _board.shot.is_empty():
		return result
	for state: Variant in _board._canvas._pose.get("camera_states", []):
		if state is Dictionary:
			result.append(state)
	return result


# 舞台の座標 → この線の座標。従来のカメラ帯（ズーム・揺れ・経路編集の俯瞰）も、絵と同じく掛ける。
func _view() -> Transform2D:
	var canvas: Control = _board._canvas
	var view: Transform2D = canvas._stage_view() * canvas._camera_pose()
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
			_draw_grid(camera)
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
	for state: Dictionary in active:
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
	for state: Dictionary in active:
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
# 「クリッピングオブジェクト」（見出しの切り替え、AviUtl2 の同名の機能）の形の物は、下見に絵が出ない。
# どこで切り抜いているかが見えるように、形の物を橙、切り抜かれる物を水色の点線で囲む。

# 切り抜かれる物の id → 形の物の id の一覧（下見が今のコマで実際に組にしたもの）。
func clip_pairs() -> Dictionary:
	var pairs := {}
	var runs: Dictionary = _board._canvas._upper_runs
	for id: String in runs:
		var run: Dictionary = runs[id]
		if not run.has("masks"):
			continue
		var masks: Array[String] = []
		for mask: Dictionary in run.masks:
			masks.append(String(mask.frame.id))
		pairs[id] = masks
	return pairs


func _draw_clipping() -> void:
	var pairs := clip_pairs()
	if pairs.is_empty():
		return
	var quads := {}
	for item: Dictionary in ObjectGeometry.items(_board._canvas, _board._canvas.shot, false):
		quads[item.id] = item.quad
	var offset: Vector2 = _board._canvas.position
	for id: String in pairs:
		if quads.has(id):
			_dashed(quads[id], offset, BASE_INK)
	for id: String in pairs:
		for mask: String in pairs[id]:
			if quads.has(mask):
				_dashed(quads[mask], offset, CLIP_INK)


func _dashed(quad: PackedVector2Array, offset: Vector2, ink: Color) -> void:
	# 画素の境に合わせて、線がにじまないようにする。
	for i in quad.size():
		draw_dashed_line((quad[i] + offset).round(), (quad[(i + 1) % quad.size()] + offset).round(), ink, 2.0, 8.0)
