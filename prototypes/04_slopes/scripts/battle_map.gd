# 戦場の地図（計算用）。画面のことは何も知らない。
# 位置はすべて「マス単位」（1マス＝1.0）。高さは整数（試作04では 0〜255、1単位＝画面で2px）。
extends RefCounted

var width := 0
var height := 0
var name := ""
var terrain: Array[String] = []      # マスごとの地形ID
var heights := PackedInt32Array()    # マスごとの高さ（0〜255）
var edge := PackedByteArray()        # マスごとの「岸の形」 0=自動（登れる差ならなだらか） 1=段差を残す
var blocked := PackedByteArray()     # 通れないオブジェクトが置かれたマス = 1（歩きのユニットは入れない）
var objects: Array = []              # 置かれたオブジェクト {"id","x","y","dx","dy","dir","def"}
var points := {}                     # 名前 → Vector2（マス単位）
var areas := {}                      # 名前 → Rect2i（両端のマスを含む）
var zones: Array = []                # 影響範囲 {"name","effect","shape","center","radius","rect"(Rect2i),"cells"}
var terrain_defs := {}               # 地形IDごとの定義（terrains.json）
var object_defs := {}                # オブジェクトIDごとの定義（objects.json）
var rules := {}

const FORMAT := "vahren-map"
const VERSION := 1


# 地図ファイル（data/maps/*.json）を読む。形の説明は data/maps/README.md
func setup(m: Dictionary, p_terrain_defs: Dictionary, p_rules: Dictionary, p_object_defs: Dictionary) -> void:
	terrain_defs = p_terrain_defs
	object_defs = p_object_defs
	rules = p_rules
	if String(m.get("format", "")) != FORMAT:
		push_error("地図ファイルではありません（format が %s ではない）" % FORMAT)
	if int(m.get("version", 0)) > VERSION:
		push_error("新しすぎる地図ファイルです（version %d）" % int(m["version"]))
	name = String(m.get("name", ""))
	width = int(m["size"][0])
	height = int(m["size"][1])
	var n := width * height
	terrain.resize(n)
	heights.resize(n)
	edge.resize(n)
	blocked.resize(n)
	var palette: Dictionary = m["terrain_palette"]
	var t_rows: Array = m["terrain"]
	var h_rows: Array = m["height"]
	var e_rows: Array = m.get("edge", [])
	for y in height:
		var tr := String(t_rows[y])
		var hr := String(h_rows[y])
		var er := String(e_rows[y]) if y < e_rows.size() else ""
		for x in width:
			var i := y * width + x
			terrain[i] = String(palette[tr[x]])
			heights[i] = hr.substr(x * 2, 2).hex_to_int()
			edge[i] = er[x].to_int() if x < er.length() else 0
	for o in m.get("objects", []):
		var id := String(o["id"])
		if not object_defs.has(id):
			push_error("オブジェクトの定義がありません: %s" % id)
			continue
		var def: Dictionary = object_defs[id]
		var ob := {"id": id, "x": int(o["x"]), "y": int(o["y"]), "dx": float(o.get("dx", 0.0)), "dy": float(o.get("dy", 0.0)),
			"dir": int(o.get("dir", 0)), "def": def}
		objects.append(ob)
		if not bool(def.get("passable", true)):
			for cc in object_cells(ob):
				if in_bounds(cc):
					blocked[idx(cc)] = 1
	for k in m.get("points", {}):
		var p: Array = m["points"][k]
		points[String(k)] = Vector2(float(p[0]), float(p[1]))
	for k in m.get("areas", {}):
		var r: Array = m["areas"][k]
		var a := Vector2i(int(r[0][0]), int(r[0][1]))
		var b := Vector2i(int(r[1][0]), int(r[1][1]))
		areas[String(k)] = Rect2i(a, b - a + Vector2i.ONE)
	for z in m.get("zones", []):
		var zone := {"name": String(z.get("name", "")), "effect": String(z["effect"]), "shape": String(z["shape"])}
		match zone["shape"]:
			"circle":
				zone["center"] = Vector2(float(z["center"][0]), float(z["center"][1]))
				zone["radius"] = float(z["radius"])
			"rect":
				var a := Vector2i(int(z["rect"][0][0]), int(z["rect"][0][1]))
				var b := Vector2i(int(z["rect"][1][0]), int(z["rect"][1][1]))
				zone["rect"] = Rect2i(a, b - a + Vector2i.ONE)
			"area":
				zone["rect"] = areas.get(String(z["area"]), Rect2i())
				zone["shape"] = "rect"
			_:
				push_error("影響範囲の形が分かりません: %s" % zone["shape"])
				continue
		var cells: Array[Vector2i] = []
		for y in height:
			for x in width:
				if in_zone(zone, Vector2(x + 0.5, y + 0.5)):
					cells.append(Vector2i(x, y))
		zone["cells"] = cells
		zones.append(zone)


# 位置 pos（マス単位）が影響範囲の中か
func in_zone(zone: Dictionary, pos: Vector2) -> bool:
	if zone["shape"] == "circle":
		return pos.distance_to(zone["center"]) <= float(zone["radius"])
	var r: Rect2i = zone["rect"]
	return pos.x >= r.position.x and pos.y >= r.position.y and pos.x < r.end.x and pos.y < r.end.y


# 位置 pos にいるユニットにかかる効果の名前（地形の効果 + 影響範囲の効果）。飛ぶユニットは地形の効果を受けない。
# 並び順はいつも同じ（地形の順 → 地図に書いた範囲の順）にして、重複は1つにまとめる
func effects_at(pos: Vector2, move: String) -> PackedStringArray:
	var out := PackedStringArray()
	var c := cell_of(pos)
	if move != "fly" and in_bounds(c):
		for e in terrain_def(c).get("effects", []):
			if not out.has(String(e)):
				out.append(String(e))
	for z in zones:
		if in_zone(z, pos) and not out.has(String(z["effect"])):
			out.append(String(z["effect"]))
	return out


# オブジェクトが占めるマス（定義の cells を置いた位置にずらしたもの）
func object_cells(ob: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var def: Dictionary = ob["def"]
	for c in def.get("cells", [[0, 0]]):
		out.append(Vector2i(int(ob["x"]) + int(c[0]), int(ob["y"]) + int(c[1])))
	return out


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
# 歩きは「水に入れない」「通れないオブジェクトのマスに入れない」「高さの差が max_step より大きい所（崖）は越えられない」。
# 飛ぶユニットは地図の中ならどこでも通れる。
func can_step(a: Vector2i, b: Vector2i, move: String) -> bool:
	if not in_bounds(b):
		return false
	if move == "fly":
		return true
	if not bool(terrain_def(b).get("passable", true)) or blocked[idx(b)] == 1:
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
