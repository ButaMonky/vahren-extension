# 戦闘の表示。計算（battle_sim）の状態を読んで描くだけで、計算には口を出さない。
# 地図は map_renderer が行ごとの画像に焼き付けたものを並べる。
# 地図の行・飾り・ユニットをすべて「足元の位置」で並べ替えて描く（Yソート）ので、
# 手前のものが奥のものを正しく隠す（崖の裏や木の陰にユニットが隠れる）。
extends Node2D

const MapRenderer := preload("res://scripts/map_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const TEAM_COLORS := [Color("#3d7be0"), Color("#d8453b")]
const TEAM_DARK := [Color("#1d3f7a"), Color("#7a1f1a")]

var sim = null
var ts: TilesetRes
var renderer: MapRenderer
var show_grid := false
var anim_time := 0.0
var cell := 16
var hstep := 16
var _world: Node2D          # Yソートする入れ物
var _unit_nodes := {}       # ユニットID → UnitNode
var _fx_layer: FxLayer
var _grid_layer: GridLayer


# ---- 地図の1行 ----
class RowNode extends Node2D:
	var tex: Texture2D
	var offset_y := 0.0
	func _draw() -> void:
		draw_texture(tex, Vector2(0, offset_y))


# ---- 飾り（木など） ----
class DecoNode extends Node2D:
	var tex: Texture2D
	var foot := Vector2.ZERO
	var lift := 0.0
	func _draw() -> void:
		draw_texture(tex, -foot - Vector2(0, lift))


# ---- 滝（動く） ----
class WaterfallNode extends Node2D:
	var view
	var info := {}
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var ts: TilesetRes = view.ts
		var c: int = ts.cell
		var frame: int = int(view.anim_time * ts.waterfall_fps) % ts.waterfall_frames
		var h: int = info["h"]
		var hs: int = info["hs"]
		# このノードの位置はマスの上端（y*16）。滝の面は上面の下から段数ぶん
		for k in h - hs:
			var p := Vector2(0, c - h * c + c * k)
			draw_texture_rect_region(view.waterfall_tex, Rect2(p, Vector2(c, c)), Rect2(frame * c, 0, c, c))
		# 落ちた先のしぶき
		var base := Vector2(c * 0.5, c - hs * c + c * 0.15)
		for i in 3:
			var a: float = view.anim_time * 6.0 + i * 2.1
			draw_circle(base + Vector2(sin(a) * 5.0, cos(a * 1.3) * 1.5), 2.5 - i * 0.5, Color(0.9, 0.98, 1.0, 0.75))


# ---- ユニット（仮の図形の絵） ----
class UnitNode extends Node2D:
	var view
	var u
	var flash := 0.0
	func _draw() -> void:
		view.draw_unit(self, u, flash)


# ---- 攻撃の線など。いちばん上に描く ----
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


class GridLayer extends Node2D:
	var view
	func _draw() -> void:
		var m = view.sim.map
		var c: int = view.cell
		for y in m.height:
			for x in m.width:
				var h: int = m.h_at(Vector2i(x, y))
				draw_rect(Rect2(x * c, y * c - h * view.hstep, c, c), Color(0, 0, 0, 0.18), false, 1.0)


var waterfall_tex: Texture2D


func setup(p_sim, p_ts: TilesetRes) -> void:
	sim = p_sim
	ts = p_ts
	cell = int(sim.rules["cell_px"])
	hstep = int(sim.rules["height_px"])
	for ch in get_children():
		ch.queue_free()
	_unit_nodes.clear()
	renderer = MapRenderer.new()
	renderer.bake(sim.map, ts)
	waterfall_tex = ImageTexture.create_from_image(ts.waterfall)
	_world = Node2D.new()
	_world.y_sort_enabled = true
	add_child(_world)
	# 地図の行：位置は行の上端。焼いた画像はそこから max_h 段ぶん上に始まる
	for y in renderer.rows.size():
		var r := RowNode.new()
		r.tex = renderer.rows[y]
		r.offset_y = -renderer.max_h * cell
		r.position = Vector2(0, y * cell - 0.01)
		_world.add_child(r)
	for w in renderer.waterfalls:
		var n := WaterfallNode.new()
		n.view = self
		n.info = w
		n.position = Vector2(w["x"] * cell, w["y"] * cell)
		_world.add_child(n)
	for d in renderer.decos:
		var info: Dictionary = ts.decos[d["id"]]
		var n := DecoNode.new()
		n.tex = info["texture"]
		n.foot = info["foot"]
		n.lift = d["h"] * hstep
		n.position = d["pos"] * cell
		_world.add_child(n)
	for u in sim.units:
		var n := UnitNode.new()
		n.view = self
		n.u = u
		if u.move == "fly":
			n.z_index = 1
		_world.add_child(n)
		_unit_nodes[u.id] = n
	_grid_layer = GridLayer.new()
	_grid_layer.view = self
	_grid_layer.z_index = 2
	_grid_layer.visible = show_grid
	add_child(_grid_layer)
	_fx_layer = FxLayer.new()
	_fx_layer.z_index = 3
	add_child(_fx_layer)
	_sync_units()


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
	_sync_units()
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.flash = maxf(0.0, n.flash - delta)


func _sync_units() -> void:
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.visible = n.u.alive
		# ノードの位置は「地面の足元」（並べ替えの基準）。高さの分は描くときに持ち上げる
		n.position = n.u.pos * cell
		n.queue_redraw()


func lift_of(u) -> float:
	return sim.unit_height(u) * hstep + (14.0 if u.move == "fly" else 0.0)


func body_center(u) -> Vector2:
	var chip: Dictionary = u.t["chip"]
	return u.pos * cell - Vector2(0, lift_of(u) + float(chip["h"]) * 0.45)


# ユニットの仮の絵（ノードの中の座標で、足元が原点）
func draw_unit(node: Node2D, u, flash: float) -> void:
	var chip: Dictionary = u.t["chip"]
	var w := float(chip["w"])
	var hh := float(chip["h"])
	var ground := Vector2(0, -sim.unit_height(u) * hstep)
	var foot := Vector2(0, -lift_of(u))
	_ellipse(node, ground, u.radius * cell, u.radius * cell * 0.5, Color(0, 0, 0, 0.28))
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var col: Color = TEAM_COLORS[u.team]
	var dark: Color = TEAM_DARK[u.team]
	if flash > 0.0:
		col = Color.WHITE
	var flip := -1.0 if u.facing.x < 0 else 1.0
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
	var ratio: float = u.hp / float(u.t["hp"])
	var bw := maxf(12.0, w * 0.6)
	var bp := Vector2(-bw * 0.5, tl.y - 4)
	node.draw_rect(Rect2(bp, Vector2(bw, 2)), Color(0, 0, 0, 0.6))
	node.draw_rect(Rect2(bp, Vector2(bw * ratio, 2)), Color("#5ee05e") if ratio > 0.4 else Color("#e0c040"))


func _ellipse(node: Node2D, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	node.draw_colored_polygon(pts, color)
