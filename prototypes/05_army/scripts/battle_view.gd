# 戦闘の表示（クォータービュー・本当の傾斜）。計算（battle_sim）の状態を読んで描くだけ。
#
# 描く順番の考え方
#  - 地形はすべて背景としていちばん下に描く
#  - 同時に、地形の「深度の絵」（画面の各点に見えている地面の奥行き＝地図の x + y）を1枚作っておく
#  - ユニット・飾り・オブジェクトは「SpriteLayer」1つがまとめて描く（試作05で軽くした所）
#      ・画面に映っている物だけを集め、奥（x + y が小さい）から手前へ並べ替えて描く
#      ・全部が同じシェーダー（sprite_depth）を使う。1体ごとの違い（奥行き・陣営・光る・影）は
#        描くときの色の値に詰めて渡すので、1体ごとに設定を作らずに済み、まとめて描ける
#      ・画素ごとに深度の絵と比べ、地形の方が手前なら隠す（ユニットは薄い影絵で見せる）
#  - ユニットや飾りは、斜面の高さに沿って上下する
extends Node2D

const SlopeRenderer := preload("res://scripts/slope_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const DepthWrite := preload("res://shaders/depth_write.gdshader")
const SpriteDepth := preload("res://shaders/sprite_depth.gdshader")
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
var _sprites: SpriteLayer
var _sel_layer: SelectionLayer
var cull_rect := Rect2(-1e9, -1e9, 2e9, 2e9)   # 画面に映っている範囲（main が毎フレーム入れる）
var selected := {}                              # 選んでいる部隊の id → true（main が入れる）
var _flash := PackedFloat32Array()              # ユニットごとの、当たって光る残り時間
var _shadow_tex: ImageTexture
var sprite_ms := 0.0                            # 測定用：ユニットなどを描く命令を作るのにかかった時間
# 動かない物（飾り・オブジェクト）：画像・描く四角・奥行き・余裕
var _st_tex: Array = []
var _st_rect: Array[Rect2] = []
var _st_depth := PackedFloat32Array()
var _st_margin := PackedFloat32Array()
var _fx_layer: FxLayer
var _grid_layer: GridLayer
var _hp_layer: HpLayer
var _zone_layer: ZoneLayer
var show_zones := false     # 影響範囲と効果の印は、プレイ中は見せない（[Z] で確認用に出す）
var effect_defs := {}        # 効果の定義（effects.json）。main が setup の前に入れる
var _depth_vp: SubViewport
var _bg_vp: SubViewport
var depth_tex: Texture2D
var chip_tex := {}          # "兵種:陣営" → Texture2D（仮のチップ画像）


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


# ユニット・飾り・オブジェクトをまとめて描く
class SpriteLayer extends Node2D:
	var view
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var t0 := Time.get_ticks_usec()
		view.draw_sprites(self)
		view.sprite_ms = view.sprite_ms * 0.9 + (Time.get_ticks_usec() - t0) / 1000.0 * 0.1


class FxLayer extends Node2D:
	var fx: Array = []
	var view
	func _draw() -> void:
		var cull: Rect2 = view.cull_rect
		for f in fx:
			if not cull.has_point(f["to"]):
				continue
			var col := Color(1, 1, 0.6, 0.9) if f["high"] else Color(1, 1, 1, 0.85)
			if f["ranged"]:
				var mid: Vector2 = (f["from"] + f["to"]) * 0.5 + Vector2(0, -18)
				draw_polyline(PackedVector2Array([f["from"], mid, f["to"]]), col, 1.0)
			else:
				draw_line(f["from"], f["to"], col, 2.0)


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


# 体力のバー（地形に隠れていても見えるよう、いちばん上に描く）。減ったユニットと、選んだ部隊だけ
class HpLayer extends Node2D:
	var view
	func _draw() -> void:
		var cull: Rect2 = view.cull_rect
		for u in view.sim.units:
			if not u.alive:
				continue
			if u.hp >= u.max_hp and not view.selected.has(u.squad_id) and not view.show_zones:
				continue
			if cull.has_point(view.foot_of(u)):
				view.draw_hp(self, u)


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
	off = Vector2((sim.map.height + 2 * R) * ts.tile_w / 2, 2 * R * ts.tile_h / 2 + maxh * step + 16)
	renderer.collect_waterfalls(off)
	# 背景（地形）は画面に出ない絵に一度だけ描いて、それを1枚の画像として表示する
	# （何万もの三角形を毎フレーム処理しないで済む）
	var bg_size := _bg_size(R)
	_bg_vp = SubViewport.new()
	_bg_vp.size = bg_size
	_bg_vp.transparent_bg = true
	_bg_vp.disable_3d = true
	_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bg := BgNode.new()
	bg.view = self
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_bg_vp.add_child(bg)
	add_child(_bg_vp)
	var bgs := Sprite2D.new()
	bgs.texture = _bg_vp.get_texture()
	bgs.centered = false
	bgs.z_index = -1
	add_child(bgs)
	_make_depth(R)
	var falls := Node2D.new()
	add_child(falls)
	for w in renderer.waterfalls:
		var n := WaterfallNode.new()
		n.view = self
		n.info = w
		var q: PackedVector2Array = w["pts"]
		var mat := ShaderMaterial.new()
		mat.shader = WaterfallDepth
		mat.set_shader_parameter("depth_tex", depth_tex)
		mat.set_shader_parameter("edge", Vector4(q[0].x, w["da"], q[1].x, w["db"]))
		n.material = mat
		falls.add_child(n)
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
	_collect_statics()
	_load_chips()
	_flash.resize(sim.units.size())
	_flash.fill(0.0)
	_sprites = SpriteLayer.new()
	_sprites.view = self
	var smat := ShaderMaterial.new()
	smat.shader = SpriteDepth
	smat.set_shader_parameter("depth_tex", depth_tex)
	smat.set_shader_parameter("ghost0", TEAM_COLORS[0].lightened(0.5))
	smat.set_shader_parameter("ghost1", TEAM_COLORS[1].lightened(0.5))
	_sprites.material = smat
	add_child(_sprites)
	_grid_layer = GridLayer.new()
	_grid_layer.view = self
	_grid_layer.z_index = 2
	_grid_layer.visible = show_grid
	add_child(_grid_layer)
	_hp_layer = HpLayer.new()
	_hp_layer.view = self
	_hp_layer.z_index = 3
	add_child(_hp_layer)
	_fx_layer = FxLayer.new()
	_fx_layer.view = self
	_fx_layer.z_index = 4
	add_child(_fx_layer)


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
	var dn := DepthNode.new()
	dn.view = self
	var mat := ShaderMaterial.new()
	mat.shader = DepthWrite
	dn.material = mat
	_depth_vp.add_child(dn)
	add_child(_depth_vp)
	depth_tex = _depth_vp.get_texture()


# 動かない物（地形からまいた飾りと、地図に置いたオブジェクト）を集めておく
var _object_tex := {}


func _collect_statics() -> void:
	_st_tex.clear()
	_st_rect.clear()
	_st_depth.clear()
	_st_margin.clear()
	for d in renderer.decos:
		var info: Dictionary = ts.decos[d["id"]]
		var p: Vector2 = d["pos"]
		var tex: Texture2D = info["texture"]
		var at: Vector2 = world(p.x, p.y, renderer.ground_at(p.x, p.y)) - info["foot"]
		_add_static(tex, Rect2(at, tex.get_size()), p.x + p.y, 0.3)
	for ob in sim.map.objects:
		var def: Dictionary = ob["def"]
		var path := String(def["image"])
		if not _object_tex.has(path):
			_object_tex[path] = ImageTexture.create_from_image(TilesetRes.load_png(path))
		var tex: Texture2D = _object_tex[path]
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
		_add_static(tex, Rect2(at, tex.get_size()), p.x + p.y, margin)
	# 足元の影の画像（白いだ円。色はシェーダーで黒くする）
	var img := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 32:
			var d := Vector2((x + 0.5 - 16) / 16.0, (y + 0.5 - 8) / 8.0).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * 3.0, 0.0, 1.0)))
	_shadow_tex = ImageTexture.create_from_image(img)


