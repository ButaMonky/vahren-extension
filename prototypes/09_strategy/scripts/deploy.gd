# 部隊の自動配置と、マップ切り替えのときの並べ直し。
#  - 戦闘が始まるとき：地図の配置区域（攻め側は来た方角、守り側は「守り側」）に部隊を並べる。
#    区域が無い地図では、攻め側は来た方角の端、守り側は真ん中に並べる（原作と同じ考え方）
#  - マップを切り替えるとき：
#      keep  （基本）同じ位置のまま。壁や水の上になったユニットは、近くの歩ける所へずらす
#      arrive        新しい地図の「到着」区域に、陣営ごとに部隊を並べ直す（隊列の形は保つ）
# 結果は地図と部隊の並びだけで決まる（乱数・時刻は使わない）ので、同じ種なら同じ結果になる。
extends RefCounted

const SLOT_SIDE := 5.0      # 横に並ぶ部隊の間かく（マス）
const SLOT_BACK := 6.0      # 前後の列の間かく（マス）


# 方角 → その方角から来た部隊が向く向き
static func facing_from(dir: String) -> Vector2:
	match dir:
		"north": return Vector2(0, 1)
		"south": return Vector2(0, -1)
		"east": return Vector2(-1, 0)
		_: return Vector2(1, 0)


static func walkable(map, c: Vector2i) -> bool:
	if not map.in_bounds(c):
		return false
	var i: int = map.idx(c)
	if map.obj_walk.size() > i and map.obj_walk[i] == 1:
		return true
	var td: Dictionary = map.terrain_defs.get(map.terrain[i], {})
	return bool(td.get("passable", true)) and map.blocked[i] == 0


# 一番近い歩けるマス（見つからなければ元のマス）
static func nearest_walkable(map, c: Vector2i) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, map.width - 1), clampi(c.y, 0, map.height - 1))
	if walkable(map, c):
		return c
	for r in range(1, maxi(map.width, map.height)):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if walkable(map, n):
					return n
	return c


static func fix_position(map, p: Vector2, fly: bool) -> Vector2:
	var q := Vector2(clampf(p.x, 0.5, map.width - 0.5), clampf(p.y, 0.5, map.height - 0.5))
	if fly:
		return q
	var c := Vector2i(floori(q.x), floori(q.y))
	var n := nearest_walkable(map, c)
	if n == c:
		return q
	return Vector2(n) + Vector2(0.5, 0.5)


# 陣営 team の配置区域（区域そのもの）を探す。無ければ空
static func deploy_items_for(map, team: int, side: Dictionary) -> Array:
	var role := String(side.get("role", "attack"))
	var dir := String(side.get("dir", "west" if team == 0 else "east"))
	var out: Array = []
	for d in map.deploy:
		if String(d["role"]) != role:
			continue
		if int(d["team"]) >= 0 and int(d["team"]) != team:
			continue
		if role == "attack" and String(d["dir"]) != dir and String(d["dir"]) != "any":
			continue
		out.append(d)
	return out


# 陣営 team の配置区域を探す（無ければ、原作風の決まった四角）
static func areas_for(map, team: int, side: Dictionary) -> Array[Rect2i]:
	var role := String(side.get("role", "attack"))
	var dir := String(side.get("dir", "west" if team == 0 else "east"))
	var out: Array[Rect2i] = []
	for d in map.deploy:
		if String(d["role"]) != role:
			continue
		if int(d["team"]) >= 0 and int(d["team"]) != team:
			continue
		if role == "attack" and String(d["dir"]) != dir and String(d["dir"]) != "any":
			continue
		out.append(d["rect"])
	if not out.is_empty():
		return out
	var W: int = map.width
	var H: int = map.height
	if role == "defend":
		out.append(Rect2i(W / 2 - 8, H / 2 - 6, 16, 12))
	elif role == "arrive":
		pass   # 到着区域が無いとき（呼び出し側が keep にする）
	else:
		match dir:
			"north": out.append(Rect2i(W / 5, 2, W * 3 / 5, 8))
			"south": out.append(Rect2i(W / 5, H - 10, W * 3 / 5, 8))
			"east": out.append(Rect2i(W - 10, H / 5, 8, H * 3 / 5))
			_: out.append(Rect2i(2, H / 5, 8, H * 3 / 5))
	return out


# 四角 r の中に、facing の向きを前にして n 個の位置を並べる（前の列から）
static func layout(r: Rect2i, n: int, facing: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var fwd := Vector2(signf(facing.x), 0) if absf(facing.x) >= absf(facing.y) else Vector2(0, signf(facing.y))
	var side := Vector2(-fwd.y, fwd.x)
	var c := Vector2(r.position) + Vector2(r.size) / 2.0
	var span_side := absf(side.x) * r.size.x + absf(side.y) * r.size.y
	var span_fwd := absf(fwd.x) * r.size.x + absf(fwd.y) * r.size.y
	var per_row := maxi(1, int(floor((span_side - 1.0) / SLOT_SIDE)) + 1)
	var front := c + fwd * (span_fwd / 2.0 - 1.5)
	for i in n:
		var row := i / per_row
		var col := i % per_row
		var in_row := mini(per_row, n - row * per_row)
		var off := (col - (in_row - 1) * 0.5) * SLOT_SIDE
		out.append(_clamp_in(r, front - fwd * (row * SLOT_BACK) + side * off))
	return out


static func _clamp_in(r: Rect2i, p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, r.position.x + 0.5, r.end.x - 0.5), clampf(p.y, r.position.y + 0.5, r.end.y - 0.5))


