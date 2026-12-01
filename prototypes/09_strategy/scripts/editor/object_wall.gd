# 線を引いて城壁を作る。「物を置く」道具（tool_object.gd）のやり方の一つとして使う。
#   クリックで角を置く（Shift で縦・横・斜め 45 度にそろえる）。最初の角をクリックすると囲って作る。
#   Enter で今の線のまま作る、Backspace で最後の角を消す、Esc でやめる。Ctrl を押しながら置いた角は門にする。
#   壁は「箱の物」（石の城壁・木の足場・盛り土など、高さに合わせて絵をその場で作る物）を 1 マスずつ並べる。
#   角と、決めた間隔ごとに塔を立てる。囲ったときは、壁の内側に上る階段を決めた間隔で付ける。
extends RefCounted

var wall_id := "wall_stone"
var tower_id := "wall_tower"
var gate_id := "gate_wood"
var stairs_id := "stairs_stone"
var height := 18
var towers := true
var tower_gap := 8           # 0 = 角だけ
var tower_extra := 6         # 塔は壁より高く
var stairs := true
var stairs_gap := 12

var points: Array[Vector2i] = []
var gates := {}              # 門にする角 {Vector2i: true}


func clear() -> void:
	points.clear()
	gates.clear()


# Shift を押している間は、前の角から縦・横・斜め 45 度にそろえる。
func snap_point(c: Vector2i) -> Vector2i:
	if points.is_empty() or not Input.is_key_pressed(KEY_SHIFT): return c
	var a: Vector2i = points.back()
	var d := c - a
	if absi(d.x) > 2 * absi(d.y): return Vector2i(c.x, a.y)
	if absi(d.y) > 2 * absi(d.x): return Vector2i(a.x, c.y)
	var n := maxi(absi(d.x), absi(d.y))
	return a + Vector2i(signi(d.x) * n, signi(d.y) * n)


# 角を足す。最初の角を押したら true（囲って作る合図）。
func add(c: Vector2i) -> bool:
	c = snap_point(c)
	if points.size() >= 3 and c == points[0]: return true
	if not points.is_empty() and points.back() == c: return false
	points.append(c)
	if Input.is_key_pressed(KEY_CTRL): gates[c] = true
	return false


# 2 つのマスの間を、斜めにすき間ができないよう縦横につないだマスの列（始点を含み終点を含む）。
static func line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [a]
	var c := a
	var d := b - a
	var sx := signi(d.x)
	var sy := signi(d.y)
	var ax := absi(d.x)
	var ay := absi(d.y)
	var err := 0.0
	if ax >= ay:
		var slope := float(ay) / maxf(1.0, ax)
		for i in ax:
			c.x += sx
			err += slope
			if err >= 0.5:
				out.append(c)
				c.y += sy
				err -= 1.0
			out.append(c)
	else:
		var slope := float(ax) / maxf(1.0, ay)
		for i in ay:
			c.y += sy
			err += slope
			if err >= 0.5:
				out.append(c)
				c.x += sx
				err -= 1.0
			out.append(c)
	return out


# 角の並びから、壁の通るマスを順番に（重ならないように）並べる。
func cells(extra: Vector2i = Vector2i(-1, -1), closed := false) -> Array[Vector2i]:
	var corners := points.duplicate()
	if extra.x >= 0: corners.append(snap_point(extra))
	if closed and corners.size() >= 3: corners.append(corners[0])
	var out: Array[Vector2i] = []
	var seen := {}
	if corners.size() == 1:
		out.append(corners[0])
		return out
	for i in range(corners.size() - 1):
		for c in line(corners[i], corners[i + 1]):
			if seen.has(c): continue
			seen[c] = true
			out.append(c)
	return out


# 多角形の内側か（マスの真ん中で調べる）。
func _inside(p: Vector2) -> bool:
	var inside := false
	var n := points.size()
	for i in n:
		var a := Vector2(points[i]) + Vector2(0.5, 0.5)
		var b := Vector2(points[(i + 1) % n]) + Vector2(0.5, 0.5)
		if (a.y > p.y) != (b.y > p.y):
			var x := a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)
			if p.x < x: inside = not inside
	return inside