func _add_static(tex: Texture2D, r: Rect2, depth: float, margin: float) -> void:
	_st_tex.append(tex)
	_st_rect.append(r)
	_st_depth.append(depth)
	_st_margin.append(margin)


func _load_chips() -> void:
	chip_tex.clear()
	for u in sim.units:
		var chip: Dictionary = u.t["chip"]
		var key := "%s:%d" % [u.type_id, u.team]
		if chip.has("image") and not chip_tex.has(key):
			var img := TilesetRes.load_png(String(chip["image"]) % u.team)
			chip_tex[key] = ImageTexture.create_from_image(img)


# 描くときの色に、奥行き・種類・陣営・光る・余裕を詰める（sprite_depth シェーダーが読み戻す）
#  r = 奥行きの整数部分 / 255、g = 奥行きの小数部分、b = (種類×4 + 陣営×2 + 光る) / 16、a = 余裕 / 4
#  種類：0 = ユニット（隠れた所は影絵）、1 = 飾り・オブジェクト（隠れた所は描かない）、2 = 足元の影
func _pack(depth: float, kind: int, team: int, flash: bool, margin: float) -> Color:
	var d := depth + renderer.DEPTH_BIAS
	var code := kind * 4 + team * 2 + (1 if flash else 0)
	return Color(floorf(d) / 255.0, d - floorf(d), (code + 0.5) / 16.0, clampf(margin / 4.0, 0.0, 1.0))