# 横一列の区域（城壁の上など）：部隊の人数ぶんの幅をとって、区域の長い向きに順に並べる
static func layout_line(r: Rect2i, sizes: Array, _facing: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var along_x := r.size.x >= r.size.y
	var total := 0.0
	for n in sizes:
		total += float(n) * 1.05 + 1.0
	var span := float(r.size.x if along_x else r.size.y)
	var t := maxf(0.0, (span - total) / 2.0)
	for n in sizes:
		var w := float(n) * 1.05 + 1.0
		var mid := t + w / 2.0
		var c := Vector2(r.position) + Vector2(r.size) / 2.0
		var p := Vector2(r.position.x + mid, c.y) if along_x else Vector2(c.x, r.position.y + mid)
		out.append(_clamp_in(r, p))
		t += w
	return out


# 戦闘の設定（stage）の部隊のうち、位置が書かれていない（または "auto": true の）部隊を並べる
# 部隊が「飛び道具の部隊」か（兵の半分以上が飛び道具。兵がいなければ隊長で決める）
static func _is_ranged(sq: Dictionary, unit_defs: Dictionary) -> bool:
	var r := 0
	var all := 0
	for tr in sq["troops"]:
		all += int(tr["count"])
		if bool(unit_defs.get(String(tr["type"]), {}).get("ranged", false)):
			r += int(tr["count"])
	if all == 0:
		return bool(unit_defs.get(String(sq["leader"]), {}).get("ranged", false))
	return r * 2 >= all


static func place_stage(map, stage: Dictionary, unit_defs: Dictionary = {}) -> void:
	var sides: Dictionary = stage.get("sides", {})
	for team in 2:
		var side: Dictionary = sides.get(str(team), {})
		var list: Array = []
		for s in stage["squads"]:
			if int(s["team"]) == team and (bool(s.get("auto", false)) or not s.has("x")):
				list.append(s)
		if list.is_empty():
			continue
		var rects := areas_for(map, team, side)
		var items := deploy_items_for(map, team, side)
		var other: Dictionary = sides.get(str(1 - team), {})
		var facing: Vector2
		if String(side.get("role", "attack")) == "defend":
			facing = -facing_from(String(other.get("dir", "west"))) if other.has("dir") else Vector2(-1, 0)
		else:
			facing = facing_from(String(side.get("dir", "west" if team == 0 else "east")))
		# 区域が複数あれば、順番に振り分ける。
		# 「動かずに守る（hold）」区域（城壁の上など）には飛び道具の部隊を、ほかの区域には近接の部隊を優先して入れる
		var per: Array = []
		for k in rects.size():
			per.append([])
		var hold_k: Array = []
		var free_k: Array = []
		for k in rects.size():
			if k < items.size() and bool(items[k].get("hold", false)):
				hold_k.append(k)
			else:
				free_k.append(k)
		if unit_defs.is_empty() or hold_k.is_empty() or free_k.is_empty():
			for i in list.size():
				per[i % rects.size()].append(list[i])
		else:
			var hi := 0
			var fi := 0
			for sq in list:
				if _is_ranged(sq, unit_defs):
					per[hold_k[hi % hold_k.size()]].append(sq)
					hi += 1
				else:
					per[free_k[fi % free_k.size()]].append(sq)
					fi += 1
		for k in rects.size():
			var line := k < items.size() and String(items[k].get("formation", "")) == "line"
			var hold := k < items.size() and bool(items[k].get("hold", false))
			var pts: Array[Vector2]
			if line:
				var sizes: Array = []
				for sq in per[k]:
					var cnt := 1
					for tr in sq["troops"]:
						cnt += int(tr["count"])
					sizes.append(cnt)
				pts = layout_line(rects[k], sizes, facing)
			else:
				pts = layout(rects[k], per[k].size(), facing)
			for i in per[k].size():
				var p := fix_position(map, pts[i], false)
				per[k][i]["x"] = p.x
				per[k][i]["y"] = p.y
				per[k][i]["facing"] = [facing.x, facing.y]
				if line:
					per[k][i]["formation"] = "line"
				if hold:
					per[k][i]["hold"] = true


# マップを切り替えるときの、ユニットの新しい位置（id の順）
static func relocate(new_map, sim, mode: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(sim.n)
	for i in sim.n:
		out[i] = fix_position(new_map, sim.pos[i], sim.fly[i] == 1)
	if mode != "arrive":
		return out
	for team in 2:
		var rects := areas_for(new_map, team, {"role": "arrive"})
		if rects.is_empty():
			continue   # 到着区域が無い陣営は、同じ位置のまま
		var squads: Array[int] = []
		for s in sim.squad_n:
			if sim.squad_alive[s] == 1 and sim.squad_team[s] == team:
				squads.append(s)
		var r: Rect2i = rects[0]
		var to_center := Vector2(new_map.width, new_map.height) / 2.0 - (Vector2(r.position) + Vector2(r.size) / 2.0)
		var facing := to_center.normalized() if to_center.length() > 0.1 else Vector2(1, 0)
		var pts := layout(r, squads.size(), facing)
		for k in squads.size():
			var s := squads[k]
			var lead: int = sim.squad_leader[s]
			var base: Vector2 = sim.pos[lead]
			for id in sim.squad_members[s]:
				if sim.alive[id] == 1:
					out[id] = fix_position(new_map, pts[k] + (sim.pos[id] - base), sim.fly[id] == 1)
	return out
