# 戦場の地図（計算用）。画面のことは何も知らない。
# 位置はすべて「マス単位」（1マス＝1.0）。高さは整数（試作04では 0〜255、1単位＝画面で2px）。
extends RefCounted

signal cover_changed(cell: Vector2i)

var width := 0
var height := 0
var name := ""
var world := ""                      # どの世界の素材を主に使うか（素材ライブラリの世界の名前。空なら決めない）
var weather := ""                    # 既定の天気（data/strategy/rules.json の weathers の id。空なら天気なし）
var bgm := ""                        # 戦闘の曲の合図（data/audio の cues の名前。空なら自動で選ぶ）
var terrain: Array[String] = []      # マスごとの地形ID
const Surface := preload("map_surface.gd")
var cover := {}                      # マス番号 → 地面にかぶせる地形
var side := {}                       # マス番号 → 崖の縦の面に描く地形
var heights := PackedInt32Array()    # マスごとの高さ（0〜255）
const Footprint := preload("res://scripts/map_footprint.gd")
var void_cells := PackedByteArray()
var borders:=preload("map_borders.gd").new()
var visual_threshold:=6
var moves: Dictionary={}
var sea := 64
var edge := PackedByteArray()        # マスごとの「岸の形」 0=自動（登れる差ならなだらか） 1=段差を残す
var blocked := PackedByteArray()     # 通れないオブジェクトが置かれたマス = 1（歩きのユニットは入れない）
var objects: Array = []              # 置かれたオブジェクト {"id","x","y","dx","dy","dir","h"（高さ。-1 で定義のまま）,"def","base"}
var obj_add := PackedInt32Array()    # マスごとの「物の上の面」の高さ（地面からの上乗せ）。歩ける面 = 地面の高さ + これ
var obj_walk := PackedByteArray()    # 1 = 足場の物の上（地形が水でも歩ける）
var points := {}                     # 名前 → Vector2（マス単位）
var areas := {}                      # 名前 → Rect2i（両端のマスを含む）
var zones: Array = []                # 効果範囲 {"name","effect","shape","center","radius","rect"(Rect2i),"cells"}
var deploy: Array = []               # 配置区域 {"name","role"（attack 攻め側 / defend 守り側 / arrive マップ切り替えの到着）,"dir"（攻め側が来る方角）,"team","rect"(Rect2i)}
var gimmicks: Array = []             # マップギミックの台本のファイル（data フォルダからの相対パス）
var gimmick_scripts := {}             # 地図内で作成・変更した台本
var terrain_overrides := {}           # この地図だけの地形の上書き（地形の名前 → 変える項目。D-01 の 4 章）
var base_terrain_defs := {}          # マップを切り替える前の素材本来の性質
var common_terrain_defs := {}        # 別世界への地図切り替えではこちらから解決し直す
var terrain_library_root := preload("library.gd").ROOT
var terrain_aliases := {}            # 開いた世界で過去に変更した地形IDと現在のID
var terrain_defs := {}               # 地形IDごとの定義（terrains.json）
var object_defs := {}                # オブジェクトIDごとの定義（素材ライブラリの library.json）
var rules := {}

const FORMAT := "vahren-map"
const EffectData := preload("res://scripts/effect_data.gd")
const VERSION := 1


