# 攻城の作戦（CPU の部隊）。設定は data/battle/siege_ai.json。
#   ふだんの動き（近くの敵の部隊を選んで向かう・階段を探して登る）は C++ が行う。
#   この係が口を出すのは「敵の部隊のどれにも歩いて行けない」ときだけ（城壁に囲まれて門が閉じている、など）。
#   そのとき部隊ごとに選択肢（城門を壊す・城壁を壊す・待つ）へ点数を付け、一番高いものを選ぶ。
#   点数の重みはデータで変えられる。どれかの敵に歩いて行けるようになったら（門が壊れた、など）、ふだんの動きに戻す。
# 決まった手順を埋め込まず、数字を変えて遊びながら調整する前提。
extends RefCounted

var cfg := {}
var roles := {}                 # 陣営 → "attack" / "defend" / "none"
var plans := {}                 # 部隊の番号 → {"kind": 選択肢, "target": 狙う部隊（建物）, "score": 点数}
var log: Array = []             # 決めたことの記録（試験と調整用）：[刻み, 部隊, 選択肢, 狙う部隊]
var _sim_ref: WeakRef
var sim:
	get: return _sim_ref.get_ref() if _sim_ref != null else null
	set(value): _sim_ref = weakref(value) if value != null else null


static func load_config(path := "res://data/battle/siege_ai.json") -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


func setup(p_sim, stage: Dictionary, p_cfg := {}) -> void:
	sim = p_sim
	cfg = p_cfg if not p_cfg.is_empty() else load_config()
	roles = {}
	var sides: Dictionary = stage.get("sides", {})
	for t in 2:
		var side: Dictionary = sides.get(str(t), {})
		var role := String(side.get("role", "none"))
		# 戦略から来た戦闘で攻め側が入れ替わっているとき
		if stage.has("_attack_team"):
			role = "attack" if int(stage["_attack_team"]) == t else "defend"
		roles[t] = role
	plans = {}
	log = []


func enabled() -> bool:
	return bool(cfg.get("enabled", false))


# 毎刻み呼ぶ（間隔ごとに考え直す）
func step() -> void:
	var s = sim
	if s == null or not enabled() or s.winner != -1:
		return
	var every := maxi(1, int(cfg.get("interval_ticks", 30)))
	if s.tick % every != every - 1:
		return
	think()


# 全部の CPU の部隊について考え直す
func think() -> void:
	var s = sim
	var regions_cache := {}
	# 同じ判断中、陣営・移動種・所属区域が同じなら到達できる敵も同じ。
	# 空配列は通常行動。攻城の採点と命令は部隊ごとに元の順で行う。
	var enemy_cache := {}
	var following := {}
	if s.native.has_method("get_following_squads"):
		for squad: int in s.native.get_following_squads():
			following[squad] = true
	var struct_by_squad := {}
	for st in s.structures.list:
		struct_by_squad[int(st["squad"])] = st
	for q in s.squad_n:
		# 付いて行く部隊・台本の待機・AI の台本の移動（battle_ai_script.gd。着くまで台本の命令）は考えない。
		if following.has(q) or s.scripted_squad_holds.has(q) or s.ai_scripts.moves.has(q):
			plans.erase(q)
			continue
		var t: int = s.squad_team[q]
		if s.squad_alive[q] == 0 or t > 1 or not s.auto_teams[t] or struct_by_squad.has(q):
			continue
		var leader: int = s.squad_leader[q]
		if leader < 0 or s.alive[leader] == 0 or s.fly[leader] == 1:
			continue
		var mt := _move_number(s, leader)
		if not regions_cache.has(mt):
			regions_cache[mt] = s.native.get_regions(mt)
		var regions: PackedInt32Array = regions_cache[mt]
		var own := _region(s, regions, s.pos[leader])
		var key := Vector3i(t, mt, own)
		var unreachable: Array[Vector2] = []
		if enemy_cache.has(key):
			unreachable = enemy_cache[key]
		else:
			for o in s.squad_n:
				if s.squad_alive[o] == 0 or s.squad_team[o] == t or struct_by_squad.has(o):
					continue
				var ol: int = s.squad_leader[o]
				if ol < 0 or s.alive[ol] == 0:
					continue
				if own < 0 or s.fly[ol] == 1 or _region(s, regions, s.pos[ol]) == own:
					unreachable.clear()
					break
				unreachable.append(s.pos[ol])
			enemy_cache[key] = unreachable
		if unreachable.is_empty():
			_release(q)
			continue
		var best := _choose(q, t, s.pos[leader], own, regions, unreachable, struct_by_squad, s.types[s.utype[leader]])
		_apply(q, best)


func _move_number(s, unit: int) -> int:
	var mv := String(s.types[s.utype[unit]].get("move", "foot"))
	if mv in ["foot", "", "walk"]:
		return 0
	var k: int = s.move_ids.find(mv)
	return k + 2 if k >= 0 else 0