func draw_sprites(node: Node2D) -> void:
	var cull := cull_rect
	var keys := PackedInt64Array()
	var ns := _st_tex.size()
	for i in ns:
		if cull.intersects(_st_rect[i]):
			keys.append((int(_st_depth[i] * 64.0) << 24) | i)
	var units: Array = sim.units
	for u in units:
		if not u.alive:
			continue
		var f := foot_of(u)
		if f.x < cull.position.x - 64 or f.x > cull.end.x + 64 or f.y < cull.position.y - 32 or f.y > cull.end.y + 140:
			continue
		keys.append((int((u.pos.x + u.pos.y) * 64.0) << 24) | (ns + u.id))
	keys.sort()
	for k in keys:
		var i := int(k & 0xFFFFFF)
		if i < ns:
			node.draw_texture_rect(_st_tex[i], _st_rect[i], false, _pack(_st_depth[i], 1, 0, false, _st_margin[i]))
			continue
		var u = units[i - ns]
		var depth: float = u.pos.x + u.pos.y
		var chip: Dictionary = u.t["chip"]
		var ground := world(u.pos.x, u.pos.y, renderer.ground_at(u.pos.x, u.pos.y))
		var sw: float = u.radius * ts.tile_w * 1.41
		var sh: float = u.radius * ts.tile_h * 1.41
		node.draw_texture_rect(_shadow_tex, Rect2(ground - Vector2(sw, sh) * 0.5, Vector2(sw, sh)), false, _pack(depth, 2, u.team, false, 0.5 + u.radius))
		var foot := foot_of(u)
		var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
		var rect := Rect2(tl, Vector2(float(chip["w"]), float(chip["h"])))
		var col := _pack(depth, 0, u.team, _flash[u.id] > 0.0, 0.5)
		var tex: Texture2D = chip_tex["%s:%d" % [u.type_id, u.team]]
		# 画面上で左向きなら、足元を通る縦の線で鏡に映して描く
		if u.facing.x - u.facing.y < 0.0:
			node.draw_set_transform(Vector2(2.0 * foot.x, 0), 0.0, Vector2(-1, 1))
			node.draw_texture_rect(tex, rect, false, col)
			node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			node.draw_texture_rect(tex, rect, false, col)


func draw_selection(node: Node2D) -> void:
	if selected.is_empty():
		return
	for sid in selected:
		var sq = sim.squads[sid]
		if not sq.alive:
			continue
		var col: Color = Color(1.0, 0.95, 0.4)
		for id in sq.members:
			var u = sim.units[id]
			if not u.alive:
				continue
			var g := world(u.pos.x, u.pos.y, renderer.ground_at(u.pos.x, u.pos.y))
			_ring(node, g, u.radius * ts.tile_w * 0.75, u.radius * ts.tile_h * 0.75, Color(col, 0.85))
		var leader = sim.units[sq.leader_id]
		var lf := foot_of(leader)
		# 行き先への線
		if sq.order == "move" or sq.order == "attack":
			var gpos: Vector2 = sq.goal
			var gw := world(gpos.x, gpos.y, renderer.ground_at(gpos.x, gpos.y))
			var lc := Color(0.4, 1.0, 0.4, 0.8) if sq.order == "move" else Color(1.0, 0.4, 0.3, 0.8)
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


const MAX_FX := 300


func on_events(events: Array) -> void:
	for e in events:
		if e["type"] == "hit":
			var a = sim.get_unit(e["from"])
			var b = sim.get_unit(e["to"])
			_flash[b.id] = 0.12
			if _fx_layer.fx.size() < MAX_FX:
				_fx_layer.fx.append({"from": body_center(a), "to": body_center(b), "ttl": 0.25 if e["ranged"] else 0.12, "ranged": e["ranged"], "high": e["high"]})


func advance(delta: float) -> void:
	anim_time += delta
	for f in _fx_layer.fx:
		f["ttl"] -= delta
	_fx_layer.fx = _fx_layer.fx.filter(func(f): return f["ttl"] > 0.0)
	_fx_layer.queue_redraw()
	_hp_layer.queue_redraw()
	for i in _flash.size():
		if _flash[i] > 0.0:
			_flash[i] = maxf(0.0, _flash[i] - delta)


func foot_of(u) -> Vector2:
	var lift := 14.0 if u.fly else 0.0
	return world(u.pos.x, u.pos.y, renderer.ground_at(u.pos.x, u.pos.y)) - Vector2(0, lift)


func body_center(u) -> Vector2:
	var chip: Dictionary = u.t["chip"]
	return foot_of(u) - Vector2(0, float(chip["h"]) * 0.45)


func draw_hp(node: Node2D, u) -> void:
	var chip: Dictionary = u.t["chip"]
	var foot := foot_of(u) - node.position
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var w := float(chip["w"])
	var ratio: float = u.hp / u.max_hp
	var bw := maxf(12.0, w * 0.6)
	var bp := Vector2(foot.x - bw * 0.5, tl.y - 4)
	node.draw_rect(Rect2(bp, Vector2(bw, 2)), Color(0, 0, 0, 0.6))
	node.draw_rect(Rect2(bp, Vector2(bw * ratio, 2)), Color("#5ee05e") if ratio > 0.4 else Color("#e0c040"))
	if not show_zones:
		return
	var i := 0
	for e in u.effects:
		var p := Vector2(foot.x - (u.effects.size() - 1) * 2.5 + i * 5.0, tl.y - 8)
		node.draw_circle(p, 2.2, Color(0, 0, 0, 0.7))
		node.draw_circle(p, 1.6, effect_color(String(e)))
		i += 1