# 地図ファイル（data/maps/*.json）を読む。形の説明は data/maps/README.md
func setup(m: Dictionary, p_terrain_defs: Dictionary, p_rules: Dictionary, p_object_defs: Dictionary,
		library_root:=preload("library.gd").ROOT) -> void:
	terrain_library_root=library_root
	common_terrain_defs = EffectData.terrains_v2(p_terrain_defs)
	object_defs = p_object_defs
	rules = p_rules
	if String(m.get("format", "")) != FORMAT:
		push_error("地図ファイルではありません（format が %s ではない）" % FORMAT)
	if int(m.get("version", 0)) > 2:
		push_error("新しすぎる地図ファイルです（version %d）" % int(m["version"]))
	name = String(m.get("name", ""))
	world = String(m.get("world", ""))
	base_terrain_defs=preload("terrain_world.gd").resolve(common_terrain_defs,world,terrain_library_root,terrain_aliases)
	weather = String(m.get("weather", ""))
	bgm = String(m.get("bgm", ""))
	gimmick_scripts = m.gimmick_scripts.duplicate(true) if m.get("gimmick_scripts") is Dictionary else {}
	terrain_overrides = m.terrain_overrides.duplicate(true) if m.get("terrain_overrides") is Dictionary else {}
	for old in terrain_aliases:
		for path in gimmick_scripts:
			if gimmick_scripts[path] is Dictionary:
				gimmick_scripts[path]=preload("terrain_script_refs.gd").rewrite_script(gimmick_scripts[path],old,terrain_aliases[old]).data
		if terrain_overrides.has(old):
			var current: String = terrain_aliases[old]
			if not terrain_overrides.has(current): terrain_overrides[current]=terrain_overrides[old]
			terrain_overrides.erase(old)
	if m.get("terrain_scripts") is Dictionary:   # 古い小さな言語は上書きに直す
		var old := EffectData.overrides_from_scripts(m["terrain_scripts"])
		for id in old:
			var current: String = terrain_aliases.get(id,id)
			if not terrain_overrides.has(current): terrain_overrides[current] = old[id]
	refresh_terrain_overrides()
	width = int(m["size"][0])
	height = int(m["size"][1])
	var n := width * height
	cover = Surface.decode(m.get("cover", []), n)
	side = Surface.decode(m.get("side", []), n)
	if not terrain_aliases.is_empty():
		for values in [cover,side]:
			for i in values: values[i]=terrain_aliases.get(values[i],values[i])
	for i in cover.keys():
		if not terrain_defs.get(cover[i], {}).get("can_cover", false): cover.erase(i)
	for i in side.keys():
		if not terrain_defs.has(side[i]): side.erase(i)
	sea=clampi(int(m.get("sea",64)),0,255)
	visual_threshold=clampi(int(m.get("slope_threshold",6)),0,255)
	borders.read(m.get("edges",{}),Vector2i(width,height))
	_edges.clear()
	var working = m.get("_editor_grid")
	if working is EditorGrid:
		# 履歴の配列は不変。編集中の地図だけが書き換えられるようにする。
		terrain = working.terrain.duplicate()
		if not terrain_aliases.is_empty():
			for i in terrain.size(): terrain[i]=terrain_aliases.get(terrain[i],terrain[i])
		heights = working.heights.duplicate()
		edge = working.edge.duplicate()
		void_cells = working.holes.duplicate()
	else:
		void_cells=Footprint.decode(m.get("void",[]),n)
		terrain.resize(n)
		heights.resize(n)
		edge.resize(n)
		var palette: Dictionary = m["terrain_palette"]
		if not terrain_aliases.is_empty():
			palette=palette.duplicate()
			for symbol in palette: palette[symbol]=terrain_aliases.get(palette[symbol],palette[symbol])
		var t_rows: Array = m["terrain"]
		var h_rows: Array = m["height"]
		var e_rows: Array = m.get("edge", [])
		for y in height:
			var tr := String(t_rows[y])
			var hr := String(h_rows[y])
			var er := String(e_rows[y]) if y < e_rows.size() else ""
			# 正規の高さの行は一括でバイト列に戻す。古い短い行は従来通り個別に読む。
			var levels := PackedByteArray()
			if hr.length() == width*2 and hr.is_valid_hex_number(false) and not hr.begins_with("-") and not hr.begins_with("+"):
				levels = hr.hex_decode()
			for x in width:
				var i := y * width + x
				terrain[i] = String(palette[tr[x]])
				heights[i] = levels[x] if x < levels.size() else hr.substr(x*2,2).hex_to_int()
				var digit := er.unicode_at(x)-48 if x < er.length() else 0
				edge[i] = digit if digit >= 0 and digit <= 9 else 0
	blocked.resize(n)
	for o in m.get("objects", []):
		var id := String(o["id"])
		if not object_defs.has(id):
			push_error("オブジェクトの定義がありません: %s" % id)
			continue
		var def: Dictionary = object_defs[id]
		var ob := {"id": id, "x": int(o["x"]), "y": int(o["y"]), "dx": float(o.get("dx", 0.0)), "dy": float(o.get("dy", 0.0)),
			"dir": int(o.get("dir", 0)), "h": int(o.get("h", -1)), "def": def, "base": 0}
		if o.has("team"):
			ob["team"] = int(o["team"])
		objects.append(ob)
	rebuild_objects()
	for k in m.get("points", {}):
		var p: Array = m["points"][k]
		points[String(k)] = Vector2(float(p[0]), float(p[1]))
	for k in m.get("areas", {}):
		var r: Array = m["areas"][k]
		var a := Vector2i(int(r[0][0]), int(r[0][1]))
		var b := Vector2i(int(r[1][0]), int(r[1][1]))
		areas[String(k)] = Rect2i(a, b - a + Vector2i.ONE)
	for d in m.get("deploy", []):
		var r: Array = d["rect"]
		var a := Vector2i(int(r[0][0]), int(r[0][1]))
		var b := Vector2i(int(r[1][0]), int(r[1][1]))
		deploy.append({"name": String(d.get("name", "")), "role": String(d.get("role", "attack")), "dir": String(d.get("dir", "any")),
			"team": int(d.get("team", -1)), "rect": Rect2i(a, b - a + Vector2i.ONE),
			"formation": String(d.get("formation", "")), "hold": bool(d.get("hold", false))})
	for g in m.get("gimmicks", []):
		gimmicks.append(String(g))
	for z in m.get("zones", []):
		var zone := {"name": String(z.get("name", "")), "effect": String(z["effect"]), "shape": String(z["shape"])}
		if int(z.get("stacks", 1)) != 1:   # 1 回にかける重なり（省略 = 1）
			zone["stacks"] = int(z["stacks"])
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


