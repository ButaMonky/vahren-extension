# 戦闘の計算。画面なしで動く。1秒に tick_rate 回 step() を呼んで進める。
# 同じ地図・同じ配置・同じ乱数の種なら、必ず同じ結果になるように作る。
#  - ユニットはいつも id の順に処理する（辞書の並び順に頼らない）
#  - 乱数はこのクラスの rng だけを使う
#  - 画面の座標や描く順番は一切使わない
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")

# 8方向。順番も結果に影響するので固定しておく。
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]
const INF := 1 << 29


class Unit:
	var id := 0
	var team := 0
	var type_id := ""
	var t := {}               # 兵種の定義（units.json）
	var pos := Vector2.ZERO   # 足元の位置（マス単位）
	var hp := 0.0
	var cooldown := 0.0
	var target_id := -1
	var facing := Vector2.RIGHT
	var alive := true
	var radius := 0.5         # 戦場で占める広さ（半径・マス単位）
	var move := "foot"
	var effects := PackedStringArray()   # 今かかっている効果の名前（地形・影響範囲から。強さの計算はまだしない）


var map: BattleMap
var rules := {}
var units: Array[Unit] = []
var rng := RandomNumberGenerator.new()
var seed_value := 0
var tick := 0
var dt := 1.0 / 30.0
var winner := -1              # -1:続行中 0:青の勝ち 1:赤の勝ち 2:時間切れ
var events: Array = []        # この刻みで起きたこと（表示側が読む）
var _fields := {}             # "陣営:移動の種類" → 流れ場（PackedInt32Array）


func setup(p_map: BattleMap, stage: Dictionary, unit_defs: Dictionary, p_rules: Dictionary, p_seed: int) -> void:
	map = p_map
	rules = p_rules
	seed_value = p_seed
	rng.seed = p_seed
	dt = 1.0 / float(rules["tick_rate"])
	units.clear()
	var next_id := 0
	for p in stage["units"]:
		var u := Unit.new()
		u.id = next_id
		next_id += 1
		u.team = int(p["team"])
		u.type_id = String(p["type"])
		u.t = unit_defs[u.type_id]
		u.pos = Vector2(float(p["x"]), float(p["y"]))
		u.hp = float(u.t["hp"])
		u.radius = float(u.t["radius"])
		u.move = String(u.t["move"])
		u.cooldown = rng.randf_range(0.0, float(u.t["cooldown"]))
		u.facing = Vector2.RIGHT if u.team == 0 else Vector2.LEFT
		u.effects = map.effects_at(u.pos, u.move)
		units.append(u)
	tick = 0
	winner = -1
	_rebuild_fields()


func get_unit(id: int) -> Unit:
	return units[id] if id >= 0 and id < units.size() else null


# ユニットが立っている所の高さ（段）
func unit_height(u: Unit) -> int:
	return map.h_at_pos(u.pos)


func step() -> void:
	events.clear()
	if winner != -1:
		return
	tick += 1
	_rebuild_some_fields()
	for u in units:
		if u.alive:
			_update_unit(u)
	_separate()
	for u in units:
		if u.alive:
			u.effects = map.effects_at(u.pos, u.move)
	_check_end()


# ---- 1体ぶんの行動：狙う → 届けば攻撃、届かなければ近づく ----
func _update_unit(u: Unit) -> void:
	var tgt := get_unit(u.target_id)
	if tgt == null or not tgt.alive or tick % int(rules["retarget_interval_ticks"]) == 0:
		tgt = _nearest_enemy(u)
		u.target_id = tgt.id if tgt != null else -1
	u.cooldown = maxf(0.0, u.cooldown - dt)
	if tgt == null:
		return
	if _can_attack(u, tgt):
		u.facing = (tgt.pos - u.pos).normalized() if tgt.pos != u.pos else u.facing
		if u.cooldown <= 0.0:
			_attack(u, tgt)
			u.cooldown = float(u.t["cooldown"])
	else:
		_move_toward(u, tgt)


func _nearest_enemy(u: Unit) -> Unit:
	var best: Unit = null
	var best_d := INF * 1.0
	for o in units:
		if not o.alive or o.team == u.team:
			continue
		var d := u.pos.distance_to(o.pos) - o.radius
		if d < best_d:
			best_d = d
			best = o
	return best


