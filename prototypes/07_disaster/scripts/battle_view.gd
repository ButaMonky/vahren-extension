# 戦闘の表示（クォータービュー・本当の傾斜）。計算（battle_sim）の状態を読んで描くだけ。
#
# 描く順番の考え方
#  - 地形はすべて背景としていちばん下に描く
#  - 同時に、地形の「深度の絵」（画面の各点に見えている地面の奥行き＝地図の x + y）を1枚作っておく
#  - 計算（battle_sim）の状態は、番号で引く配列（sim.pos[i] など）で読む（試作06：計算は C++）
#  - ユニット・足元の影・飾り・オブジェクト・体力バーは、C++ の SpriteBatcher（native/godot/sprite_batch.*）が
#    毎フレーム、画面に映っている物だけを集めて奥から手前へ並べ、MultiMesh（同じ四角をたくさん一度に描く仕組み）
#    のバッファに詰める。絵は全部1枚のアトラス（大きな画像）にまとめてあるので、1回の描画で全部描ける
#      ・1つ1つの違い（奥行き・陣営・光る・影）は四角の色に詰める（sprite_batch シェーダーが読み戻す）
#      ・画素ごとに深度の絵と比べ、地形の方が手前なら隠す（ユニットは薄い影絵で見せる）
#  - ユニットや飾りは、斜面の高さに沿って上下する
extends Node2D

