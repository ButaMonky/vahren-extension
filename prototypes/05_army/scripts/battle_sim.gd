# 戦闘の計算（試作05：部隊と大軍）。画面なしで動く。1秒に tick_rate 回 step() を呼んで進める。
# 同じ地図・同じ配置・同じ命令・同じ乱数の種なら、必ず同じ結果になるように作る。
#  - ユニット・部隊はいつも id の順に処理する（辞書の並び順に頼らない）
#  - 乱数はこのクラスの rng だけを使う
#  - プレイヤーの命令は「何刻み目に、どの部隊へ、何を」を order_log に記録する（同じ命令を同じ刻みに与えれば再現できる）
#
# 部隊（Squad）
#  - 隊長1人＋兵。兵は隊長の後ろに隊列を組み、隊長について行く
#  - 部隊への命令：移動（その場所へ行って止まる）・攻撃（相手の部隊を追いかける）
#  - 兵は近く（engage_radius マス以内）に敵がいれば隊列を離れて戦い、いなければ隊列に戻る
#  - 弓兵は射程内に敵がいれば、その場で撃つ（隊列は崩さない）
#  - 隊長が倒れたら、残った兵の中で id がいちばん小さい者が隊長を継ぐ（仮の決まり）
#  - CPU の部隊（auto）は、ときどき一番近い敵の部隊を選んで攻撃に向かう
#
# 軽くするための工夫
#  - 空間グリッド：地図を2マス四方の区画に分け、区画ごとにユニットを登録する。近くの敵探しや押し合いは近くの区画だけ見る
#  - 敵探しは毎刻みではなく、ユニットごとにずらして数刻みに1回
#  - 道探し（A*）は部隊の隊長だけ。命令が変わったときと、ときどきの探し直しだけ
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")
const INF := 1 << 29
const CELL := 1                       # 空間グリッドの1区画の大きさ（マス）


class Unit:
	var id := 0
	var team := 0
	var type_id := ""
	var t := {}                       # 兵種の定義（units.json）
	var pos := Vector2.ZERO           # 足元の位置（マス単位）
	var hp := 0.0
	var max_hp := 0.0
	var cooldown := 0.0
	var target_id := -1
	var facing := Vector2.RIGHT
	var alive := true
	var radius := 0.5                 # 戦場で占める広さ（半径・マス単位）
	var move := "foot"
	var fly := false
	var effects := PackedStringArray()   # 今かかっている効果（範囲に入っている間だけ）
	var squad_id := -1
	var h := 0                        # 立っているマスの高さ（毎刻みの初めに入れる）
	var next_search := 0              # 次に敵を探す刻み（毎刻み探すと重いので、ユニットごとにずらして数刻みに1回）
	var slot := Vector2.ZERO          # 隊列の中の位置（x=前後、y=左右。隊長から見て）
	# よく使う兵種の値（辞書を引かないで済むように写しておく）
	var atk := 0.0
	var def := 0.0
	var reach := 0.0
	var ranged := false
	var cooldown_max := 1.0
	var speed := 1.0


class Squad:
	var id := 0
	var team := 0
	var leader_id := -1
	var members: Array[int] = []      # 隊長も含む（id の順）
	var facing := Vector2.RIGHT
	var order := "none"               # none / move / attack
	var goal := Vector2.ZERO
	var target_squad := -1
	var path := PackedVector2Array()
	var path_i := 0
	var path_tick := -1000
	var manual := false               # プレイヤーが命令した部隊（CPU は命令を上書きしない）
	var alive := true


var map: BattleMap
var rules := {}
var units: Array[Unit] = []
var squads: Array[Squad] = []
var rng := RandomNumberGenerator.new()
var seed_value := 0
var tick := 0
var dt := 1.0 / 30.0
var winner := -1                      # -1:続行中 0:青の勝ち 1:赤の勝ち 2:時間切れ
var events: Array = []                # この刻みで起きたこと（表示側が読む）
var prof_ne := 0
var prof_nc := 0
var prof := [0, 0, 0, 0]             # 測定用：グリッド・部隊・ユニット・押し合いにかかった時間（マイクロ秒の合計）
var order_log: Array = []             # [刻み, 部隊id, 命令, 引数]
var auto_teams := [true, true]        # CPU が命令を出す陣営（プレイヤーが命令した部隊は除く）