# 効果範囲のマスの一覧を作り直す（エディターで形を変えたとき）
func refresh_zone_cells(zone: Dictionary) -> void:
	var cells: Array[Vector2i] = []
	for y in height:
		for x in width:
			if in_zone(zone, Vector2(x + 0.5, y + 0.5)):
				cells.append(Vector2i(x, y))
	zone["cells"] = cells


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


# ---------- 物の足場と高さ ----------
# 物の高さ（置いたときに変えたもの。無ければ定義の高さ）
static func object_height(ob: Dictionary) -> int:
	if String(ob.get("state", "")) == "broken":
		return int(obj_props(ob).get("height", 0))
	var h := int(ob.get("h", -1))
	return h if h >= 0 else int(ob["def"].get("height", 0))


# 物の今の性質（壊れていれば、定義の broken の中身で上書きしたもの）
static func obj_props(ob: Dictionary) -> Dictionary:
	var def: Dictionary = ob["def"]
	if String(ob.get("state", "")) != "broken":
		return def
	var p := def.duplicate()
	var b: Dictionary = def.get("broken", {"passable": true, "walkable": false, "height": 0})
	for k in b:
		p[k] = b[k]
	return p


# 置かれた順に物を積み上げて、マスごとの上乗せの高さ・足場・通れないマスを作り直す。
# 足場の物（walkable）を置くと、そのマスの歩ける面は物の上になる（城壁の上・階段・橋）。
# 足場でない物は、通れない（passable=false）なら通れないマスになる。物の上に物を置くと、上の物はその上の面に立つ
func rebuild_objects() -> void:
	var n := width * height
	obj_add.resize(n)
	obj_add.fill(0)
	obj_walk.resize(n)
	obj_walk.fill(0)
	blocked.resize(n)
	blocked.fill(0)
	for ob in objects:
		var def: Dictionary = obj_props(ob)
		var cells := object_cells(ob)
		var base := 0
		for cc in cells:
			if in_bounds(cc):
				base = maxi(base, obj_add[idx(cc)])
		ob["base"] = base
		var h := object_height(ob)
		var walkable := bool(def.get("walkable", false))
		for cc in cells:
			if not in_bounds(cc):
				continue
			var i := idx(cc)
			if walkable:
				obj_add[i] = base + h
				obj_walk[i] = 1
				blocked[i] = 0
			elif not bool(def.get("passable", true)):
				blocked[i] = 1