const SlopeRenderer := preload("res://scripts/slope_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const DepthWrite := preload("res://shaders/depth_write.gdshader")
const SpriteBatch := preload("res://shaders/sprite_batch.gdshader")
const WaterfallDepth := preload("res://shaders/waterfall_depth.gdshader")
const ZoneDepth := preload("res://shaders/zone_depth.gdshader")

const TEAM_COLORS := [Color("#3d7be0"), Color("#d8453b")]
const TEAM_DARK := [Color("#1d3f7a"), Color("#7a1f1a")]

var sim = null
var ts: TilesetRes
var renderer: SlopeRenderer
var off := Vector2.ZERO          # 地図(0,0,高さ0)の画面上の位置
var show_grid := false
var anim_time := 0.0
var step := 8
var batcher                                     # SpriteBatcher（C++）
var _sprite_mm: MultiMesh
var _bar_mm: MultiMesh
var _atlas: ImageTexture
var _sel_layer: SelectionLayer
var cull_rect := Rect2(-1e9, -1e9, 2e9, 2e9)   # 画面に映っている範囲（main が毎フレーム入れる）
var selected := {}                              # 選んでいる部隊の id → true（main が入れる）
var sprite_ms := 0.0                            # 測定用：描く物を集めて詰めるのにかかった時間
var _grid_layer: GridLayer
var _hp_layer: HpLayer
var _zone_layer: ZoneLayer
var show_zones := false     # 影響範囲と効果の印は、プレイ中は見せない（[Z] で確認用に出す）
var effect_defs := {}        # 効果の定義（effects.json）。main が setup の前に入れる
var _depth_vp: SubViewport
var _bg_vp: SubViewport
var depth_tex: Texture2D
var _bg_full: Node2D                 # 最初に地形を全部描く係（描き終わったら隠す）
var _depth_full: Node2D
var _bg_patch: PatchClip             # 地形が変わった所だけ描き直す係
var _depth_patch: PatchClip
var _patch_rect := Rect2()           # このフレームに描き直す四角（背景の絵の座標）
var _pending_cells := {}             # まだ描き直していない、変わったマス
var _falls_root: Node2D
var _fall_nodes: Array = []
var _kind_of: Array[int] = []
var _deco_slot := {}
var _obj_slot := {}
var patch_ms := 0.0                  # 測定用：地形の描き直しの準備にかかった時間（最後の1回）
var patch_count := 0
var last_info := ""
var patch_draw_ms := 0.0             # 測定用：描き直す四角のマスを描く命令を作る時間（色か深度の片方、最後の1回）
var minimap = null                   # main が入れる（地形が変わったら一部を塗り直す）
const HEADROOM := 24                 # 地形が途中で高くなっても背景の絵からはみ出さないよう、上に空けておく高さ


class BgNode extends Node2D:
	var view
	func _draw() -> void:
		var r = view.renderer
		var m = view.sim.map
		var R: int = r.ring
		# 外周 → 地図の順に、奥から手前へ
		for d in range(-2 * R, m.width + m.height + 2 * R - 1):
			for x in range(-R, m.width + R):
				var y := d - x
				if y < -R or y >= m.height + R:
					continue
				if x >= 0 and y >= 0 and x < m.width and y < m.height:
					continue
				r.draw_ring_cell(self, Vector2i(x, y), view.off)
		for d in m.width + m.height - 1:
			for x in range(maxi(0, d - m.height + 1), mini(d, m.width - 1) + 1):
				r.draw_cell(self, Vector2i(x, d - x), view.off)


# 深度の絵を描く（画面には出ない SubViewport の中で、背景と同じ位置に描く）
class DepthNode extends Node2D:
	var view
	func _draw() -> void:
		var r = view.renderer
		var m = view.sim.map
		var R: int = r.ring
		r.depth_mode = true
		for d in range(-2 * R, m.width + m.height + 2 * R - 1):
			for x in range(-R, m.width + R):
				var y := d - x
				if y < -R or y >= m.height + R:
					continue
				if x >= 0 and y >= 0 and x < m.width and y < m.height:
					continue
				r.draw_ring_cell(self, Vector2i(x, y), view.off)
		for d in m.width + m.height - 1:
			for x in range(maxi(0, d - m.height + 1), mini(d, m.width - 1) + 1):
				r.draw_cell(self, Vector2i(x, d - x), view.off)
		r.depth_mode = false


# 地形の一部を描き直す係。四角の中だけを、いったん透明に消してから、そこに重なるマスを奥から順に描き直す。
# 背景の絵（SubViewport）は「前の中身を消さない」設定にしてあるので、四角の外はそのまま残る
const PATCH_CLEAR := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
void fragment() { COLOR = vec4(0.0); }
"""


class PatchClip extends Control:
	var drawer: PatchDrawer
	func make(p_view, depth: bool) -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var clear := ColorRect.new()
		clear.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sh := Shader.new()
		sh.code = PATCH_CLEAR
		var m := ShaderMaterial.new()
		m.shader = sh
		clear.material = m
		clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(clear)
		drawer = PatchDrawer.new()
		drawer.view = p_view
		drawer.depth = depth
		drawer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		if depth:
			var dm := ShaderMaterial.new()
			dm.shader = DepthWrite
			drawer.material = dm
		add_child(drawer)
	func show_rect(r: Rect2) -> void:
		position = r.position
		size = r.size
		drawer.position = -r.position
		drawer.rect = r
		drawer.queue_redraw()
		visible = true


class PatchDrawer extends Node2D:
	var view
	var depth := false
	var rect := Rect2()
	func _draw() -> void:
		var t0 := Time.get_ticks_usec()
		view.draw_patch(self, rect, depth)
		view.patch_draw_ms = (Time.get_ticks_usec() - t0) / 1000.0


class WaterfallNode extends Node2D:
	var view
	var info := {}
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var q: PackedVector2Array = info["pts"]
		var pts := PackedVector2Array()
		for p in q:
			pts.append(p - position)
		var sh: float = info["shade"]
		var cols: Array = info["colors"]
		var top: Color = (cols[0] as Color).darkened(1.0 - sh)
		var bot: Color = (cols[1] as Color).darkened(1.0 - sh)
		draw_polygon(pts, PackedColorArray([top, top, bot, bot]))
		var t: float = view.anim_time
		for i in 6:
			var u := (float(i) + 0.5) / 6.0
			var a := pts[0].lerp(pts[1], u)
			var b := pts[3].lerp(pts[2], u)
			var k := fmod(t * 1.6 + i * 0.37, 1.0)
			draw_line(a.lerp(b, k), a.lerp(b, minf(1.0, k + 0.35)), Color(0.92, 0.98, 1.0, 0.8), 1.0)
		var foot := (pts[2] + pts[3]) * 0.5
		for i in 3:
			var aa: float = t * 6.0 + i * 2.1
			draw_circle(foot + Vector2(sin(aa) * 4.0, cos(aa * 1.3) * 1.0), 2.0 - i * 0.4, Color(0.9, 0.98, 1.0, 0.8))


# 影響範囲（効果のかかる場所）を地面に沿って塗る。手前の地形に隠れる所は塗らない（zone_depth シェーダー）
class ZoneLayer extends Node2D:
	var view
	func _draw() -> void:
		var r = view.renderer
		var m = view.sim.map
		var verts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
		for z in m.zones:
			var col: Color = view.effect_color(String(z["effect"]))
			var cells: Array = z["cells"]
			var inside := {}
			for c in cells:
				inside[c] = true
			for c in cells:
				var hs: Array = r.corners_of(c)
				var pts := PackedVector2Array()
				var uvs := PackedVector2Array()
				for k in 4:
					var v: Vector2i = c + verts[k]
					pts.append(view.world(v.x, v.y, hs[k]))
					uvs.append(Vector2(v.x + v.y + r.DEPTH_BIAS, 0))
				var fill := Color(col, 0.22)
				draw_polygon(pts, PackedColorArray([fill, fill, fill, fill]), uvs)
				var sides := [[0, 1, Vector2i(0, -1)], [1, 2, Vector2i(1, 0)], [2, 3, Vector2i(0, 1)], [3, 0, Vector2i(-1, 0)]]
				for sd in sides:
					if inside.has(c + sd[2]):
						continue
					var a: Vector2 = pts[sd[0]]
					var b: Vector2 = pts[sd[1]]
					var edge := Color(col, 0.9)
					draw_polygon(PackedVector2Array([a, b, b + Vector2(0, -1.5), a + Vector2(0, -1.5)]),
						PackedColorArray([edge, edge, edge, edge]), PackedVector2Array([uvs[sd[0]], uvs[sd[1]], uvs[sd[1]], uvs[sd[0]]]))


# 選んだ部隊の印（足元の輪・隊長の旗・行き先への線）。地面の上、ユニットの下に描く
class SelectionLayer extends Node2D:
	var view
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		view.draw_selection(self)


# 確認用（[Z] のとき）：ユニットにかかっている効果を色の点で出す。体力バーは C++ の SpriteBatcher が描く
class HpLayer extends Node2D:
	var view
	func _draw() -> void:
		if not view.show_zones:
			return
		var cull: Rect2 = view.cull_rect
		var sim = view.sim
		for i in sim.n:
			if sim.alive[i] == 0 or sim.eff[i] == 0:
				continue
			if cull.has_point(view.foot_of(i)):
				view.draw_effects(self, i)


class GridLayer extends Node2D:
	var view
	func _draw() -> void:
		var m = view.sim.map
		for y in m.height:
			for x in m.width:
				var hs: Array = view.renderer.corners_of(Vector2i(x, y))
				var pts := PackedVector2Array([
					view.world(x, y, hs[0]), view.world(x + 1, y, hs[1]), view.world(x + 1, y + 1, hs[2]), view.world(x, y + 1, hs[3]), view.world(x, y, hs[0])])
				draw_polyline(pts, Color(0, 0, 0, 0.2), 1.0)


func setup(p_sim, p_ts: TilesetRes) -> void:
	sim = p_sim
	ts = p_ts
	step = ts.step_px
	for ch in get_children():
		ch.queue_free()
	renderer = SlopeRenderer.new()
	renderer.setup(sim.map, ts, int(sim.rules["max_step"]))
	var R: int = renderer.ring
	var maxh := 0
	for v in sim.map.heights:
		maxh = maxi(maxh, v)
	off = Vector2((sim.map.height + 2 * R) * ts.tile_w / 2, 2 * R * ts.tile_h / 2 + (maxh + HEADROOM) * step + 16)
	renderer.collect_waterfalls(off)
	# 背景（地形）は画面に出ない絵に一度だけ描いて、それを1枚の画像として表示する
	# （何万もの三角形を毎フレーム処理しないで済む）
	var bg_size := _bg_size(R)
	_bg_vp = SubViewport.new()
	_bg_vp.size = bg_size
	_bg_vp.transparent_bg = true
	_bg_vp.disable_3d = true
	_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bg_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE   # 2回目からは前の絵を消さない（一部だけ描き直す）
	var bg := BgNode.new()
	bg.view = self
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_bg_vp.add_child(bg)
	_bg_full = bg
	_bg_patch = PatchClip.new()
	_bg_patch.make(self, false)
	_bg_patch.visible = false
	_bg_vp.add_child(_bg_patch)
	add_child(_bg_vp)
	var bgs := Sprite2D.new()
	bgs.texture = _bg_vp.get_texture()
	bgs.centered = false
	bgs.z_index = -1
	add_child(bgs)
	_make_depth(R)
	_falls_root = Node2D.new()
	add_child(_falls_root)
	_fall_nodes.clear()
	for w in renderer.waterfalls:
		_add_fall(w)
	# 最初の1回を描き終わったら、全部を描く係は隠す（以後は描き直す係だけが描く）
	RenderingServer.frame_post_draw.connect(_hide_full, CONNECT_ONE_SHOT)
	_zone_layer = ZoneLayer.new()
	_zone_layer.view = self
	_zone_layer.visible = show_zones
	var zmat := ShaderMaterial.new()
	zmat.shader = ZoneDepth
	zmat.set_shader_parameter("depth_tex", depth_tex)
	_zone_layer.material = zmat
	add_child(_zone_layer)
	_sel_layer = SelectionLayer.new()
	_sel_layer.view = self
	add_child(_sel_layer)
	_build_batch()
	_grid_layer = GridLayer.new()
	_grid_layer.view = self
	_grid_layer.z_index = 2
	_grid_layer.visible = show_grid
	add_child(_grid_layer)
	_hp_layer = HpLayer.new()
	_hp_layer.view = self
	_hp_layer.z_index = 3
	add_child(_hp_layer)


# 深度の絵を作る。背景と同じ大きさの、画面に出ない絵に一度だけ描く
func _bg_size(R: int) -> Vector2i:
	var m = sim.map
	var diag: int = m.width + m.height + 4 * R
	return Vector2i(diag * ts.tile_w / 2 + 4, int(off.y) + diag * ts.tile_h / 2 + 32)


func _make_depth(R: int) -> void:
	var size := _bg_size(R)
	_depth_vp = SubViewport.new()
	_depth_vp.size = size
	_depth_vp.transparent_bg = true
	_depth_vp.disable_3d = true
	_depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_depth_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var dn := DepthNode.new()
	dn.view = self
	var mat := ShaderMaterial.new()
	mat.shader = DepthWrite
	dn.material = mat
	_depth_vp.add_child(dn)
	_depth_full = dn
	_depth_patch = PatchClip.new()
	_depth_patch.make(self, true)
	_depth_patch.visible = false
	_depth_vp.add_child(_depth_patch)
	add_child(_depth_vp)
	depth_tex = _depth_vp.get_texture()


# ---- まとめて描く仕組みの準備 ----
# 1) 絵を全部1枚のアトラスに詰める（兵種×陣営のチップ・足元の影・飾り・オブジェクト）
# 2) C++ の SpriteBatcher に「どの絵がアトラスのどこか」と、動かない物（飾り・オブジェクト）の位置を教える
# 3) MultiMesh を2つ作る（絵の四角用・体力バー用）
func _build_batch() -> void:
	batcher = ClassDB.instantiate("SpriteBatcher")
	batcher.set_battle(sim.native)
	batcher.set_projection(off, ts.tile_w / 2.0, ts.tile_h / 2.0, float(step), renderer.DEPTH_BIAS)
	var corners := PackedFloat32Array()
	corners.resize(sim.map.width * sim.map.height * 4)
	for y in sim.map.height:
		for x in sim.map.width:
			var hs: Array = renderer.corners_of(Vector2i(x, y))
			var b: int = (y * sim.map.width + x) * 4
			for k in 4:
				corners[b + k] = hs[k]
	batcher.set_ground(sim.map.width, sim.map.height, corners)
	# 詰める絵の一覧：[画像, 足元の点]
	var images: Array = []
	var unit_slot := PackedInt32Array()          # 兵種 × 2 + 陣営 → images の番号
	for ti in sim.types.size():
		var chip: Dictionary = sim.types[ti]["chip"]
		for tm in 2:
			if chip.has("image"):
				unit_slot.append(images.size())
				images.append([TilesetRes.load_png(String(chip["image"]) % tm), Vector2(float(chip["foot_x"]), float(chip["foot_y"]))])
			else:
				unit_slot.append(-1)
	var shadow_slot := images.size()
	var simg := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 32:
			var d := Vector2((x + 0.5 - 16) / 16.0, (y + 0.5 - 8) / 8.0).length()
			simg.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * 3.0, 0.0, 1.0)))
	images.append([simg, Vector2(16, 8)])
	var deco_slot := _deco_slot
	deco_slot.clear()
	for id in ts.decos:
		deco_slot[id] = images.size()
		images.append([ts.decos[id]["image"], ts.decos[id]["foot"]])
	var obj_slot := _obj_slot
	obj_slot.clear()
	for ob in sim.map.objects:
		var path := String(ob["def"]["image"])
		if not obj_slot.has(path):
			obj_slot[path] = images.size()
			images.append([TilesetRes.load_png(path), Vector2(ob["def"]["foot"][0], ob["def"]["foot"][1])])
	# 棚に並べるように詰める（横幅 1024、高さは足りるだけ）
	var aw := 1024
	var x0 := 1
	var y0 := 1
	var row_h := 0
	var places: Array[Vector2i] = []
	for e in images:
		var im: Image = e[0]
		if x0 + im.get_width() + 1 > aw:
			x0 = 1
			y0 += row_h + 1
			row_h = 0
		places.append(Vector2i(x0, y0))
		x0 += im.get_width() + 1
		row_h = maxi(row_h, im.get_height())
	var ah := y0 + row_h + 1
	var atlas_img := Image.create_empty(aw, ah, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))
	var kind_of := _kind_of
	kind_of.clear()
	for k in images.size():
		var im: Image = images[k][0]
		im.convert(Image.FORMAT_RGBA8)
		atlas_img.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), places[k])
		var uv := Rect2(Vector2(places[k]) / Vector2(aw, ah), Vector2(im.get_size()) / Vector2(aw, ah))
		kind_of.append(batcher.add_kind(uv, Vector2(im.get_size()), images[k][1]))
	_atlas = ImageTexture.create_from_image(atlas_img)
	var uk := PackedInt32Array()
	for slot in unit_slot:
		uk.append(kind_of[slot] if slot >= 0 else -1)
	batcher.set_unit_kinds(uk)
	batcher.set_shadow_kind(kind_of[shadow_slot])
	_add_statics()
	# MultiMesh（絵の四角）
	_sprite_mm = _make_multimesh(batcher.capacity())
	var smi := MultiMeshInstance2D.new()
	smi.multimesh = _sprite_mm
	smi.texture = _atlas
	var smat := ShaderMaterial.new()
	smat.shader = SpriteBatch
	smat.set_shader_parameter("depth_tex", depth_tex)
	smat.set_shader_parameter("ghost0", TEAM_COLORS[0].lightened(0.5))
	smat.set_shader_parameter("ghost1", TEAM_COLORS[1].lightened(0.5))
	smi.material = smat
	add_child(smi)
	# MultiMesh（体力バー）：絵なしで、四角の色をそのまま塗る
	_bar_mm = _make_multimesh(batcher.bar_capacity())
	var bmi := MultiMeshInstance2D.new()
	bmi.multimesh = _bar_mm
	bmi.z_index = 3
	add_child(bmi)


# 動かない物（飾り・オブジェクト）を SpriteBatcher に登録する。地形が変わったら全部入れ直す
func _add_statics() -> void:
	batcher.clear_statics()
	for d in renderer.decos:
		var info: Dictionary = ts.decos[d["id"]]
		var p: Vector2 = d["pos"]
		var at: Vector2 = world(p.x, p.y, renderer.ground_at(p.x, p.y)) - info["foot"]
		batcher.add_static(_kind_of[_deco_slot[d["id"]]], at, p.x + p.y, 0.3)
	for ob in sim.map.objects:
		var def: Dictionary = ob["def"]
		var anchor: Array = def.get("anchor", [0.5, 0.5])
		var p := Vector2(float(ob["x"]) + float(anchor[0]) + float(ob["dx"]), float(ob["y"]) + float(anchor[1]) + float(ob["dy"]))
		var at := world(p.x, p.y, renderer.ground_at(p.x, p.y)) - Vector2(def["foot"][0], def["foot"][1])
		# 足元の手前の角まで隠れないよう、占めるマスの広さぶん余裕をとる
		var mx := 0
		var my := 0
		for c in def.get("cells", [[0, 0]]):
			mx = maxi(mx, int(c[0]))
			my = maxi(my, int(c[1]))
		var margin: float = (mx + 1 - float(anchor[0])) + (my + 1 - float(anchor[1])) + 0.05
		batcher.add_static(_kind_of[_obj_slot[String(def["image"])]], at, p.x + p.y, margin)


func _make_multimesh(count: int) -> MultiMesh:
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	# 見える範囲の計算を省く（画面外の物はもともと C++ が入れない）
	mm.custom_aabb = AABB(Vector3(-1e6, -1e6, -1), Vector3(2e6, 2e6, 2))
	return mm


func draw_selection(node: Node2D) -> void:
	if selected.is_empty():
		return
	for sid in selected:
		if sim.squad_alive[sid] == 0:
			continue
		var col: Color = Color(1.0, 0.95, 0.4)
		for id in sim.squad_members[sid]:
			if sim.alive[id] == 0:
				continue
			var p: Vector2 = sim.pos[id]
			var g := world(p.x, p.y, renderer.ground_at(p.x, p.y))
			_ring(node, g, sim.radius[id] * ts.tile_w * 0.75, sim.radius[id] * ts.tile_h * 0.75, Color(col, 0.85))
		var lf := foot_of(sim.squad_leader[sid])
		# 行き先への線（1 = 移動、2 = 攻撃）
		var order: int = sim.squad_order[sid]
		if order == 1 or order == 2:
			var gpos: Vector2 = sim.squad_goal[sid]
			var gw := world(gpos.x, gpos.y, renderer.ground_at(gpos.x, gpos.y))
			var lc := Color(0.4, 1.0, 0.4, 0.8) if order == 1 else Color(1.0, 0.4, 0.3, 0.8)
			node.draw_dashed_line(lf, gw, lc, 1.0, 4.0)
			_ring(node, gw, 6, 3, lc)


func _ring(node: Node2D, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	node.draw_polyline(pts, col, 1.0)


# 地図の位置（マス単位）と高さ → 画面（背景画像の中）の位置
func world(cx: float, cy: float, h: float) -> Vector2:
	return renderer.proj(cx, cy, h) + off


# 画面（背景画像の中）の位置 → 地図の位置。高さがあるので、地面の高さを見ながら数回合わせ込む
func screen_to_map(wp: Vector2) -> Vector2:
	var h := 0.0
	var p := Vector2.ZERO
	for i in 6:
		var rel := wp - off + Vector2(0, h * step)
		var a := rel.x / (ts.tile_w / 2.0)       # x - y
		var b := rel.y / (ts.tile_h / 2.0)       # x + y
		p = Vector2((a + b) * 0.5, (b - a) * 0.5)
		var c := Vector2(clampf(p.x, 0.0, sim.map.width - 0.01), clampf(p.y, 0.0, sim.map.height - 0.01))
		h = renderer.ground_at(c.x, c.y)
	return p


func map_center() -> Vector2:
	return world(sim.map.width * 0.5, sim.map.height * 0.5, 0)


func set_zones(v: bool) -> void:
	show_zones = v
	if _zone_layer:
		_zone_layer.visible = v


func effect_color(id: String) -> Color:
	var d: Dictionary = effect_defs.get(id, {})
	return Color(String(d.get("color", "#ffffff")))


func set_grid(v: bool) -> void:
	show_grid = v
	if _grid_layer:
		_grid_layer.visible = v
		_grid_layer.queue_redraw()


# 計算の1刻みのあとに呼ぶ。当たったユニットを光らせ、攻撃の線を出す（C++ の SpriteBatcher が出来事を直接読む）
# ---------- 地形が途中で変わったとき ----------
func _hide_full() -> void:
	if is_instance_valid(_bg_full):
		_bg_full.visible = false
		_depth_full.visible = false


func _add_fall(w: Dictionary) -> void:
	var n := WaterfallNode.new()
	n.view = self
	n.info = w
	var q: PackedVector2Array = w["pts"]
	var mat := ShaderMaterial.new()
	mat.shader = WaterfallDepth
	mat.set_shader_parameter("depth_tex", depth_tex)
	mat.set_shader_parameter("edge", Vector4(q[0].x, w["da"], q[1].x, w["db"]))
	n.material = mat
	_falls_root.add_child(n)
	_fall_nodes.append(n)


# 変わったマスを受け取る（何刻みぶんかたまってから、1フレームに1回まとめて描き直す）
func terrain_changed(cells: Array) -> void:
	for c in cells:
		_pending_cells[c] = true


func _apply_terrain_changes() -> void:
	if _pending_cells.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	# 変わったマスを「つながったかたまり」ごとに分け、1フレームには1かたまりだけ描き直す。
	# 離れた2か所（川と丘など）を1つの大きな四角で描き直さないように。残りは次のフレームに回す
	var keys: Array = _pending_cells.keys()
	keys.sort()
	var cells: Array = [keys[0]]
	_pending_cells.erase(keys[0])
	var qi := 0
	while qi < cells.size():
		var c: Vector2i = cells[qi]
		qi += 1
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var n: Vector2i = c + Vector2i(dx, dy)
				if _pending_cells.has(n):
					_pending_cells.erase(n)
					cells.append(n)
	var b := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		b = b.expand(c).expand(c + Vector2i.ONE)
	var all := Rect2i(0, 0, sim.map.width, sim.map.height)
	var before := renderer.screen_rect(b.grow(2).intersection(all), off)
	var tq := Time.get_ticks_usec()
	var r2 := renderer.update_cells(cells)
	var t_upd := (Time.get_ticks_usec() - tq) / 1000.0
	var after := renderer.screen_rect(r2, off)
	var scr := before.merge(after).grow(2)
	_patch_rect = scr if not _patch_rect.has_area() else _patch_rect.merge(scr)
	# 滝：範囲の中のものを作り直す
	var keep: Array = []
	for n in _fall_nodes:
		var w: Dictionary = n.info
		if r2.has_point(Vector2i(w["x"], w["y"])):
			n.queue_free()
		else:
			keep.append(n)
	_fall_nodes = keep
	for w in renderer.collect_waterfalls_rect(off, r2):
		_add_fall(w)
	# ユニットの足元の高さ（C++ 側が持っている角の高さ）
	var corners := PackedFloat32Array()
	corners.resize(r2.size.x * r2.size.y * 4)
	var k := 0
	for y in range(r2.position.y, r2.end.y):
		for x in range(r2.position.x, r2.end.x):
			var hs: Array = renderer.corners_of(Vector2i(x, y))
			for j in 4:
				corners[k] = hs[j]
				k += 1
	batcher.set_ground_rect(r2.position.x, r2.position.y, r2.size.x, r2.size.y, corners)
	_add_statics()
	if minimap != null:
		minimap.update_cells(r2)
	if show_grid:
		_grid_layer.queue_redraw()
	# 背景と深度の絵の、変わった四角だけを描き直す
	_bg_patch.show_rect(_patch_rect)
	_depth_patch.show_rect(_patch_rect)
	_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_patch_rect = Rect2()
	patch_ms = (Time.get_ticks_usec() - t0) / 1000.0
	patch_count += 1
	last_info = "マス %d 範囲 %s 地形の作り直し %.1f ms 四角 %s" % [cells.size(), r2, t_upd, _bg_patch.size]


# 四角 rect（背景の絵の座標）に重なるマスだけを、全体を描くときと同じ順番（外周 → 地図、奥から手前）で描く
func draw_patch(canvas: CanvasItem, rect: Rect2, depth: bool) -> void:
	var m = sim.map
	var R: int = renderer.ring
	var hw := ts.tile_w / 2.0
	var hh := ts.tile_h / 2.0
	var maxh := 0.0
	for v in m.heights:
		maxh = maxf(maxh, float(v))
	# 画面の x = (x - y) * hw + off.x、画面の y = (x + y) * hh + off.y - 高さ * step
	var u0 := floori((rect.position.x - off.x) / hw) - 2
	var u1 := ceili((rect.end.x - off.x) / hw) + 2
	var d0 := floori((rect.position.y - off.y + renderer.BASE_H * step) / hh) - 4
	var d1 := ceili((rect.end.y - off.y + maxh * step) / hh) + 2
	renderer.depth_mode = depth
	for pass_i in 2:
		for d in range(maxi(d0, -2 * R), mini(d1, m.width + m.height + 2 * R - 1) + 1):
			# u = x - y、d = x + y → x = (d + u) / 2（d と u の偶奇がそろう所だけ）
			for u in range(u0, u1 + 1):
				if posmod(d + u, 2) != 0:
					continue
				var x := (d + u) / 2
				var y := d - x
				var inside: bool = x >= 0 and y >= 0 and x < m.width and y < m.height
				if pass_i == 0:
					if inside or x < -R or y < -R or x >= m.width + R or y >= m.height + R:
						continue
					renderer.draw_ring_cell(canvas, Vector2i(x, y), off)
				elif inside:
					renderer.draw_cell(canvas, Vector2i(x, y), off)
	renderer.depth_mode = false


func on_step() -> void:
	batcher.consume_events()


func advance(delta: float) -> void:
	_apply_terrain_changes()
	anim_time += delta
	_hp_layer.queue_redraw()
	# 描く物を C++ で集めて、MultiMesh に詰める
	var sel := PackedInt32Array()
	for sid in selected:
		sel.append(sid)
	batcher.set_selected(sel)
	batcher.set_all_bars(show_zones)
	var t0 := Time.get_ticks_usec()
	batcher.update(cull_rect, delta, _sprite_mm.get_rid(), _bar_mm.get_rid())
	sprite_ms = sprite_ms * 0.9 + (Time.get_ticks_usec() - t0) / 1000.0 * 0.1


# ユニット i の足元の画面上の位置（飛ぶユニットは少し浮かせる）
func foot_of(i: int) -> Vector2:
	var p: Vector2 = sim.pos[i]
	var lift := 14.0 if sim.fly[i] == 1 else 0.0
	return world(p.x, p.y, renderer.ground_at(p.x, p.y)) - Vector2(0, lift)


func body_center(i: int) -> Vector2:
	var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
	return foot_of(i) - Vector2(0, float(chip["h"]) * 0.45)


func draw_effects(node: Node2D, i: int) -> void:
	var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
	var foot := foot_of(i) - node.position
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var bits: int = sim.eff[i]
	var names: Array = []
	for b in sim.effect_names.size():
		if bits & (1 << b):
			names.append(sim.effect_names[b])
	for k in names.size():
		var p := Vector2(foot.x - (names.size() - 1) * 2.5 + k * 5.0, tl.y - 8)
		node.draw_circle(p, 2.2, Color(0, 0, 0, 0.7))
		node.draw_circle(p, 1.6, effect_color(String(names[k])))
