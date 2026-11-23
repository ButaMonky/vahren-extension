# 戦闘の表示（クォータービュー）。計算（battle_sim）の状態を読んで描くだけ。
#
# 描く順番の考え方
#  - 地形はすべて背景の画像に焼いてあり、いちばん下に描く（平らな地面がユニットを隠すことは無い）
#  - ユニット・飾り・「前に重ねる地形（奥より高いマス）」だけを、奥から手前へ並べ替えて描く
#    並べ替えの基準 = (x + y) × 8 + 高さ × 12
#    高さを少し強めに効かせることで、崖の裏の低い所にいるユニットは崖に隠れ、
#    崖の上に立っているユニットは崖の上に描かれる
extends Node2D

const IsoRenderer := preload("res://scripts/iso_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const TEAM_COLORS := [Color("#3d7be0"), Color("#d8453b")]
const TEAM_DARK := [Color("#1d3f7a"), Color("#7a1f1a")]

var sim = null
var ts: TilesetRes
var renderer: IsoRenderer
var show_grid := false
var anim_time := 0.0
var step := 8
var sort_h := 12.0
var _world: Node2D
var _unit_nodes := {}
var _fx_layer: FxLayer
var _grid_layer: GridLayer
var _sil_layer: SilhouetteLayer
var chip_tex := {}          # "兵種:陣営" → Texture2D（仮のチップ画像）


class BgNode extends Node2D:
	var tex: Texture2D
	func _draw() -> void:
		draw_texture(tex, Vector2.ZERO)


# 位置は並べ替えの基準点。中身は draw_at（実際の描く位置）に描く
class SortedTex extends Node2D:
	var tex: Texture2D
	var draw_at := Vector2.ZERO
	func _draw() -> void:
		draw_texture(tex, draw_at - position)


class WaterfallNode extends Node2D:
	var view
	var info := {}
	var base := Vector2.ZERO
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var ts2: TilesetRes = view.ts
		var frame: int = int(view.anim_time * ts2.waterfall_fps) % ts2.waterfall_frames.size()
		var side: String = info["side"]
		var face: Texture2D = view.waterfall_tex[frame][side]
		var n: int = info["h"] - info["hn"]
		for k in n:
			draw_texture(face, base - position + Vector2(0, k * view.step))
		var foot: Vector2 = base - position + Vector2(8, n * view.step + (4 if side == "L" else 4))
		for i in 3:
			var a: float = view.anim_time * 6.0 + i * 2.1
			draw_circle(foot + Vector2(sin(a) * 4.0, cos(a * 1.3) * 1.0), 2.0 - i * 0.4, Color(0.9, 0.98, 1.0, 0.8))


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


# 地形の裏に隠れたユニットを、輪郭と薄い色で透かして見せる
class SilhouetteLayer extends Node2D:
	var view
	func _draw() -> void:
		for u in view.sim.units:
			if u.alive and view.is_hidden(u):
				view.draw_silhouette(self, u)


class GridLayer extends Node2D:
	var view
	func _draw() -> void:
		var m = view.sim.map
		for y in m.height:
			for x in m.width:
				var h: int = m.h_at(Vector2i(x, y))
				var pts := PackedVector2Array([
					view.world(x, y, h), view.world(x + 1, y, h), view.world(x + 1, y + 1, h), view.world(x, y + 1, h), view.world(x, y, h)])
				draw_polyline(pts, Color(0, 0, 0, 0.2), 1.0)


var waterfall_tex: Array = []


func setup(p_sim, p_ts: TilesetRes) -> void:
	sim = p_sim
	ts = p_ts
	step = ts.step_px
	sort_h = step * 1.5
	for ch in get_children():
		ch.queue_free()
	_unit_nodes.clear()
	renderer = IsoRenderer.new()
	renderer.bake(sim.map, ts)
	waterfall_tex.clear()
	for f in ts.waterfall_frames:
		waterfall_tex.append({"L": ImageTexture.create_from_image(f["L"]), "R": ImageTexture.create_from_image(f["R"])})
	var bg := BgNode.new()
	bg.tex = renderer.background
	bg.z_index = -1
	add_child(bg)
	_world = Node2D.new()
	_world.y_sort_enabled = true
	add_child(_world)
	for o in renderer.occluders:
		var n := SortedTex.new()
		n.tex = o["tex"]
		n.draw_at = Vector2(o["pos"])
		n.position = Vector2(n.draw_at.x, sort_key(o["x"] - 0.5, o["y"] - 0.5, o["h"]))
		_world.add_child(n)
	for w in renderer.waterfalls:
		var n := WaterfallNode.new()
		n.view = self
		n.info = w
		var x: int = w["x"]
		var y: int = w["y"]
		var h: int = w["h"]
		if w["side"] == "L":
			n.base = world(x, y + 1, h)
		else:
			n.base = world(x + 1, y + 1, h) - Vector2(0, ts.tile_h / 2)
		n.position = Vector2(n.base.x, sort_key(x - 0.5, y - 0.5, h) + 0.5)
		_world.add_child(n)
	for d in renderer.decos:
		var info: Dictionary = ts.decos[d["id"]]
		var n := SortedTex.new()
		n.tex = info["texture"]
		var p: Vector2 = d["pos"]
		n.draw_at = world(p.x, p.y, d["h"]) - info["foot"]
		n.position = Vector2(world(p.x, p.y, 0).x, sort_key(p.x - 0.5, p.y - 0.5, d["h"]))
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
	_sil_layer = SilhouetteLayer.new()
	_sil_layer.view = self
	_sil_layer.z_index = 3
	add_child(_sil_layer)
	_fx_layer = FxLayer.new()
	_fx_layer.z_index = 4
	add_child(_fx_layer)
	_load_chips()
	_sync_units()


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
	return renderer.proj(cx, cy, h) + Vector2(renderer.origin)


# 並べ替えの基準。ユニットはその位置で、前に重ねる地形はマスの一番奥の角で比べる
func sort_key(cx: float, cy: float, h: float) -> float:
	return (cx + cy + 1.0) * (ts.tile_h / 2.0) + h * sort_h + renderer.origin.y


func map_center() -> Vector2:
	return world(sim.map.width * 0.5, sim.map.height * 0.5, 0)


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
	_sil_layer.queue_redraw()
	_sync_units()
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.flash = maxf(0.0, n.flash - delta)


func _sync_units() -> void:
	for id in _unit_nodes:
		var n: UnitNode = _unit_nodes[id]
		n.visible = n.u.alive
		var h: int = sim.unit_height(n.u)
		n.position = Vector2(world(n.u.pos.x, n.u.pos.y, 0).x, sort_key(n.u.pos.x - 0.5, n.u.pos.y - 0.5, h))
		n.queue_redraw()


func foot_of(u) -> Vector2:
	var lift := 14.0 if u.move == "fly" else 0.0
	return world(u.pos.x, u.pos.y, sim.unit_height(u)) - Vector2(0, lift)


func body_center(u) -> Vector2:
	var chip: Dictionary = u.t["chip"]
	return foot_of(u) - Vector2(0, float(chip["h"]) * 0.45)


# ユニットの仮の絵。node の中の座標に直して描く
func draw_unit(node: Node2D, u, flash: float) -> void:
	var chip: Dictionary = u.t["chip"]
	var w := float(chip["w"])
	var hh := float(chip["h"])
	var ground := world(u.pos.x, u.pos.y, sim.unit_height(u)) - node.position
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
		_hp_bar(node, u, foot, tl, w)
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
	_hp_bar(node, u, foot, tl, w)


func _hp_bar(node: Node2D, u, foot: Vector2, tl: Vector2, w: float) -> void:
	var ratio: float = u.hp / float(u.t["hp"])
	var bw := maxf(12.0, w * 0.6)
	var bp := Vector2(foot.x - bw * 0.5, tl.y - 4)
	node.draw_rect(Rect2(bp, Vector2(bw, 2)), Color(0, 0, 0, 0.6))
	node.draw_rect(Rect2(bp, Vector2(bw * ratio, 2)), Color("#5ee05e") if ratio > 0.4 else Color("#e0c040"))


# ユニットが手前の高い地形に隠れているか（おおよそ）。
# 手前（x・yが大きい側）の近くのマスで、ユニットより十分に高いものがあれば隠れているとみなす
func is_hidden(u) -> bool:
	if u.move == "fly":
		return false
	var m = sim.map
	var hu: int = sim.unit_height(u)
	var c: Vector2i = m.cell_of(u.pos)
	var chip: Dictionary = u.t["chip"]
	var reach := int(ceil(float(chip["h"]) / (ts.tile_h / 2.0))) + 1
	for j in range(0, reach + 1):
		for i in range(0, reach + 1):
			if i + j == 0:
				continue
			var n := c + Vector2i(i, j)
			if not m.in_bounds(n):
				continue
			var hn: int = m.h_at(n)
			if hn <= hu:
				continue
			# 画面の横方向に重なっているか
			if absi((n.x - n.y) - (c.x - c.y)) > 1:
				continue
			# そのマスの上面が、ユニットの足元から体の3分の1以上の高さまで来ているか
			var cover := (hn - hu) * step - (i + j - 1) * (ts.tile_h / 2.0)
			if cover >= float(chip["h"]) / 3.0:
				return true
	return false


func draw_silhouette(node: Node2D, u) -> void:
	var chip: Dictionary = u.t["chip"]
	var w := float(chip["w"])
	var hh := float(chip["h"])
	var tl := foot_of(u) - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var col: Color = TEAM_COLORS[u.team]
	var key := "%s:%d" % [u.type_id, u.team]
	if chip_tex.has(key):
		# チップを薄く重ねて、地形の向こうにいることを分かるようにする
		node.draw_texture_rect(chip_tex[key], Rect2(tl, Vector2(w, hh)), false, Color(col.lightened(0.5), 0.45))
		return
	var body := Rect2(tl + Vector2(w * 0.25, hh * 0.2), Vector2(w * 0.5, hh * 0.75))
	node.draw_rect(body, Color(col, 0.35))
	node.draw_rect(body, Color(col.lightened(0.4), 0.9), false, 1.0)


func _ellipse(node: Node2D, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	node.draw_colored_polygon(pts, color)