var _grid_w := 0
var _grid_h := 0
var _head := PackedInt32Array()       # 区画ごとの最初のユニット（無ければ -1）
var _next := PackedInt32Array()       # ユニットごとの、同じ区画の次のユニット
var _speed_cell := PackedFloat32Array()   # マスごとの速さの倍率（地形の move_cost から）
var _walk := PackedByteArray()        # マスごとに、歩きで入れるか（地形と、通れないオブジェクト）
var _hts := PackedInt32Array()        # マスごとの高さ（地図の写し）
var _max_step := 6
var _mw := 0
var _mh := 0
var _engage := 5.0
var _retarget := 10


func setup(p_map: BattleMap, stage: Dictionary, unit_defs: Dictionary, p_rules: Dictionary, p_seed: int) -> void:
	map = p_map
	rules = p_rules
	seed_value = p_seed
	rng.seed = p_seed
	dt = 1.0 / float(rules["tick_rate"])
	_engage = float(rules.get("engage_radius", 5.0))
	_retarget = int(rules["retarget_interval_ticks"])
	units.clear()
	squads.clear()
	order_log.clear()
	for s in stage["squads"]:
		var sq := Squad.new()
		sq.id = squads.size()
		sq.team = int(s["team"])
		sq.facing = Vector2(float(s["facing"][0]), float(s["facing"][1])).normalized()
		var lp := Vector2(float(s["x"]), float(s["y"]))
		var leader := _add_unit(sq, String(s["leader"]), unit_defs, lp)
		sq.leader_id = leader.id
		var troops := []
		for tr in s["troops"]:
			for i in int(tr["count"]):
				troops.append(String(tr["type"]))
		var slots := _formation(troops.size())
		for i in troops.size():
			var u := _add_unit(sq, troops[i], unit_defs, lp)
			u.slot = slots[i]
			u.pos = _slot_world(sq, lp, u.slot)
			if not map.in_bounds(map.cell_of(u.pos)):
				u.pos = lp
		squads.append(sq)
	_grid_w = (map.width + CELL - 1) / CELL
	_grid_h = (map.height + CELL - 1) / CELL
	_head.resize(_grid_w * _grid_h)
	_next.resize(units.size())
	_mw = map.width
	_mh = map.height
	_max_step = int(rules["max_step"])
	_hts = map.heights
	_speed_cell.resize(_mw * _mh)
	_walk.resize(_mw * _mh)
	for i in _mw * _mh:
		var td: Dictionary = map.terrain_defs[map.terrain[i]]
		_speed_cell[i] = 10.0 / float(td["move_cost"])
		_walk[i] = 1 if bool(td.get("passable", true)) and map.blocked[i] == 0 else 0
	for u in units:
		u.effects = map.effects_at(u.pos, u.move)
	# 道探しの下ごしらえを先に作っておく（戦闘中に一瞬止まらないように）
	map.incoming_edges("foot")
	map.incoming_edges("fly")
	tick = 0
	winner = -1


func _add_unit(sq: Squad, type_id: String, unit_defs: Dictionary, p: Vector2) -> Unit:
	var u := Unit.new()
	u.id = units.size()
	u.team = sq.team
	u.type_id = type_id
	u.t = unit_defs[type_id]
	u.pos = p
	u.hp = float(u.t["hp"])
	u.max_hp = u.hp
	u.radius = float(u.t["radius"])
	u.move = String(u.t["move"])
	u.fly = u.move == "fly"
	u.atk = float(u.t["atk"])
	u.def = float(u.t["def"])
	u.reach = float(u.t["range"])
	u.ranged = bool(u.t["ranged"])
	u.cooldown_max = float(u.t["cooldown"])
	u.speed = float(u.t["speed"])
	u.cooldown = rng.randf_range(0.0, u.cooldown_max)
	u.facing = sq.facing
	u.squad_id = sq.id
	u.next_search = u.id % _retarget
	sq.members.append(u.id)
	units.append(u)
	return u


