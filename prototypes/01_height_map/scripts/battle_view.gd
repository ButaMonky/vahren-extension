# 戦闘の表示。計算（battle_sim）の状態を読んで描くだけで、計算には口を出さない。
# 素材の絵はまだ無いので、地形もユニットも図形で仮に描いている。
#  - 地形：高さ1段ごとに 16px 上へずらして描き、段差の所に崖の面を描く
#  - 奥（上の行）から手前（下の行）へ順に描き、ユニットも同じ順番に混ぜて描く
extends Node2D

var sim = null           # battle_sim.gd
var show_grid := false
var anim_time := 0.0
var cell := 16
var hstep := 16
var _fx: Array = []      # 攻撃の線などの短い演出
var _flash := {}         # ユニットID → 白く光る残り時間

const TEAM_COLORS := [Color("#3d7be0"), Color("#d8453b")]
const TEAM_DARK := [Color("#1d3f7a"), Color("#7a1f1a")]


func setup(p_sim) -> void:
	sim = p_sim
	cell = int(sim.rules["cell_px"])
	hstep = int(sim.rules["height_px"])
	_fx.clear()
	_flash.clear()
	queue_redraw()


# 計算が1刻み進むたびに呼ぶ。起きたことから演出を作る。
func on_events(events: Array) -> void:
	for e in events:
		if e["type"] == "hit":
			var a = sim.get_unit(e["from"])
			var b = sim.get_unit(e["to"])
			_fx.append({"from": _body_center(a), "to": _body_center(b), "ttl": 0.25 if e["ranged"] else 0.12, "ranged": e["ranged"], "high": e["high"]})
			_flash[b.id] = 0.12


func advance(delta: float) -> void:
	anim_time += delta
	for f in _fx:
		f["ttl"] -= delta
	_fx = _fx.filter(func(f): return f["ttl"] > 0.0)
	for k in _flash.keys():
		_flash[k] -= delta
		if _flash[k] <= 0.0:
			_flash.erase(k)
	queue_redraw()


# 地図上の位置（マス単位）と高さから、画面上の位置（ピクセル）を出す
func to_screen(pos: Vector2, h: float) -> Vector2:
	return Vector2(pos.x * cell, pos.y * cell - h * hstep)


func _draw() -> void:
	if sim == null:
		return
	var m = sim.map
	# 行ごとにユニットを分けておく（足元の行で並べる）
	var rows := {}
	var flyers: Array = []
	for u in sim.units:
		if not u.alive:
			continue
		if u.move == "fly":
			flyers.append(u)
			continue
		var r := clampi(floori(u.pos.y), 0, m.height - 1)
		if not rows.has(r):
			rows[r] = []
		rows[r].append(u)
	for y in m.height:
		for x in m.width:
			_draw_cell(m, Vector2i(x, y))
		if rows.has(y):
			var list: Array = rows[y]
			list.sort_custom(func(a, b): return a.pos.y < b.pos.y or (a.pos.y == b.pos.y and a.id < b.id))
			for u in list:
				_draw_unit(u)
	for u in flyers:
		_draw_unit(u)
	for f in _fx:
		var col := Color(1, 1, 0.6, 0.9) if f["high"] else Color(1, 1, 1, 0.85)
		if f["ranged"]:
			var mid: Vector2 = (f["from"] + f["to"]) * 0.5 + Vector2(0, -18)
			draw_polyline(PackedVector2Array([f["from"], mid, f["to"]]), col, 1.0)
		else:
			draw_line(f["from"], f["to"], col, 2.0)


func _draw_cell(m, c: Vector2i) -> void:
	var h: int = m.h_at(c)
	var tid: String = m.terrain[m.idx(c)]
	var base := Color(String(m.terrain_defs[tid]["color"]))
	var top := base.lightened(0.07 * h)
	var p := to_screen(Vector2(c), h)
	var rect := Rect2(p, Vector2(cell, cell))
	if tid == "water":
		draw_rect(rect, top)
		var wave := int(anim_time * 3.0 + c.x * 1.7 + c.y * 2.3) % 4
		draw_line(p + Vector2(2 + wave * 2, 5 + (c.x % 3) * 3), p + Vector2(6 + wave * 2, 5 + (c.x % 3) * 3), top.lightened(0.3), 1.0)
	else:
		draw_rect(rect, top)
		# 地形ごとの小さな模様（仮）
		var seed_i := (c.x * 73856093) ^ (c.y * 19349663)
		if tid == "forest":
			draw_circle(p + Vector2(5 + seed_i % 3, 6), 3.5, base.darkened(0.25))
			draw_circle(p + Vector2(11, 11 - seed_i % 2), 3.0, base.darkened(0.15))
		elif tid == "grass" and seed_i % 5 == 0:
			draw_line(p + Vector2(4, 10), p + Vector2(5, 8), base.lightened(0.2), 1.0)
		elif tid == "rock" and seed_i % 3 == 0:
			draw_rect(Rect2(p + Vector2(5, 6), Vector2(5, 3)), base.darkened(0.2))
	# 崖の面：手前（下）のマスより高ければ、その差の分だけ面を描く
	var below := c + Vector2i(0, 1)
	var hb: int = m.h_at(below) if m.in_bounds(below) else 0
	if h > hb:
		var face := Rect2(p + Vector2(0, cell), Vector2(cell, (h - hb) * hstep))
		draw_rect(face, base.darkened(0.45))
		for i in range(1, h - hb + 1):
			draw_line(face.position + Vector2(0, i * hstep - 1), face.position + Vector2(cell, i * hstep - 1), base.darkened(0.6), 1.0)
		draw_line(face.position + Vector2(5 + (c.x % 3), 3), face.position + Vector2(5 + (c.x % 3), face.size.y - 3), base.darkened(0.55), 1.0)
	# 縁取り：周りより高い辺に濃い線を引く（崖の絵が無くても段差が分かるように）
	var edge := base.darkened(0.65)
	if m.h_at(c + Vector2i(0, -1)) < h:
		draw_line(p, p + Vector2(cell, 0), edge, 1.0)
	if m.h_at(c + Vector2i(-1, 0)) < h:
		draw_line(p, p + Vector2(0, cell + (h - hb) * hstep * int(h > hb)), edge, 1.0)
	if m.h_at(c + Vector2i(1, 0)) < h:
		draw_line(p + Vector2(cell - 1, 0), p + Vector2(cell - 1, cell + (h - hb) * hstep * int(h > hb)), edge, 1.0)
	if show_grid:
		draw_rect(rect, Color(0, 0, 0, 0.15), false, 1.0)


