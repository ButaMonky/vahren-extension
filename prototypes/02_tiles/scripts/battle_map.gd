# 戦場の地図（計算用）。画面のことは何も知らない。
# 位置はすべて「マス単位」（1マス＝1.0）。高さは整数の段。
extends RefCounted

var width := 0
var height := 0
var terrain: Array[String] = []      # マスごとの地形ID
var heights := PackedInt32Array()    # マスごとの高さ（段）
var terrain_defs := {}               # 地形IDごとの定義（terrains.json）
var rules := {}


func setup(stage: Dictionary, p_terrain_defs: Dictionary, p_rules: Dictionary) -> void:
	terrain_defs = p_terrain_defs
	rules = p_rules
	var legend: Dictionary = stage["legend"]
	var t_rows: Array = stage["terrain"]
	var h_rows: Array = stage["height"]
	height = t_rows.size()
	width = String(t_rows[0]).length()
	terrain.resize(width * height)
	heights.resize(width * height)
	for y in height:
		var tr := String(t_rows[y])
		var hr := String(h_rows[y])
		for x in width:
			terrain[y * width + x] = String(legend[tr[x]])
			heights[y * width + x] = hr[x].hex_to_int()


func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))


func h_at(c: Vector2i) -> int:
	return heights[idx(c)] if in_bounds(c) else 0


func h_at_pos(pos: Vector2) -> int:
	return h_at(cell_of(pos))


func terrain_def(c: Vector2i) -> Dictionary:
	return terrain_defs[terrain[idx(c)]]


# マス a から隣のマス b へ進めるか。
# 歩きは「水に入れない」「高さの差が max_step より大きい所（崖）は越えられない」。
# 飛ぶユニットは地図の中ならどこでも通れる。
func can_step(a: Vector2i, b: Vector2i, move: String) -> bool:
	if not in_bounds(b):
		return false
	if move == "fly":
		return true
	if not bool(terrain_def(b).get("passable", true)):
		return false
	return absi(h_at(b) - h_at(a)) <= int(rules["max_step"])


# 流れ場を速く作るための下ごしらえ。マスごとに「そこへ入って来られる隣のマス」と
# 「その重さ」を8方向ぶん並べておく（地図は戦闘中に変わらないので一度だけ作る）。
# nb[i*8+k] が隣のマス番号（入れないときは -1）、cost[i*8+k] がその重さ。
var _edges := {}

const DIRS8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]


func incoming_edges(move: String) -> Dictionary:
	if _edges.has(move):
		return _edges[move]
	var n := width * height
	var nb := PackedInt32Array()
	var cost := PackedInt32Array()
	nb.resize(n * 8)
	cost.resize(n * 8)
	nb.fill(-1)
	for i in n:
		var c := Vector2i(i % width, i / width)
		for k in 8:
			var d := DIRS8[k]
			var from := c - d   # from から c へ d の向きで進む
			if not in_bounds(from) or not can_step(from, c, move):
				continue
			var diag := d.x != 0 and d.y != 0
			if diag and (not can_step(from, from + Vector2i(d.x, 0), move) or not can_step(from, from + Vector2i(0, d.y), move)):
				continue
			nb[i * 8 + k] = idx(from)
			cost[i * 8 + k] = step_cost(from, c, move, diag)
	_edges[move] = {"nb": nb, "cost": cost}
	return _edges[move]


# a から b へ進むときの重さ（整数）。斜めは 1.4 倍、上り坂は重くなる。
func step_cost(a: Vector2i, b: Vector2i, move: String, diagonal: bool) -> int:
	var base := 10 if move == "fly" else int(terrain_def(b)["move_cost"])
	var c := base * (14 if diagonal else 10) / 10
	if move != "fly":
		var up := h_at(b) - h_at(a)
		if up > 0:
			c += int(rules["uphill_cost"]) * up
	return c