# 兵 n 人の隊列（隊長の後ろに、横 cols 人 × 何列か）。x = 前（+）後（-）、y = 左右
func _formation(n: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if n == 0:
		return out
	var cols := clampi(int(ceil(sqrt(n * 1.6))), 1, 6)
	var sp := 1.05
	for i in n:
		var row := i / cols
		var col := i % cols
		var in_row := mini(cols, n - row * cols)
		out.append(Vector2(-1.1 - row * sp, (col - (in_row - 1) * 0.5) * sp))
	return out


func _slot_world(sq: Squad, leader_pos: Vector2, slot: Vector2) -> Vector2:
	var f := sq.facing
	var side := Vector2(-f.y, f.x)
	return leader_pos + f * slot.x + side * slot.y


func get_unit(id: int) -> Unit:
	return units[id] if id >= 0 and id < units.size() else null


func unit_height(u: Unit) -> int:
	return map.h_at_pos(u.pos)


# ---- 命令（プレイヤーから） ----
func order_move(squad_id: int, p: Vector2) -> void:
	var sq := squads[squad_id]
	sq.manual = true
	sq.order = "move"
	sq.goal = p
	sq.target_squad = -1
	sq.path_tick = -1000
	order_log.append([tick, squad_id, "move", p])


func order_attack(squad_id: int, target: int) -> void:
	var sq := squads[squad_id]
	sq.manual = true
	sq.order = "attack"
	sq.target_squad = target
	sq.path_tick = -1000
	order_log.append([tick, squad_id, "attack", target])


func step() -> void:
	events.clear()
	if winner != -1:
		return
	tick += 1
	var t0 := Time.get_ticks_usec()
	_build_grid()
	var t1 := Time.get_ticks_usec()
	for sq in squads:
		if sq.alive:
			_update_squad(sq)
	var t2 := Time.get_ticks_usec()
	for u in units:
		if u.alive:
			_update_unit(u)
	var t3 := Time.get_ticks_usec()
	_separate()
	var t4 := Time.get_ticks_usec()
	prof[0] += t1 - t0
	prof[1] += t2 - t1
	prof[2] += t3 - t2
	prof[3] += t4 - t3
	if tick % 10 == 0:
		for u in units:
			if u.alive:
				u.effects = map.effects_at(u.pos, u.move)
	_check_end()


# ---- 空間グリッド ----
func _build_grid() -> void:
	_head.fill(-1)
	for i in range(units.size() - 1, -1, -1):   # 逆順に入れると、区画の中は id の小さい順に並ぶ
		var u := units[i]
		if not u.alive:
			continue
		var g := _gidx(u.pos)
		_next[i] = _head[g]
		_head[g] = i
		u.h = _hts[_cidx(u.pos)]


# 位置 → マス番号（地図の外は端のマス）
func _cidx(p: Vector2) -> int:
	return clampi(int(p.y), 0, _mh - 1) * _mw + clampi(int(p.x), 0, _mw - 1)


# マス a からマス b へ入れるか（b が地図の中であること）
func _ok(a: int, b: int, fly: bool) -> bool:
	if fly:
		return true
	return _walk[b] == 1 and absi(_hts[b] - _hts[a]) <= _max_step


func _in_map(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x < _mw and p.y < _mh


func _gidx(p: Vector2) -> int:
	var gx := clampi(int(p.x) / CELL, 0, _grid_w - 1)
	var gy := clampi(int(p.y) / CELL, 0, _grid_h - 1)
	return gy * _grid_w + gx


# 位置 p から半径 r マス以内で、一番近い敵（体のすき間で比べる）。いなければ null
func _nearest_enemy(u: Unit, r: float) -> Unit:
	var best: Unit = null
	var best_d := r
	var g0x := clampi(int(u.pos.x - r) / CELL, 0, _grid_w - 1)
	var g1x := clampi(int(u.pos.x + r) / CELL, 0, _grid_w - 1)
	var g0y := clampi(int(u.pos.y - r) / CELL, 0, _grid_h - 1)
	var g1y := clampi(int(u.pos.y + r) / CELL, 0, _grid_h - 1)
	for gy in range(g0y, g1y + 1):
		for gx in range(g0x, g1x + 1):
			var i := _head[gy * _grid_w + gx]
			while i >= 0:
				var o := units[i]
				if o.team != u.team:
					var d := u.pos.distance_to(o.pos) - o.radius - u.radius
					if d < best_d or (d == best_d and best != null and o.id < best.id):
						best_d = d
						best = o
				i = _next[i]
	return best


# ---- 部隊：命令に従って隊長の行き先を決める ----
func _update_squad(sq: Squad) -> void:
	var leader := units[sq.leader_id]
	if not leader.alive:
		_promote(sq)
		if not sq.alive:
			return
		leader = units[sq.leader_id]
	# CPU の部隊は、ときどき一番近い敵の部隊を選び直す
	if auto_teams[sq.team] and not sq.manual and (tick + sq.id * 7) % 60 == 1:
		var best := -1
		var best_d := INF * 1.0
		for o in squads:
			if not o.alive or o.team == sq.team:
				continue
			var d := leader.pos.distance_squared_to(units[o.leader_id].pos)
			if d < best_d:
				best_d = d
				best = o.id
		if best >= 0 and (sq.order != "attack" or sq.target_squad != best):
			sq.order = "attack"
			sq.target_squad = best
			sq.path_tick = -1000
	if sq.order == "attack":
		if sq.target_squad < 0 or not squads[sq.target_squad].alive:
			sq.order = "none"
			sq.manual = false if auto_teams[sq.team] else sq.manual
			sq.path = PackedVector2Array()
			return
		var tgt := units[squads[sq.target_squad].leader_id].pos
		# 相手は動くので、ときどき道を探し直す
		if tick - sq.path_tick > 45 + (sq.id % 15) or sq.goal.distance_to(tgt) > 4.0:
			sq.goal = tgt
			_make_path(sq, leader)
	elif sq.order == "move":
		if sq.path_tick < 0:
			_make_path(sq, leader)


func _promote(sq: Squad) -> void:
	for id in sq.members:
		if units[id].alive:
			sq.leader_id = id
			var u := units[id]
			# 新しい隊長を基準に隊列を作り直す
			var rest := []
			for j in sq.members:
				if j != id and units[j].alive:
					rest.append(j)
			var slots := _formation(rest.size())
			for k in rest.size():
				units[rest[k]].slot = slots[k]
			u.slot = Vector2.ZERO
			events.append({"type": "promote", "squad": sq.id, "id": id})
			return
	sq.alive = false


# 隊長の道（A*）。行き先のマスから逆向きに探し、見つかった道を隊長の側からたどる
func _make_path(sq: Squad, leader: Unit) -> void:
	sq.path_tick = tick
	sq.path = map.find_path(map.cell_of(leader.pos), map.cell_of(sq.goal), leader.move)
	sq.path_i = 0


# 隊長が次に向かう点（道があれば道の上、無ければ行き先）
func _leader_goal(sq: Squad, leader: Unit) -> Vector2:
	while sq.path_i < sq.path.size() and leader.pos.distance_to(sq.path[sq.path_i]) < 0.6:
		sq.path_i += 1
	if sq.path_i < sq.path.size():
		return sq.path[sq.path_i]
	return sq.goal


# ---- 1体ぶんの行動 ----
func _update_unit(u: Unit) -> void:
	u.cooldown = maxf(0.0, u.cooldown - dt)
	var sq := squads[u.squad_id]
	var is_leader := sq.leader_id == u.id
	# 狙う敵：数刻みに1回（ユニットごとにずらす）、または狙っていた敵が倒れたとき選び直す
	var tgt := get_unit(u.target_id)
	if tgt != null and not tgt.alive:
		tgt = null
		u.target_id = -1
		u.next_search = tick      # 相手が倒れたら、すぐ次を探す
	if tick >= u.next_search:
		u.next_search = tick + _retarget
		var r := _engage + (u.reach if u.ranged else 0.0)
		var q0 := Time.get_ticks_usec()
		tgt = _nearest_enemy(u, r)
		prof_ne += Time.get_ticks_usec() - q0
		prof_nc += 1
		u.target_id = tgt.id if tgt != null else -1
	if tgt != null:
		if _can_attack(u, tgt):
			u.facing = (tgt.pos - u.pos).normalized() if tgt.pos != u.pos else u.facing
			if u.cooldown <= 0.0:
				_attack(u, tgt)
				u.cooldown = u.cooldown_max
			return
		# 近接は敵へ向かう。弓は射程外なら隊列に従う（下へ）
		if not u.ranged:
			_move_to(u, tgt.pos, 1.0)
			return
	# 戦う相手がいない：隊長は命令の行き先へ、兵は隊列の位置へ
	if is_leader:
		if sq.order == "none":
			return
		var g := _leader_goal(sq, u)
		if u.pos.distance_to(g) > 0.3:
			var dir := (g - u.pos).normalized()
			sq.facing = (sq.facing * 0.9 + dir * 0.1).normalized()
			# 兵が遅れていたら少し待つ
			_move_to(u, g, 0.85)
		elif sq.order == "move" and sq.path_i >= sq.path.size():
			sq.order = "none"
	else:
		var leader := units[sq.leader_id]
		var slot_pos := _slot_world(sq, leader.pos, u.slot)
		if u.pos.distance_to(slot_pos) > 0.25:
			var hurry := 1.0 if u.pos.distance_to(slot_pos) < 3.0 else 1.25
			_move_to(u, slot_pos, hurry)


# 届くか：体と体のすき間が射程以内。弓は高い所ほど射程が伸びる。近接は高さの差が大きいと届かない
func _can_attack(u: Unit, o: Unit) -> bool:
	var gap := u.pos.distance_to(o.pos) - u.radius - o.radius
	var dh := u.h - o.h
	var reach := u.reach
	if u.ranged:
		reach += float(rules["ranged_range_per_step"]) * maxi(0, dh)
	elif absi(dh) > int(rules["melee_max_height_diff"]):
		return false
	return gap <= reach


func _attack(u: Unit, o: Unit) -> void:
	var dh := clampi(u.h - o.h, 0, int(rules["high_ground_damage_max_steps"]))
	var base := maxf(1.0, u.atk - o.def)
	var high := 1.0 + float(rules["high_ground_damage_per_step"]) * dh
	var r := float(rules["damage_random"])
	var dmg := base * high * (1.0 + rng.randf_range(-r, r))
	o.hp -= dmg
	events.append({"type": "hit", "from": u.id, "to": o.id, "ranged": u.ranged, "dmg": dmg, "high": dh > 0})
	if o.hp <= 0.0:
		o.alive = false
		o.hp = 0.0
		events.append({"type": "death", "id": o.id})


# まっすぐ goal へ進む。通れない所に当たったら、横向きの成分だけで進んでみる（壁沿いに滑る）
func _move_to(u: Unit, goal: Vector2, mult: float) -> void:
	var to := goal - u.pos
	var dist := to.length()
	if dist < 0.0001:
		return
	var c := _cidx(u.pos)
	var spd := u.speed * mult
	if not u.fly:
		spd *= _speed_cell[c]
	var step_len := minf(dist, spd * dt)
	var dir := to / dist
	u.facing = dir
	var np := u.pos + dir * step_len
	if not _in_map(np):
		return
	var nc := _cidx(np)
	if nc != c and not u.fly:
		var up := _hts[nc] - _hts[c]
		if up > 0:
			np = u.pos + dir * step_len * float(rules["uphill_speed"])
		elif up < 0:
			np = u.pos + dir * step_len * float(rules["downhill_speed"])
		nc = _cidx(np)
	if nc == c or _ok(c, nc, u.fly):
		u.pos = np
		return
	# 壁沿いに滑る
	if absf(dir.x) > 0.2:
		var ap := u.pos + Vector2(signf(dir.x) * step_len, 0.0)
		var ac := _cidx(ap)
		if _in_map(ap) and (ac == c or _ok(c, ac, u.fly)):
			u.pos = ap
			return
	if absf(dir.y) > 0.2:
		var ap2 := u.pos + Vector2(0.0, signf(dir.y) * step_len)
		var ac2 := _cidx(ap2)
		if _in_map(ap2) and (ac2 == c or _ok(c, ac2, u.fly)):
			u.pos = ap2


# ---- 押し合い：重なったユニットを離す（近くの区画だけ見る）。大きいほど押されにくい ----
func _separate() -> void:
	# 区画ごとに、同じ区画の中の組と、右・左下・下・右下の区画との組だけを調べる（同じ組を2回見ない）
	var fwd := [Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
	for a in units:
		if not a.alive:
			continue
		var j := _next[a.id]          # 同じ区画で a より後のユニット
		while j >= 0:
			_push_pair(a, units[j])
			j = _next[j]
		var gx := clampi(int(a.pos.x) / CELL, 0, _grid_w - 1)
		var gy := clampi(int(a.pos.y) / CELL, 0, _grid_h - 1)
		for d in fwd:
			var nx: int = gx + d.x
			var ny: int = gy + d.y
			if nx < 0 or ny >= _grid_h or nx >= _grid_w:
				continue
			var k := _head[ny * _grid_w + nx]
			while k >= 0:
				_push_pair(a, units[k])
				k = _next[k]
	# 大きいユニット（ボスなど）は隣の区画より遠くまで届くので、別に調べる
	for a in units:
		if not a.alive or a.radius <= 1.0:
			continue
		var reach := int(ceil(a.radius * 2.0 / CELL)) + 1
		var gx := clampi(int(a.pos.x) / CELL, 0, _grid_w - 1)
		var gy := clampi(int(a.pos.y) / CELL, 0, _grid_h - 1)
		for yy in range(maxi(0, gy - reach), mini(_grid_h - 1, gy + reach) + 1):
			for xx in range(maxi(0, gx - reach), mini(_grid_w - 1, gx + reach) + 1):
				if absi(xx - gx) <= 1 and absi(yy - gy) <= 1:
					continue   # すぐ隣の区画は上で調べ済み
				var j := _head[yy * _grid_w + xx]
				while j >= 0:
					if j != a.id:
						_push_pair(a, units[j])
					j = _next[j]


func _push_pair(a: Unit, b: Unit) -> void:
	if a.fly != b.fly:
		return
	var d := b.pos - a.pos
	var min_d := a.radius + b.radius
	var ls := d.length_squared()
	if ls >= min_d * min_d:
		return
	var len := sqrt(ls)
	var nrm := d / len if len > 0.0001 else (Vector2(1, 0) if a.id < b.id else Vector2(-1, 0))
	var over := (min_d - len) * 0.5
	var ra := a.radius * a.radius
	var rb := b.radius * b.radius
	var wa := rb / (ra + rb)
	_try_move(a, a.pos - nrm * over * wa)
	_try_move(b, b.pos + nrm * over * (1.0 - wa))


func _try_move(u: Unit, p: Vector2) -> void:
	if not _in_map(p):
		return
	var c := _cidx(u.pos)
	var nc := _cidx(p)
	if nc == c or _ok(c, nc, u.fly):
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


# 結果を文字列にしたもの。同じ種で2回回して、これが一致すれば再現できている
func checksum() -> String:
	var parts := PackedStringArray()
	parts.append("tick=%d winner=%d" % [tick, winner])
	for u in units:
		parts.append("%d:%.5f,%.5f,%.3f" % [u.id, u.pos.x, u.pos.y, u.hp])
	return "|".join(parts)