# 届くか：体と体のすき間が射程以内。
# 弓は高い所ほど射程が伸びる。近接は高さの差が大きいと届かない。
func _can_attack(u: Unit, o: Unit) -> bool:
	var gap := u.pos.distance_to(o.pos) - u.radius - o.radius
	var dh := unit_height(u) - unit_height(o)
	var reach := float(u.t["range"])
	if bool(u.t["ranged"]):
		reach += float(rules["ranged_range_per_step"]) * maxi(0, dh)
	elif absi(dh) > int(rules["melee_max_height_diff"]):
		return false
	return gap <= reach


func _attack(u: Unit, o: Unit) -> void:
	var dh := clampi(unit_height(u) - unit_height(o), 0, int(rules["high_ground_damage_max_steps"]))
	var base := maxf(1.0, float(u.t["atk"]) - float(o.t["def"]))
	var high := 1.0 + float(rules["high_ground_damage_per_step"]) * dh
	var r := float(rules["damage_random"])
	var dmg := base * high * (1.0 + rng.randf_range(-r, r))
	o.hp -= dmg
	events.append({"type": "hit", "from": u.id, "to": o.id, "ranged": bool(u.t["ranged"]), "dmg": dmg, "high": dh > 0})
	if o.hp <= 0.0:
		o.alive = false
		o.hp = 0.0
		events.append({"type": "death", "id": o.id})


# ---- 移動：流れ場（敵までの道のりの地図）を坂を下るようにたどる ----
func _move_toward(u: Unit, tgt: Unit) -> void:
	var c := map.cell_of(u.pos)
	var field: PackedInt32Array = _fields.get("%d:%s" % [u.team, u.move], PackedInt32Array())
	var goal := tgt.pos
	if field.size() > 0:
		var best := c
		var best_v: int = field[map.idx(c)]
		for d in DIRS:
			var n := c + d
			if not map.can_step(c, n, u.move):
				continue
			if d.x != 0 and d.y != 0:
				# 斜めは、角をすり抜けないよう両隣も通れるときだけ
				if not map.can_step(c, c + Vector2i(d.x, 0), u.move) or not map.can_step(c, c + Vector2i(0, d.y), u.move):
					continue
			var v: int = field[map.idx(n)]
			if v < best_v:
				best_v = v
				best = n
		if best != c:
			goal = Vector2(best) + Vector2(0.5, 0.5)
	var to := goal - u.pos
	var dist := to.length()
	if dist < 0.0001:
		return
	var speed := float(u.t["speed"])
	if u.move != "fly":
		speed *= 10.0 / float(map.terrain_def(c)["move_cost"])
	var step_len := minf(dist, speed * dt)
	var new_pos := u.pos + to / dist * step_len
	var nc := map.cell_of(new_pos)
	if nc != c and u.move != "fly":
		var up := map.h_at(nc) - map.h_at(c)
		if up > 0:
			step_len *= float(rules["uphill_speed"])
		elif up < 0:
			step_len *= float(rules["downhill_speed"])
		new_pos = u.pos + to / dist * step_len
		nc = map.cell_of(new_pos)
	if nc == c or map.can_step(c, nc, u.move):
		u.pos = new_pos
		u.facing = to / dist


# 流れ場：敵のいるマスを0として、各マスから敵までの道のりの重さを入れた地図。
# ダイクストラ法（近い所から順に確定させていく方法）で作る。
# 必要な組み合わせ（陣営×移動の種類）だけを作り、一度に全部ではなく1刻みに1枚ずつ作り直す。
func _field_keys() -> Array:
	var keys := []
	for u in units:
		if not u.alive:
			continue
		var k := "%d:%s" % [u.team, u.move]
		if not keys.has(k):
			keys.append(k)
	keys.sort()
	return keys


func _rebuild_fields() -> void:
	_fields.clear()
	for k in _field_keys():
		_rebuild_field(k)


func _rebuild_some_fields() -> void:
	var keys := _field_keys()
	var interval := int(rules["field_interval_ticks"])
	var slot := tick % interval
	if slot < keys.size():
		_rebuild_field(keys[slot])