func _unit_screen_foot(u) -> Vector2:
	var lift := 14.0 if u.move == "fly" else 0.0
	return to_screen(u.pos, sim.unit_height(u)) - Vector2(0, lift)


func _body_center(u) -> Vector2:
	var chip: Dictionary = u.t["chip"]
	return _unit_screen_foot(u) - Vector2(0, float(chip["h"]) * 0.45)


# ユニットの仮の絵。絵の大きさ（chip）と占める広さ（radius）は別物。
func _draw_unit(u) -> void:
	var chip: Dictionary = u.t["chip"]
	var w := float(chip["w"])
	var hh := float(chip["h"])
	var foot := _unit_screen_foot(u)
	var ground := to_screen(u.pos, sim.unit_height(u))
	# 影＝占める広さ。地面に描く
	_draw_ellipse(ground, u.radius * cell, u.radius * cell * 0.5, Color(0, 0, 0, 0.28))
	var tl := foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
	var col: Color = TEAM_COLORS[u.team]
	var dark: Color = TEAM_DARK[u.team]
	if _flash.has(u.id):
		col = Color.WHITE
	var flip := -1.0 if u.facing.x < 0 else 1.0
	match u.type_id:
		"boss":
			var body := Rect2(tl + Vector2(w * 0.12, hh * 0.28), Vector2(w * 0.76, hh * 0.68))
			draw_rect(body, col.darkened(0.15))
			draw_rect(body, dark, false, 2.0)
			draw_circle(tl + Vector2(w * 0.5, hh * 0.2), w * 0.17, col)
			draw_colored_polygon(PackedVector2Array([tl + Vector2(w * 0.34, hh * 0.1), tl + Vector2(w * 0.28, -hh * 0.04), tl + Vector2(w * 0.42, hh * 0.06)]), Color("#e0c050"))
			draw_colored_polygon(PackedVector2Array([tl + Vector2(w * 0.66, hh * 0.1), tl + Vector2(w * 0.72, -hh * 0.04), tl + Vector2(w * 0.58, hh * 0.06)]), Color("#e0c050"))
			draw_line(tl + Vector2(w * (0.5 + 0.45 * flip), hh * 0.3), tl + Vector2(w * (0.5 + 0.55 * flip), hh * 0.95), Color("#c9c9c9"), 4.0)
		"griffin":
			var c := tl + Vector2(w * 0.5, hh * 0.6)
			var flap := sin(anim_time * 12.0 + u.id) * 6.0
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(-w * 0.55, -hh * 0.3 - flap), c + Vector2(-w * 0.15, hh * 0.1)]), col.lightened(0.2))
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(w * 0.55, -hh * 0.3 - flap), c + Vector2(w * 0.15, hh * 0.1)]), col.lightened(0.2))
			_draw_ellipse(c, w * 0.25, hh * 0.2, col)
			draw_circle(c + Vector2(w * 0.25 * flip, -hh * 0.15), w * 0.11, col.lightened(0.1))
		_:
			var body := Rect2(tl + Vector2(w * 0.28, hh * 0.38), Vector2(w * 0.44, hh * 0.55))
			draw_rect(body, col)
			draw_rect(body, dark, false, 1.0)
			draw_circle(tl + Vector2(w * 0.5, hh * 0.28), w * 0.14, Color("#f0d0b0") if not _flash.has(u.id) else Color.WHITE)
			if u.type_id == "archer":
				var bx := tl.x + w * (0.5 + 0.32 * flip)
				var a0 := -PI / 2 if flip > 0 else PI / 2
				draw_arc(Vector2(bx, tl.y + hh * 0.58), hh * 0.22, a0, a0 + PI, 8, Color("#8a5a2a"), 1.5)
			else:
				draw_line(tl + Vector2(w * (0.5 + 0.25 * flip), hh * 0.45), tl + Vector2(w * (0.5 + 0.45 * flip), hh * 0.2), Color("#d8d8d8"), 1.5)
	# 体力のバー
	var ratio: float = u.hp / float(u.t["hp"])
	var bw := maxf(12.0, w * 0.6)
	var bp := Vector2(foot.x - bw * 0.5, tl.y - 4)
	draw_rect(Rect2(bp, Vector2(bw, 2)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bp, Vector2(bw * ratio, 2)), Color("#5ee05e") if ratio > 0.4 else Color("#e0c040"))


func _draw_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
