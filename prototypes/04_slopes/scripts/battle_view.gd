# 戦闘の表示（クォータービュー・本当の傾斜）。計算（battle_sim）の状態を読んで描くだけ。
#
# 描く順番の考え方
#  - 地形はすべて背景としていちばん下に描く
#  - 同時に、地形の「深度の絵」（画面の各点に見えている地面の奥行き＝地図の x + y）を1枚作っておく
#  - ユニット・飾り・滝は地形の上に描くが、画素ごとに深度の絵と比べ、地形の方が手前なら隠す
#    （ユニットは隠れた部分を薄い影絵で見せる）。丘の陰や崖の裏に入ったときも、画素単位で正しく隠れる
#  - ユニットと飾りどうしは、奥（x + y が小さい）から手前へ並べ替えて描く
#  - ユニットや飾りは、斜面の高さに沿って上下する
extends Node2D

const SlopeRenderer := preload("res://scripts/slope_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const DepthWrite := preload("res://shaders/depth_write.gdshader")
const DepthTest := preload("res://shaders/depth_test.gdshader")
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
var _world: Node2D
var _unit_nodes := {}
var _fx_layer: FxLayer
var _grid_layer: GridLayer
var _hp_layer: HpLayer
var _zone_layer: ZoneLayer
var show_zones := false     # 影響範囲と効果の印は、プレイ中は見せない（[Z] で確認用に出す）
var effect_defs := {}        # 効果の定義（effects.json）。main が setup の前に入れる
var _depth_vp: SubViewport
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


# 位置は並べ替えの基準点。中身は draw_at（実際の描く位置）に描く
class SortedTex extends Node2D:
	var tex: Texture2D
	var draw_at := Vector2.ZERO
	func _draw() -> void:
		draw_texture(tex, draw_at - position)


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
		# 流れ落ちる白い筋（上の辺から下の辺へ動く）
		var t: float = view.anim_time
		for i in 6:
			var u := (float(i) + 0.5) / 6.0
			var a := pts[0].lerp(pts[1], u)
			var b := pts[3].lerp(pts[2], u)
			var k := fmod(t * 1.6 + i * 0.37, 1.0)
			var p1 := a.lerp(b, k)
			var p2 := a.lerp(b, minf(1.0, k + 0.35))
			draw_line(p1, p2, Color(0.92, 0.98, 1.0, 0.8), 1.0)
		# しぶき
		var foot := (pts[2] + pts[3]) * 0.5
		for i in 3:
			var aa: float = t * 6.0 + i * 2.1
			draw_circle(foot + Vector2(sin(aa) * 4.0, cos(aa * 1.3) * 1.0), 2.0 - i * 0.4, Color(0.9, 0.98, 1.0, 0.8))


class UnitNode extends Node2D:
	var view
	var u
	var flash := 0.0
	func _draw() -> void:
		view.draw_unit(self, u, flash)


class FxLayer extends Node2D:
	var fx: Array = []
	func _draw() -> void:
		for f in fx:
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
				# 範囲の縁（隣が範囲の外の辺）に線を引く
				var sides := [[0, 1, Vector2i(0, -1)], [1, 2, Vector2i(1, 0)], [2, 3, Vector2i(0, 1)], [3, 0, Vector2i(-1, 0)]]
				for sd in sides:
					if inside.has(c + sd[2]):
						continue
					var a: Vector2 = pts[sd[0]]
					var b: Vector2 = pts[sd[1]]
					var edge := Color(col, 0.9)
					draw_polygon(PackedVector2Array([a, b, b + Vector2(0, -1.5), a + Vector2(0, -1.5)]),
						PackedColorArray([edge, edge, edge, edge]), PackedVector2Array([uvs[sd[0]], uvs[sd[1]], uvs[sd[1]], uvs[sd[0]]]))


# 体力のバー（地形に隠れていても見えるよう、いちばん上に描く）
class HpLayer extends Node2D:
	var view
	func _draw() -> void:
		for u in view.sim.units:
			if u.alive:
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


var waterfall_tex: Array = []


func setup(p_sim, p_ts: TilesetRes) -> void:
	sim = p_sim
	ts = p_ts
	step = ts.step_px
	for ch in get_children():
		ch.queue_free()
	_unit_nodes.clear()
	renderer = SlopeRenderer.new()
	renderer.setup(sim.map, ts, int(sim.rules["max_step"]))
	var R: int = renderer.ring
	var maxh := 0
	for v in sim.map.heights:
		maxh = maxi(maxh, v)
	off = Vector2((sim.map.height + 2 * R) * ts.tile_w / 2, 2 * R * ts.tile_h / 2 + maxh * step + 16)
	renderer.collect_waterfalls(off)
	var bg := BgNode.new()
	bg.view = self
	bg.z_index = -1
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(bg)
	_make_depth(R)
	# 滝（地形の一部。深度の絵と比べて、手前の地形に隠れる所は描かない）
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
	_world = Node2D.new()
	_world.y_sort_enabled = true
	add_child(_world)
	for d in renderer.decos:
		var info: Dictionary = ts.decos[d["id"]]
		var n := SortedTex.new()
		n.tex = info["texture"]
		var p: Vector2 = d["pos"]
		var gh: float = renderer.ground_at(p.x, p.y)
		n.draw_at = world(p.x, p.y, gh) - info["foot"]
		n.position = Vector2(world(p.x, p.y, 0).x, sort_key(p.x - 0.5, p.y - 0.5, gh))
		n.material = _depth_material(p.x + p.y, 1, Color.WHITE, 0.3)
		_world.add_child(n)
	_add_objects()
	for u in sim.units:
		var n := UnitNode.new()
		n.view = self
		n.u = u
		if u.move == "fly":
			n.z_index = 1
		n.material = _depth_material(u.pos.x + u.pos.y, 0, TEAM_COLORS[u.team].lightened(0.5), 0.5)
		_world.add_child(n)
		_unit_nodes[u.id] = n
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
	_fx_layer.z_index = 4
	add_child(_fx_layer)
	_load_chips()
	_sync_units()


# 深度の絵を作る。背景と同じ大きさの、画面に出ない絵に一度だけ描く
func _make_depth(R: int) -> void:
	var m = sim.map
	var diag: int = m.width + m.height + 4 * R
	var size := Vector2i(diag * ts.tile_w / 2 + 4, int(off.y) + diag * ts.tile_h / 2 + 32)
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


func _depth_material(d: float, mode: int, ghost: Color, margin: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DepthTest
	mat.set_shader_parameter("depth_tex", depth_tex)
	mat.set_shader_parameter("depth", d + renderer.DEPTH_BIAS)
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("ghost", ghost)
	mat.set_shader_parameter("margin", margin)
	return mat


# 地図に置かれたオブジェクト（城壁・家・木など）。ユニットと同じく奥から手前へ並べて描き、
# 手前の地形に隠れる所は描かない
var _object_tex := {}


func _add_objects() -> void:
	for ob in sim.map.objects:
		var def: Dictionary = ob["def"]
		var path := String(def["image"])
		if not _object_tex.has(path):
			_object_tex[path] = ImageTexture.create_from_image(TilesetRes.load_png(path))
		var anchor: Array = def.get("anchor", [0.5, 0.5])
		var p := Vector2(float(ob["x"]) + float(anchor[0]) + float(ob["dx"]), float(ob["y"]) + float(anchor[1]) + float(ob["dy"]))
		var gh: float = renderer.ground_at(p.x, p.y)
		var n := SortedTex.new()
		n.tex = _object_tex[path]
		n.draw_at = world(p.x, p.y, gh) - Vector2(def["foot"][0], def["foot"][1])
		n.position = Vector2(world(p.x, p.y, 0).x, sort_key(p.x - 0.5, p.y - 0.5, gh))
		# 足元の手前の角まで隠れないよう、占めるマスの広さぶん余裕をとる
		var cells: Array = def.get("cells", [[0, 0]])
		var mx := 0
		var my := 0
		for c in cells:
			mx = maxi(mx, int(c[0]))
			my = maxi(my, int(c[1]))
		var margin: float = (mx + 1 - float(anchor[0])) + (my + 1 - float(anchor[1])) + 0.05
		n.material = _depth_material(p.x + p.y, 1, Color.WHITE, margin)
		_world.add_child(n)


func _load_chips() -> void:
	chip_tex.clear()
	for u in sim.units:
		var chip: Dictionary = u.t["chip"]
		var key := "%s:%d" % [u.type_id, u.team]
		if chip.has("image") and not chip_tex.has(key):
			var img := TilesetRes.load_png(String(chip["image"]) % u.team)
			chip_tex[key] = ImageTexture.create_from_image(img)


# 地図の位置（マス単位）と高さ → 画面（背景画像の中）の位置
func world(cx: float, cy: float, h: float) -> Vector2:
	return renderer.proj(cx, cy, h) + off


# ユニットと飾りの並べ替えの基準（奥行き x + y の順。同じなら高い方を後に）
func sort_key(cx: float, cy: float, h: float) -> float:
	return (cx + cy + 1.0) * (ts.tile_h / 2.0) + h * 0.01 + off.y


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


func on_events(events: Array) -> void:
	for e in events:
		if e["type"] == "hit":
			var a = sim.get_unit(e["from"])
			var b = sim.get_unit(e["to"])
			_fx_layer.fx.append({"from": body_center(a), "to": body_center(b), "ttl": 0.25 if e["ranged"] else 0.12, "ranged": e["ranged"], "high": e["high"]})
			_unit_nodes[b.id].flash = 0.12


func advance(delta: float) -> void:
	anim_time += delta
	for f in _fx_layer.fx:
		f["ttl"] -= delta
	_fx_layer.fx = _fx_layer.fx.filter(func(f): return f["ttl"] > 0.0)
	_fx_layer.queue_redraw()
	_hp_layer.queue_redraw()
	_sync_units()
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.flash = maxf(0.0, n.flash - delta)


func _sync_units() -> void:
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.visible = n.u.alive
		var gh: float = renderer.ground_at(n.u.pos.x, n.u.pos.y)
		n.position = Vector2(world(n.u.pos.x, n.u.pos.y, 0).x, sort_key(n.u.pos.x - 0.5, n.u.pos.y - 0.5, gh))
		(n.material as ShaderMaterial).set_shader_parameter("depth", n.u.pos.x + n.u.pos.y + renderer.DEPTH_BIAS)
		n.queue_redraw()


func foot_of(u) -> Vector2:
	var lift := 14.0 if u.move == "fly" else 0.0
	return world(u.pos.x, u.pos.y, renderer.ground_at(u.pos.x, u.pos.y)) - Vector2(0, lift)


func body_center(u) -> Vector2:
	var chip: Dictionary = u.t["chip"]
	return foot_of(u) - Vector2(0, float(chip["h"]) * 0.45)


# ユニットの仮の絵。node の中の座標に直して描く
func draw_unit(node: Node2D, u, flash: float) -> void:
	var chip: Dictionary = u.t["chip"]
	var w := float(chip["w"])
	var hh := float(chip["h"])
	var ground := world(u.pos.x, u.pos.y, renderer.ground_at(u.pos.x, u.pos.y)) - node.position
	var foot := foot_of(u) - node.position
	# 足元の影＝戦場で占める広さ（ひし形の向きに合わせて横長）
	_ellipse(node, ground, u.radius * ts.tile_w * 0.5 * 1.41, u.radius * ts.tile_h * 0.5 * 1.41, Color(0, 0, 0, 0.28))
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var col: Color = TEAM_COLORS[u.team]
	var dark: Color = TEAM_DARK[u.team]
	if flash > 0.0:
		col = Color.WHITE
	# 画面上の向き：地図の向きを画面の向きに直して左右を決める
	var sf := Vector2(u.facing.x - u.facing.y, u.facing.x + u.facing.y)
	var flip := -1.0 if sf.x < 0 else 1.0
	var key := "%s:%d" % [u.type_id, u.team]
	if chip_tex.has(key):
		# 左向きは、足元を通る縦の線で鏡に映して描く（大きさをマイナスにした四角は位置がずれるため使わない）
		if flip < 0:
			node.draw_set_transform(Vector2(2.0 * foot.x, 0), 0.0, Vector2(-1, 1))
		node.draw_texture_rect(chip_tex[key], Rect2(tl, Vector2(w, hh)), false, Color(2.5, 2.5, 2.5) if flash > 0.0 else Color.WHITE)
		node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	match u.type_id:
		"boss":
			var body := Rect2(tl + Vector2(w * 0.12, hh * 0.28), Vector2(w * 0.76, hh * 0.68))
			node.draw_rect(body, col.darkened(0.15))
			node.draw_rect(body, dark, false, 2.0)
			node.draw_circle(tl + Vector2(w * 0.5, hh * 0.2), w * 0.17, col)
			node.draw_colored_polygon(PackedVector2Array([tl + Vector2(w * 0.34, hh * 0.1), tl + Vector2(w * 0.28, -hh * 0.04), tl + Vector2(w * 0.42, hh * 0.06)]), Color("#e0c050"))
			node.draw_colored_polygon(PackedVector2Array([tl + Vector2(w * 0.66, hh * 0.1), tl + Vector2(w * 0.72, -hh * 0.04), tl + Vector2(w * 0.58, hh * 0.06)]), Color("#e0c050"))
			node.draw_line(tl + Vector2(w * (0.5 + 0.45 * flip), hh * 0.3), tl + Vector2(w * (0.5 + 0.55 * flip), hh * 0.95), Color("#c9c9c9"), 4.0)
		"griffin":
			var c := tl + Vector2(w * 0.5, hh * 0.6)
			var flap := sin(anim_time * 12.0 + u.id) * 6.0
			node.draw_colored_polygon(PackedVector2Array([c, c + Vector2(-w * 0.55, -hh * 0.3 - flap), c + Vector2(-w * 0.15, hh * 0.1)]), col.lightened(0.2))
			node.draw_colored_polygon(PackedVector2Array([c, c + Vector2(w * 0.55, -hh * 0.3 - flap), c + Vector2(w * 0.15, hh * 0.1)]), col.lightened(0.2))
			_ellipse(node, c, w * 0.25, hh * 0.2, col)
			node.draw_circle(c + Vector2(w * 0.25 * flip, -hh * 0.15), w * 0.11, col.lightened(0.1))
		_:
			var body := Rect2(tl + Vector2(w * 0.28, hh * 0.38), Vector2(w * 0.44, hh * 0.55))
			node.draw_rect(body, col)
			node.draw_rect(body, dark, false, 1.0)
			node.draw_circle(tl + Vector2(w * 0.5, hh * 0.28), w * 0.14, Color("#f0d0b0") if flash <= 0.0 else Color.WHITE)
			if u.type_id == "archer":
				var bx := tl.x + w * (0.5 + 0.32 * flip)
				var a0 := -PI / 2 if flip > 0 else PI / 2
				node.draw_arc(Vector2(bx, tl.y + hh * 0.58), hh * 0.22, a0, a0 + PI, 8, Color("#8a5a2a"), 1.5)
			else:
				node.draw_line(tl + Vector2(w * (0.5 + 0.25 * flip), hh * 0.45), tl + Vector2(w * (0.5 + 0.45 * flip), hh * 0.2), Color("#d8d8d8"), 1.5)


func draw_hp(node: Node2D, u) -> void:
	var chip: Dictionary = u.t["chip"]
	var foot := foot_of(u) - node.position
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	_hp_bar(node, u, foot, tl, float(chip["w"]))
	# かかっている効果を、体力のバーの上に色の点で出す（確認用。[Z] のときだけ）
	if not show_zones:
		return
	var i := 0
	for e in u.effects:
		var p := Vector2(foot.x - (u.effects.size() - 1) * 2.5 + i * 5.0, tl.y - 8)
		node.draw_circle(p, 2.2, Color(0, 0, 0, 0.7))
		node.draw_circle(p, 1.6, effect_color(String(e)))
		i += 1


func _hp_bar(node: Node2D, u, foot: Vector2, tl: Vector2, w: float) -> void:
	var ratio: float = u.hp / float(u.t["hp"])
	var bw := maxf(12.0, w * 0.6)
	var bp := Vector2(foot.x - bw * 0.5, tl.y - 4)
	node.draw_rect(Rect2(bp, Vector2(bw, 2)), Color(0, 0, 0, 0.6))
	node.draw_rect(Rect2(bp, Vector2(bw * ratio, 2)), Color("#5ee05e") if ratio > 0.4 else Color("#e0c040"))


func _ellipse(node: Node2D, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	node.draw_colored_polygon(pts, color)