# マス i の歩ける面の高さ（地面＋物）
func surface_at(i: int) -> int:
	return heights[i] + (obj_add[i] if i < obj_add.size() else 0)


func surface_heights() -> PackedInt32Array:
	var out := heights.duplicate()
	for i in out.size():
		out[i] += obj_add[i]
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


# 地図ごとの上書き（terrain_overrides）を当てて、この地図で使う地形の定義を作り直す
func refresh_terrain_overrides() -> void:
	terrain_defs = EffectData.apply_overrides(base_terrain_defs, terrain_overrides)


func effective_terrain_at(c: Vector2i) -> String:
	var i := idx(c)
	return cover.get(i, terrain[i])


func side_terrain_at(c: Vector2i) -> String:
	var i := idx(c)
	return side.get(i, terrain[i])


func set_cover_at(c: Vector2i, id: String) -> bool:
	if not in_bounds(c): return false
	if not id.is_empty() and not terrain_defs.get(id, {}).get("can_cover", false): return false
	var i := idx(c)
	if cover.get(i, "") == id: return false
	if id.is_empty(): cover.erase(i)
	else: cover[i] = id
	_edges.clear()
	cover_changed.emit(c)
	return true


func terrain_def(c: Vector2i) -> Dictionary:
	return terrain_defs[effective_terrain_at(c)]


# マス a から隣のマス b へ進めるか。
# 歩きは「水に入れない」「通れないオブジェクトのマスに入れない」「高さの差が max_step より大きい所（崖）は越えられない」。
# 飛ぶユニットは地図の中ならどこでも通れる。
func movement_limits(move: String) -> Vector2i:
	var definition: Dictionary=moves.get(move,{})
	var up:=int(definition.get("max_step",-1))
	if up<0 and move!="fly": up=int(rules.get("max_step",6))
	var down:=int(definition.get("max_drop",-1))
	return Vector2i(up,up if down<0 else down)

func looks_steep(a: Vector2i,b: Vector2i) -> bool:
	if is_void(a) or is_void(b): return false
	var value:=borders.get_value(a,b,width)
	if value!=0: return value==2
	var diff:=absi(h_at(a)-h_at(b))
	return diff>0 and (edge[idx(a)]==1 or edge[idx(b)]==1 or diff>visual_threshold)

func can_step(a: Vector2i, b: Vector2i, move: String) -> bool:
	if not in_bounds(a) or not in_bounds(b): return false
	if move!="fly":
		if is_void(a) or is_void(b) or not _open(b): return false
		var value:=borders.get_value(a,b,width)
		if value!=0: return value==1
		if a.x!=b.x and a.y!=b.y and (not borders.horizontal.is_empty() or not borders.vertical.is_empty()):
			var c:=Vector2i(b.x,a.y)
			var d:=Vector2i(a.x,b.y)
			return can_step(a,c,move) and can_step(c,b,move) and can_step(a,d,move) and can_step(d,b,move)
	var limits:=movement_limits(move)
	var diff:=surface_at(idx(b))-surface_at(idx(a))
	return (limits.x<0 or diff<=limits.x) and (limits.y<0 or -diff<=limits.y)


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


