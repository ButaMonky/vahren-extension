# 画面の右上に出す小さな地図（ミニマップ）。
#  - 地図全体を、戦場と同じひし形の向きで小さく描く（地形の色 + 高さで明るさを変える）
#  - ユニットは陣営の色の点、カメラが映している範囲は白い枠
#  - クリック / ドラッグで、その場所へカメラを動かす
# 地図の絵は最初に1回だけ作り、毎フレーム描き直すのは点と枠だけ（軽くするため）
extends Control

const TEAM_COLORS := [Color("#5b9bff"), Color("#ff5a4e")]
const MAX_W := 360.0              # ミニマップの横幅の上限（画面のピクセル）
const PAD := 6.0

var view                          # battle_view
var camera: Camera2D
var _tex: ImageTexture
var _k := 4                       # 1マスのひし形の横半分の幅（ミニマップの画素）。縦半分はその半分
var _scale := 1.0                 # ミニマップの絵を画面に出すときの倍率（整数）
var _origin := Vector2.ZERO       # 地図の (0,0) の角が、絵の中のどこか
var _dragging := false
var _dots_mm: MultiMesh
var _dots: MultiMeshInstance2D
var _img: Image
var _maxh := 1


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "クリック・ドラッグで、地図の見る場所を動かします"


# マス c のひし形を、地形の色（高い所ほど明るく）で塗る
func _paint(c: Vector2i) -> void:
	var m = view.sim.map
	var kh := _k / 2
	var def: Dictionary = m.terrain_def(c)
	var col := Color(String(def.get("color", "#808080")))
	col = col.lightened(0.35 * clampf(float(m.h_at(c)) / float(_maxh), 0.0, 1.0))
	if m.blocked[m.idx(c)] == 1:
		col = col.darkened(0.45)
	var cx: int = int(_origin.x) + (c.x - c.y) * _k
	var cy: int = (c.x + c.y) * kh
	# ひし形を塗る（上の頂点 (cx, cy)、横 2k、縦 2kh）
	for py in range(2 * kh):
		var half := int(round(float(_k) * (1.0 - absf(float(py) + 0.5 - kh) / kh)))
		for px in range(-half, half):
			var ix: int = cx + px
			var iy: int = cy + py
			if ix >= 0 and iy >= 0 and ix < _img.get_width() and iy < _img.get_height():
				_img.set_pixel(ix, iy, col)


# 同じ高さ・地形・通行状態のマスは同一の色になる。ひし形の横幅も各行で共通。
func _paint_map(m) -> void:
	var palette := {}
	var strips: Array[Rect2i] = []
	var half_height := _k / 2
	for y in _k:
		var half_width := roundi(_k * (1.0 - absf(y + 0.5 - half_height) / half_height))
		if not strips.is_empty() and strips[-1].size.x == 2 * half_width:
			strips[-1].size.y += 1
		else:
			strips.append(Rect2i(-half_width, y, 2 * half_width, 1))
	var colors := {}
	var width: int = m.width
	var heights: PackedInt32Array = m.heights
	var blocked: PackedByteArray = m.blocked
	var terrain: Array[String] = m.terrain
	for y in range(m.height):
		for x in width:
			var i := y * width + x
			var id: String = m.cover.get(i, terrain[i])
			if not colors.has(id):
				colors[id] = {}
				palette[id] = Color(String(m.terrain_defs[id].get("color", "#808080")))
			var shades: Dictionary = colors[id]
			var key := heights[i] * 2 + int(blocked[i] == 1)
			if not shades.has(key):
				var col: Color = palette[id]
				col = col.lightened(0.35 * clampf(float(heights[i]) / _maxh, 0, 1))
				shades[key] = col.darkened(0.45) if blocked[i] == 1 else col
			var origin := Vector2i(int(_origin.x) + (x - y) * _k, (x + y) * half_height)
			var color: Color = shades[key]
			for strip in strips:
				_img.fill_rect(Rect2i(origin + strip.position, strip.size), color)