# 壁・塔・門・階段をまとめて置く。置けた数と見送った数を返す。
func build(ed, closed: bool) -> Dictionary:
	var run := cells(Vector2i(-1, -1), closed)
	var result := {"walls": 0, "towers": 0, "gates": 0, "stairs": 0, "skipped": 0}
	if run.is_empty(): return result
	var corner_set := {}
	for p in points: corner_set[p] = true
	var wall_sites: Array[Vector2i] = []
	var tower_sites: Array[Vector2i] = []
	var gate_sites: Array[Vector2i] = []
	var since := 0
	for i in run.size():
		var c := run[i]
		if gates.has(c):
			gate_sites.append(c)
			since += 1
			continue
		var is_tower := towers and (corner_set.has(c) or (tower_gap > 0 and since >= tower_gap))
		if is_tower:
			tower_sites.append(c)
			since = 0
		else:
			wall_sites.append(c)
			since += 1
	var wall_h := height if bool(ed.map.object_defs.get(wall_id, {}).get("adjustable", false)) else -1
	var placed: int = ed.place_object_line(wall_id, wall_sites, wall_h, 0)
	result.walls = placed
	result.skipped += wall_sites.size() - placed
	if not tower_sites.is_empty() and ed.map.object_defs.has(tower_id):
		var t: int = ed.place_object_line(tower_id, tower_sites, height + tower_extra, 0)
		result.towers = t
		result.skipped += tower_sites.size() - t
	if not gate_sites.is_empty() and ed.map.object_defs.has(gate_id):
		var g: int = ed.place_object_line(gate_id, gate_sites, -1, 0)
		result.gates = g
		result.skipped += gate_sites.size() - g
	if closed and stairs and stairs_gap > 0 and ed.map.object_defs.has(stairs_id):
		result.stairs = _build_stairs(ed, run, corner_set)
	return result


# 囲った壁の内側に、壁の上まで上る階段を付ける（壁から内側へ伸ばし、壁に向かって上る）。
func _build_stairs(ed, run: Array[Vector2i], corner_set: Dictionary) -> int:
	var step: int = int(ed.data["rules"].get("max_step", 6))
	var n := maxi(1, ceili(float(height) / maxf(1.0, float(step))))
	var count := 0
	var since := stairs_gap / 2
	var taken := {}
	for c in run: taken[c] = true
	for i in run.size():
		since += 1
		var c := run[i]
		if since < stairs_gap or corner_set.has(c) or gates.has(c): continue
		var prev := run[maxi(0, i - 1)]
		var next := run[mini(run.size() - 1, i + 1)]
		var along := next - prev
		var normals: Array[Vector2i] = []
		if absi(along.x) >= absi(along.y): normals = [Vector2i(0, 1), Vector2i(0, -1)]
		else: normals = [Vector2i(1, 0), Vector2i(-1, 0)]
		var inward := Vector2i.ZERO
		for nv in normals:
			if _inside(Vector2(c + nv) + Vector2(0.5, 0.5)): inward = nv
		if inward == Vector2i.ZERO: continue
		var sites: Array[Vector2i] = []
		var ok := true
		for k in range(n, 0, -1):
			var s := c + inward * k
			if not ed.map.in_bounds(s) or taken.has(s) or ed._object_at(s) >= 0 or ed.map.is_void(s):
				ok = false
				break
			sites.append(s)
		if not ok: continue
		var up: int = {Vector2i(1, 0): 2, Vector2i(-1, 0): 0, Vector2i(0, 1): 3, Vector2i(0, -1): 1}[inward]
		for k in sites.size():
			var hk := maxi(1, roundi(float(height) * (k + 1) / n))
			if ed.place_object(stairs_id, sites[k], hk, up):
				taken[sites[k]] = true
		count += 1
		since = 0
	return count


# 壁にできる物（足場になる箱の物と、柵）。
static func wall_choices(defs: Dictionary) -> Array:
	var out := []
	for id in defs:
		var d: Dictionary = defs[id]
		if id in ["stairs_stone", "wall_tower"]: continue
		if (d.has("block") and bool(d.get("walkable", false))) or String(d.get("category", "")) == "城" and not bool(d.get("passable", true)):
			out.append(id)
	out.sort()
	return out