func _rebuild_field(key: String) -> void:
	var parts := key.split(":")
	_fields[key] = _build_field(int(parts[0]), parts[1])


var _heap := PackedInt64Array()
var _hsize := 0


func _build_field(team: int, move: String) -> PackedInt32Array:
	var n := map.width * map.height
	var edges: Dictionary = map.incoming_edges(move)
	var nb: PackedInt32Array = edges["nb"]
	var cost: PackedInt32Array = edges["cost"]
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(INF)
	_hsize = 0
	for o in units:
		if not o.alive or o.team == team:
			continue
		var r := ceili(o.radius)
		var oc := map.cell_of(o.pos)
		for yy in range(-r, r + 1):
			for xx in range(-r, r + 1):
				var c := oc + Vector2i(xx, yy)
				if not map.in_bounds(c) or Vector2(xx, yy).length() > o.radius + 0.5:
					continue
				var i := map.idx(c)
				if dist[i] > 0:
					dist[i] = 0
					_push(i)
	while _hsize > 0:
		var key := _pop()
		var d := int(key >> 20)
		var i := int(key & 0xFFFFF)
		if d > dist[i]:
			continue
		var base := i * 8
		for k in 8:
			var from := nb[base + k]
			if from < 0:
				continue
			var nd := d + cost[base + k]
			if nd < dist[from]:
				dist[from] = nd
				_push((nd << 20) | from)
	return dist


# 二分ヒープ（いちばん小さい値をすぐ取り出せる入れ物）。「重さ<<20 | マス番号」を1つの整数で入れる。
func _push(v: int) -> void:
	if _hsize >= _heap.size():
		_heap.resize(maxi(64, _heap.size() * 2))
	var k := _hsize
	_hsize += 1
	while k > 0:
		var p := (k - 1) >> 1
		var pv := _heap[p]
		if pv <= v:
			break
		_heap[k] = pv
		k = p
	_heap[k] = v


func _pop() -> int:
	var top := _heap[0]
	_hsize -= 1
	if _hsize > 0:
		var v := _heap[_hsize]
		var k := 0
		while true:
			var l := k * 2 + 1
			if l >= _hsize:
				break
			var m := l
			if l + 1 < _hsize and _heap[l + 1] < _heap[l]:
				m = l + 1
			if _heap[m] >= v:
				break
			_heap[k] = _heap[m]
			k = m
		_heap[k] = v
	return top


# ---- 押し合い：重なったユニットを離す。大きいほど押されにくい ----
func _separate() -> void:
	var count := units.size()
	for i in count:
		var a := units[i]
		if not a.alive:
			continue
		for j in range(i + 1, count):
			var b := units[j]
			if not b.alive or (a.move == "fly") != (b.move == "fly"):
				continue
			var d := b.pos - a.pos
			var min_d := a.radius + b.radius
			var len := d.length()
			if len >= min_d:
				continue
			var nrm := d / len if len > 0.0001 else Vector2(1, 0)
			var over := min_d - len
			var wa := b.radius * b.radius / (a.radius * a.radius + b.radius * b.radius)
			_try_move(a, a.pos - nrm * over * wa)
			_try_move(b, b.pos + nrm * over * (1.0 - wa))


func _try_move(u: Unit, p: Vector2) -> void:
	var c := map.cell_of(u.pos)
	var nc := map.cell_of(p)
	if nc == c or map.can_step(c, nc, u.move):
		u.pos = p


func _check_end() -> void:
	var alive := [0, 0]
	for u in units:
		if u.alive:
			alive[u.team] += 1
	if alive[0] == 0:
		winner = 1
	elif alive[1] == 0:
		winner = 0
	elif tick >= int(float(rules["time_limit_sec"]) * float(rules["tick_rate"])):
		winner = 2


func alive_count(team: int) -> int:
	var n := 0
	for u in units:
		if u.alive and u.team == team:
			n += 1
	return n


# 結果を文字列にしたもの。同じ種で2回回して、これが一致すれば再現できている。
func checksum() -> String:
	var parts := PackedStringArray()
	parts.append("tick=%d winner=%d" % [tick, winner])
	for u in units:
		parts.append("%d:%.5f,%.5f,%.3f" % [u.id, u.pos.x, u.pos.y, u.hp])
	return "|".join(parts)