# 地形が途中で変わったとき、範囲 r（マス）だけ塗り直す
func update_cells(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_paint(Vector2i(x, y))
	_tex.update(_img)


func setup(p_view, p_camera: Camera2D, terrain_defs: Dictionary) -> void:
	view = p_view
	camera = p_camera
	var m = view.sim.map
	var diag: int = m.width + m.height
	# 大きい地図でも MAX_W に収まるよう、1マスの大きさを決める（最低でも横2画素）
	# ひし形の縦は横の半分なので、横半分の幅は2の倍数にする
	_k = maxi(2, int(floor(MAX_W / diag / 2.0)) * 2)
	var kh := _k / 2
	var w := diag * _k
	var h := diag * kh
	var img := Image.create_empty(w + 1, h + 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_origin = Vector2(m.height * _k, 0)
	_maxh = 1
	for v in m.heights:
		_maxh = maxi(_maxh, v)
	_img = img
	_paint_map(m)
	_tex = ImageTexture.create_from_image(img)
	# 横幅が MAX_W になるよう拡大・縮小する
	_scale = MAX_W / float(img.get_width())
	custom_minimum_size = Vector2(img.get_width(), img.get_height()) * _scale + Vector2(PAD, PAD) * 2
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	# ユニットの点（MultiMesh。地図の絵の上、枠の下）
	if _dots != null:
		_dots.queue_free()
	_dots_mm = view._make_multimesh(maxi(1, view.sim.n))
	_dots = MultiMeshInstance2D.new()
	_dots_mm.custom_aabb = AABB(Vector3(-1e5, -1e5, -1), Vector3(2e5, 2e5, 2))
	_dots.multimesh = _dots_mm
	_dots.show_behind_parent = false
	add_child(_dots)


var _frame := 0


func _process(_d: float) -> void:
	_frame += 1
	if _frame % 3 == 0:   # 点と枠は3フレームに1回描き直せば十分
		if _dots_mm != null and view.batcher != null and view.sim.n > 0:
			if _dots_mm.instance_count != view.sim.n:
				_dots_mm.instance_count = view.sim.n
			view.batcher.fill_minimap(_dots_mm.get_rid(), _origin, float(_k), _scale, Vector2(PAD, PAD))
		queue_redraw()


# 戦場の位置（地図(0,0,0)からの画面の位置）→ ミニマップの中の位置
func _world_to_mini(wpos: Vector2) -> Vector2:
	var rel: Vector2 = wpos - view.off
	var kh := _k / 2.0
	var p := Vector2(rel.x / 16.0 * _k, rel.y / 8.0 * kh) + _origin
	return p * _scale + Vector2(PAD, PAD)


func _mini_to_world(mpos: Vector2) -> Vector2:
	var kh := _k / 2.0
	var p: Vector2 = (mpos - Vector2(PAD, PAD)) / _scale - _origin
	return Vector2(p.x / _k * 16.0, p.y / kh * 8.0) + view.off


func _draw() -> void:
	if _tex == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.35), false, 1.0)
	draw_texture_rect(_tex, Rect2(Vector2(PAD, PAD), _tex.get_size() * _scale), false)
	# ユニットの点は C++ が MultiMesh に詰める（_dots。この下の _process で更新）
	# カメラが映している範囲
	var vp := get_viewport_rect().size / camera.zoom
	var tl := _world_to_mini(camera.position - vp / 2)
	var br := _world_to_mini(camera.position + vp / 2)
	draw_rect(Rect2(tl, br - tl).intersection(Rect2(Vector2.ZERO, size)), Color(1, 1, 1, 0.9), false, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		# つかんでいる間は「つかむ手」、ふだんは「指」（押すとその場所へ移る）。
		mouse_default_cursor_shape = Control.CURSOR_DRAG if event.pressed else Control.CURSOR_POINTING_HAND
		if event.pressed:
			camera.position = _mini_to_world(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		camera.position = _mini_to_world(event.position)
		accept_event()