# ---- 道探し（A*：近そうな方向から優先して調べ、一番軽い道を見つける方法） ----
# 行き先のマスから「そこへ入って来られるマス」をたどって逆向きに探し、出発点に着いたら、
# 出発点から行き先へ向かうマスの中心の列を返す。行けない場所なら近くの行ける場所へ。見つからなければ空。
var _a_g := PackedInt32Array()
var _a_next := PackedInt32Array()
var _a_seen := PackedInt32Array()
var _a_stamp := 0
var _a_heap := PackedInt64Array()
var _a_size := 0
const PATH_LIMIT := 12000             # 調べるマスの上限（行けない場所で地図全体を調べ尽くさないように）


func find_path(start: Vector2i, goal: Vector2i, move: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not in_bounds(start) or not in_bounds(goal):
		return out
	if is_void(goal):
		goal=nearest_land(goal,move)
		if not in_bounds(goal): return out
	goal = _nearest_open(goal, move)
	var n := width * height
	if _a_g.size() != n:
		_a_g.resize(n)
		_a_next.resize(n)
		_a_seen.resize(n)
		_a_seen.fill(0)
	_a_stamp += 1
	var edges: Dictionary = incoming_edges(move)
	var nb: PackedInt32Array = edges["nb"]
	var cost: PackedInt32Array = edges["cost"]
	var si := idx(start)
	var gi := idx(goal)
	_a_size = 0
	_a_seen[gi] = _a_stamp
	_a_g[gi] = 0
	_a_next[gi] = -1
	_a_push((_octile(gi, si) << 20) | gi)
	var expanded := 0
	var found := false
	while _a_size > 0 and expanded < PATH_LIMIT:
		var key := _a_pop()
		var i := int(key & 0xFFFFF)
		if i == si:
			found = true
			break
		expanded += 1
		var gcur := _a_g[i]
		var base := i * 8
		for k in 8:
			var from := nb[base + k]
			if from < 0:
				continue
			var ng := gcur + cost[base + k]
			if _a_seen[from] != _a_stamp or ng < _a_g[from]:
				_a_seen[from] = _a_stamp
				_a_g[from] = ng
				_a_next[from] = i
				_a_push(((ng + _octile(from, si)) << 20) | from)
	if not found:
		return out
	var i := _a_next[si]
	while i >= 0:
		out.append(Vector2(i % width + 0.5, i / width + 0.5))
		i = _a_next[i]
	return out


func _octile(a: int, b: int) -> int:
	var dx := absi(a % width - b % width)
	var dy := absi(a / width - b / width)
	return 10 * maxi(dx, dy) + 4 * mini(dx, dy)


func _nearest_open(c: Vector2i, move: String) -> Vector2i:
	if move == "fly" or _open(c):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if in_bounds(n) and _open(n):
					return n
	return c


func is_void(c: Vector2i) -> bool:
	return in_bounds(c) and not void_cells.is_empty() and void_cells[idx(c)]!=0

func nearest_land(c: Vector2i,move: String) -> Vector2i:
	if not is_void(c): return c
	var best:=Vector2i(-1,-1)
	var distance:=INF
	for i in void_cells.size():
		if void_cells[i]: continue
		var p:=Vector2i(i%width,i/width)
		if move!="fly" and not _open(p): continue
		var d:=c.distance_squared_to(p)
		if d<distance:
			best=p
			distance=d
	return best

func _open(c: Vector2i) -> bool:
	if is_void(c): return false
	if obj_walk.size() > idx(c) and obj_walk[idx(c)] == 1:
		return true
	return bool(terrain_def(c).get("passable", true)) and blocked[idx(c)] == 0


func _a_push(v: int) -> void:
	if _a_size >= _a_heap.size():
		_a_heap.resize(maxi(256, _a_heap.size() * 2))
	var k := _a_size
	_a_size += 1
	while k > 0:
		var p := (k - 1) >> 1
		var pv := _a_heap[p]
		if pv <= v:
			break
		_a_heap[k] = pv
		k = p
	_a_heap[k] = v


func _a_pop() -> int:
	var top := _a_heap[0]
	_a_size -= 1
	if _a_size > 0:
		var v := _a_heap[_a_size]
		var k := 0
		while true:
			var l := k * 2 + 1
			if l >= _a_size:
				break
			var m := l
			if l + 1 < _a_size and _a_heap[l + 1] < _a_heap[l]:
				m = l + 1
			if _a_heap[m] >= v:
				break
			_a_heap[k] = _a_heap[m]
			k = m
		_a_heap[k] = v
	return top


# 外周を広げる履歴の中だけで使う。ゲーム用・作業用ファイルは従来の文字列で保存する。
class EditorGrid:
	var terrain: Array[String]
	var heights: PackedInt32Array
	var edge: PackedByteArray
	var holes: PackedByteArray

# ---------- 保存（マップエディター用） ----------
# 読み込んだときと同じ形（vahren-map 版1）の辞書にする。地形は1文字の記号に置き換える
func _encode_rows(ground: Array, levels: PackedInt32Array, edges: PackedByteArray) -> Dictionary:
	var palette := {}      # 地形ID → 記号
	var symbols := "gdfrwskmpnabcehijloqtuvxyz0123456789"
	var used: Array[String] = []
	for t in ground:
		if not used.has(t):
			used.append(t)
	used.sort()
	var pal_out := {}
	for i in used.size():
		var sym := symbols[i] if i < symbols.length() else char(0x100 + i - symbols.length())
		palette[used[i]] = sym
		pal_out[sym] = used[i]
	var t_rows: Array[String] = []
	var h_rows: Array[String] = []
	var e_rows: Array[String] = []
	var terrain_row := PackedStringArray()
	var edge_row := PackedStringArray()
	var level_row := PackedByteArray()
	terrain_row.resize(width)
	edge_row.resize(width)
	level_row.resize(width)
	var edge_symbols := PackedStringArray()
	for value in 256: edge_symbols.append(str(value))
	for y in height:
		var start := y * width
		for x in width:
			var i := start + x
			terrain_row[x] = palette[ground[i]]
			level_row[x] = clampi(levels[i],0,255)
			edge_row[x] = edge_symbols[edges[i]]
		t_rows.append("".join(terrain_row))
		h_rows.append(level_row.hex_encode())
		e_rows.append("".join(edge_row))
	return {"terrain_palette": pal_out, "terrain": t_rows, "height": h_rows, "edge": e_rows}


func editor_snapshot() -> Dictionary:
	var grid := EditorGrid.new()
	grid.terrain = terrain.duplicate()
	grid.heights = heights.duplicate()
	grid.edge = edge.duplicate()
	grid.holes = void_cells.duplicate()
	return _map_dict({"_editor_grid": grid}, false)


func to_dict(ground: Array = terrain, levels: PackedInt32Array = heights, edges: PackedByteArray = edge) -> Dictionary:
	return _map_dict(_encode_rows(ground, levels, edges), true)


func _map_dict(grid: Dictionary, save_holes: bool) -> Dictionary:
	var objs: Array = []
	for ob in objects:
		var o := {"id": ob["id"], "x": ob["x"], "y": ob["y"]}
		if float(ob["dx"]) != 0.0:
			o["dx"] = ob["dx"]
		if float(ob["dy"]) != 0.0:
			o["dy"] = ob["dy"]
		if int(ob["dir"]) != 0:
			o["dir"] = ob["dir"]
		if int(ob.get("h", -1)) >= 0:
			o["h"] = ob["h"]
		if ob.has("team"):
			o["team"] = ob["team"]
		objs.append(o)
	var pts := {}
	for k in points:
		pts[k] = [points[k].x, points[k].y]
	var ars := {}
	for k in areas:
		var r: Rect2i = areas[k]
		ars[k] = [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]
	var zs: Array = []
	for z in zones:
		var o := {"name": z["name"], "effect": z["effect"], "shape": z["shape"]}
		if z["shape"] == "circle":
			o["center"] = [z["center"].x, z["center"].y]
			o["radius"] = z["radius"]
		else:
			var r: Rect2i = z["rect"]
			o["rect"] = [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]
		if int(z.get("stacks", 1)) != 1:
			o["stacks"] = int(z["stacks"])
		zs.append(o)
	var ds: Array = []
	for d in deploy:
		var r: Rect2i = d["rect"]
		var o := {"name": d["name"], "role": d["role"], "rect": [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]}
		if d["role"] == "attack":
			o["dir"] = d["dir"]
		if int(d["team"]) >= 0:
			o["team"] = d["team"]
		if String(d.get("formation", "")) != "":
			o["formation"] = d["formation"]
		if bool(d.get("hold", false)):
			o["hold"] = true
		ds.append(o)
	var result := {"format": FORMAT, "version": VERSION, "name": name, "size": [width, height]}
	result.merge(grid)
	result.merge({"objects": objs, "points": pts, "areas": ars, "zones": zs, "deploy": ds, "gimmicks": gimmicks})
	for k in ["world", "weather", "bgm"]:
		if String(get(k)) != "":
			result[k] = String(get(k))
	if not gimmick_scripts.is_empty():
		result["gimmick_scripts"] = gimmick_scripts.duplicate(true)
	if sea!=64: result.sea=sea
	var overrides:=borders.export_at(width,Vector2i(width,height))
	if not overrides.is_empty(): result.edges=overrides
	if visual_threshold!=6: result.slope_threshold=visual_threshold
	if not cover.is_empty(): result.cover = Surface.encode(cover)
	if not side.is_empty(): result.side = Surface.encode(side)
	if save_holes:
		Footprint.set_ranges(result,void_cells)
	if not terrain_overrides.is_empty():
		result["terrain_overrides"] = terrain_overrides.duplicate(true)
	return result


# 地図ファイルの文字（行ごとに1行で、人が読みやすい形）
static func dict_to_text(m: Dictionary) -> String:
	var keys := ["format", "version", "sea", "void", "edges", "cover", "side", "slope_threshold", "name", "world", "weather", "bgm", "size", "terrain_palette", "terrain", "height", "edge", "objects", "points", "areas", "zones", "deploy", "gimmicks", "terrain_overrides", "gimmick_scripts"]
	var parts: Array[String] = []
	for k in keys:
		if not m.has(k):
			continue
		var v = m[k]
		if k in ["terrain", "height", "edge", "objects", "zones", "deploy"] and v.size() > 0:
			var rows: Array[String] = []
			for r in v:
				rows.append("  " + JSON.stringify(r))
			parts.append(' "%s": [\n%s\n ]' % [k, ",\n".join(rows)])
		else:
			parts.append(' "%s": %s' % [k, JSON.stringify(v)])
	return "{\n" + ",\n".join(parts) + "\n}\n"


# 新しい地図（全部 草地・高さ4）
static func blank_dict(w: int, h: int) -> Dictionary:
	var t_rows: Array[String] = []
	var h_rows: Array[String] = []
	var e_rows: Array[String] = []
	for y in h:
		t_rows.append("g".repeat(w))
		h_rows.append("04".repeat(w))
		e_rows.append("0".repeat(w))
	return {"format": FORMAT, "version": VERSION, "name": "新しい地図", "size": [w, h],
		"terrain_palette": {"g": "grass"}, "terrain": t_rows, "height": h_rows, "edge": e_rows,
		"objects": [], "points": {}, "areas": {}, "zones": []}