func _region(s, regions: PackedInt32Array, p: Vector2) -> int:
	var c := Vector2i(floori(p.x), floori(p.y))
	if not s.map.in_bounds(c):
		return -1
	var i: int = s.map.idx(c)
	return regions[i] if i < regions.size() else -1


# 選択肢ごとの点数を出して、一番高いものを返す
func _choose(q: int, t: int, at: Vector2, own: int, regions: PackedInt32Array, enemies: Array[Vector2], struct_by_squad: Dictionary, utype: Dictionary) -> Dictionary:
	var s = sim
	var opts: Dictionary = cfg.get("options", {})
	var role := String(roles.get(t, "none"))
	var allowed: Array = cfg.get("roles", {}).get(role, ["wait"])
	var ranged: bool = bool(utype.get("ranged", false))
	var mul: Dictionary = cfg.get("ranged", {}) if ranged else {}
	var cands: Array = []
	if allowed.has("wait"):
		var w: Dictionary = opts.get("wait", {})
		var sc := float(w.get("score", 0)) + (float(w.get("defender_bonus", 0)) if role == "defend" else 0.0)
		cands.append({"kind": "wait", "target": -1, "score": sc * float(mul.get("wait", 1.0))})
	for sq in struct_by_squad:
		var st: Dictionary = struct_by_squad[sq]
		if st["state"] == "broken":
			continue
		var u: int = st["unit"]
		if u < 0 or s.alive[u] == 0:
			continue
		var owner: int = s.team[u]
		if owner == t and bool(cfg.get("never_break_own", true)):
			continue
		var def: Dictionary = st["ob"]["def"]
		var kind := "break_gate" if bool(def.get("siege_target", false)) else "break_wall"
		if not allowed.has(kind):
			continue
		# 自分の側から近づけて、向こう側が別の区域（中）に面している物だけ
		var touch := _faces(s, st["ob"], regions, own)
		if not touch:
			continue
		var o: Dictionary = opts.get(kind, {})
		var p: Vector2 = s.pos[u]
		var near := INF
		for e in enemies:
			near = minf(near, p.distance_to(e))
		var hurt: float = 1.0 - s.hp[u] / maxf(1.0, s.max_hp[u])
		var sc: float = float(o.get("score", 0)) - float(o.get("per_cell", 1.0)) * at.distance_to(p) - float(o.get("near_enemy_per_cell", 0.0)) * near + float(o.get("damaged_bonus", 0.0)) * hurt
		# 同じ物にもう向かっている部隊が多いほど点数を下げる（押し合いを避け、別の門や壁へ散る）
		var crowd := 0
		for other in plans:
			if other != q and int(plans[other].get("target", -1)) == int(sq):
				crowd += 1
		sc -= float(o.get("crowd_per_squad", 0.0)) * crowd
		cands.append({"kind": kind, "target": int(sq), "score": sc * float(mul.get(kind, 1.0))})
	var best := {"kind": "wait", "target": -1, "score": -INF}
	for c in cands:
		# 同じ点数なら、建物の番号の小さい方（並び順に左右されない）
		if c.score > best.score or (c.score == best.score and c.target >= 0 and (best.target < 0 or c.target < best.target)):
			best = c
	# 乗り換えは、今の作戦より switch_margin 以上よいときだけ
	if plans.has(q):
		var cur: Dictionary = plans[q]
		for c in cands:
			if c.kind == cur.kind and c.target == cur.target:
				if best.score < c.score + float(cfg.get("switch_margin", 0)):
					return c
	return best


# 物の足元の隣に、自分の区域のマスと、別の区域（または入れないマス）があるか
func _faces(s, ob: Dictionary, regions: PackedInt32Array, own: int) -> bool:
	var mine := false
	var other := false
	var cells: Array[Vector2i] = s.map.object_cells(ob)
	for c in cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if cells.has(n) or not s.map.in_bounds(n):
				continue
			var r: int = regions[s.map.idx(n)]
			if r == own:
				mine = true
			elif r >= 0:
				other = true
	return mine and other


func _apply(q: int, best: Dictionary) -> void:
	var s = sim
	if best.score == -INF:
		_release(q)
		return
	var cur: Dictionary = plans.get(q, {})
	plans[q] = best
	if cur.get("kind", "") == best.kind and int(cur.get("target", -2)) == best.target:
		return
	log.append([s.tick, q, best.kind, best.target])
	if best.kind == "wait":
		s.native.order_move(q, s.pos[s.squad_leader[q]])
	else:
		s.native.order_attack(q, best.target)


# 作戦をやめて、C++ のふだんの動きに戻す
func _release(q: int) -> void:
	if not plans.has(q):
		return
	plans.erase(q)
	log.append([sim.tick, q, "release", -1])
	sim.native.release_squad(q)
