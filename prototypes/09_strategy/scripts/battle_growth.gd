# 戦闘中の経験値とその場のレベルアップ（成長②、#1360）。画面なし。
#   仕様：docs/codex/tasks/BATTLE-GROWTH-EXP.md（§2・§3）。計算の式は growth.gd に任せる。
#   経験値を持つのは、出撃した部隊の隊長と兵だけ（ユニット番号ごと）。建物・召喚物は持たず、
#   召喚物の稼ぎは召喚の一番上の本人へ回す（内訳は summon）。
#   命中・撃破・被弾・回復は C++ の出来事（get_events の5つ組）から数える。
extends RefCounted

const Growth := preload("res://scripts/growth.gd")

const KINDS: Array[String] = ["hit", "kill", "taken", "heal", "win", "summon", "script"]
const OLD_KIND_COUNT := 6  # 成長②の途中保存（script の内訳が無い）
const RATE_NAME_MAX := 64  # 一時的な倍率の名前の長さ（バイト）
const RATE_MAX := 100.0    # 1つの倍率の上限
const EV_HIT := 0
const EV_DEATH := 1
const EV_HEAL := 5
const EV_BUFF := 6   # 補助の技をかけた知らせ（#1383）。経験値は入れない（かけたときの Lua の exp_add で作る）

var rules := {}
# ユニット番号 → 1体ぶんの記録。
#   変わらない欄：def（兵種）、unit（兵の兵種ID）、base（隊長だけ：人材の troop。転職した兵がいる部隊のときだけ）、
#     person（人材ID、無ければ空）、role（"leader"/"troop"）、index（兵の並び、隊長は -1）、
#     squad（部隊番号）、teach（教育補正）、boss（撃破分の倍率）、personal（人材の成長の上書き）、extra（兵ごとの伸ばした分）
#   変わる欄：level、exp（今のレベルの中、小数で貯める）、earned（この戦闘で得た量）、by（場面ごとの内訳）、
#     dead（倒れたか）、can_change（届いた転職先の兵種ID一覧）、
#     rates（一時的な倍率：名前 → [倍, 終わる刻み]。終わる刻み -1 は戦闘の終わりまで。成長④ #1362）
var units := {}
var finished := false
# この刻みに上がったレベル [ユニット番号, 新レベル]（表示側への通知に使い、刻みごとに空にする）。
var level_ups: Array = []
var _start := {}         # 出撃時の変わる欄（古い途中保存を読むときに戻す）
# 今の刻みと1刻みの秒数（一時的な倍率の時間を数える。battle_sim が刻みごとに set_clock で渡す）。
var now_tick := 0
var tick_seconds := 1.0 / 30.0


func setup(p_rules: Dictionary) -> void:
	rules = p_rules
	units.clear()
	_start.clear()
	finished = false
	level_ups.clear()


# 出撃した部隊を登録する。members は C++ の部隊の並び（先頭が隊長、続いて兵が troops と同じ順）。
#   row：battle_sim の growth_row（squad・leader_def・troops=[[兵種, レベル, 伸ばした分, 経験値, 兵種ID], ...]・base_troop）。
func add_squad(squad_id: int, members: PackedInt32Array, row: Dictionary, person: String) -> void:
	if members.is_empty() or row.is_empty():
		return
	var squad: Dictionary = row.squad
	var level: Variant = squad.get("leader_level", 1)
	var personal: Variant = squad.get("leader_growth", {})
	var teach: Variant = squad.get("exp_teach", 1)
	var leader_def: Dictionary = row.leader_def
	var boss: Variant = squad.get("leader_boss", leader_def.get("boss", 1))
	_add(members[0], {"def": leader_def, "person": person, "role": "leader", "index": -1, "squad": squad_id,
		"teach": 1.0, "boss": float(boss) if Growth.is_number(boss) else 1.0,
		"personal": personal if personal is Dictionary else {}, "extra": {}, "base": String(row.get("base_troop", ""))},
		int(level) if Growth.is_number(level) else 1, squad.get("leader_exp", 0))
	var troops: Array = row.troops
	for i in mini(troops.size(), members.size() - 1):
		var def: Dictionary = troops[i][0]
		var troop_boss: Variant = def.get("boss", 1)
		_add(members[i + 1], {"def": def, "person": person, "role": "troop", "index": i, "squad": squad_id,
			"teach": float(teach) if Growth.is_number(teach) else 1.0,
			"boss": float(troop_boss) if Growth.is_number(troop_boss) else 1.0, "personal": {}, "extra": troops[i][2],
			"unit": String(troops[i][4]) if troops[i].size() > 4 else ""},
			int(troops[i][1]), troops[i][3] if troops[i].size() > 3 else 0)


func _add(unit: int, info: Dictionary, level: int, exp_now: Variant) -> void:
	info.level = clampi(level, 1, Growth.level_cap(info.def, rules))
	info.exp = float(Growth.clean_exp(exp_now))
	info.earned = 0.0
	info.by = {}
	info.dead = false
	info.can_change = []
	info.rates = {}
	units[unit] = info
	_update_change(info)
	_start[unit] = _dynamic(info)


# 遅れて出る部隊の記録を消す（途中保存を戻すとき、着いた分だけ登録し直す）。
func forget_person(person: String) -> void:
	for unit: int in units.keys():
		if units[unit].person == person:
			units.erase(unit)
			_start.erase(unit)


# 経験値を持つユニットか。
func has(unit: int) -> bool:
	return units.has(unit)


func level_of(unit: int) -> int:
	return int(units[unit].level) if units.has(unit) else 1


# 転職できる兵種ID の一覧（届いていなければ空）。
func can_change(unit: int) -> Array:
	return (units[unit].can_change as Array).duplicate() if units.has(unit) else []


func earned(unit: int, kind := "") -> float:
	if not units.has(unit):
		return 0.0
	return float(units[unit].earned) if kind.is_empty() else float(units[unit].by.get(kind, 0.0))


# 稼いだユニットから、経験値を持つ本人をたどる（召喚の召喚は一番上まで）。持つ者がいなければ -1。
func owner_of(unit: int, sources: PackedInt32Array) -> int:
	var u := unit
	var guard := 0
	while u >= 0 and not units.has(u) and guard < 64:
		u = sources[u] if u < sources.size() else -1
		guard += 1
	return u if units.has(u) else -1


# 1刻みぶんの出来事を数える。sim から team・alive・summon_sources・utype・types を読む。
#   戻り値：レベルが上がったユニット番号の一覧（呼び手が能力の加算を入れ直す）。
func read_events(ev: PackedFloat32Array, sim) -> Array:
	level_ups.clear()
	return count_events(ev, sim)


# read_events の本体（level_ups を空にしない）。刻みの途中で、Lua の unit_damage・unit_heal（#1468 段階D）が作った
#   [0 命中, 当てた人, 相手, 印, 量]・[1 撃破, 相手, 0, 0, 0]・[5 回復, 使い手, 相手, 0, 増えた量] の行を、
#   普通の命中・撃破・回復と同じ数え方で数えるのに使う（同じ刻みの経験値の要求のレベル上げの知らせを消さないため）。
func count_events(ev: PackedFloat32Array, sim) -> Array:
	_fixed_cache = PackedByteArray()
	var raised: Array = []
	var last_hit := {}     # 倒れた者 → 同じ刻みで最後に当てた者
	var count: int = sim.n
	for k in range(0, ev.size(), 5):
		var kind := int(ev[k])
		var a := int(ev[k + 1])
		var b := int(ev[k + 2])
		if kind == EV_HIT:
			if a < 0 or b < 0 or a >= count or b >= count or sim.team[a] == sim.team[b]:
				continue
			var dmg := maxf(0.0, float(ev[k + 4]))
			last_hit[b] = a
			var earner := owner_of(a, sim.summon_sources)
			# 建物・地図の物（経験値を持つ者にも召喚物にも当たらない的）を叩いても命中の経験値は入らない（城攻めで稼ぎすぎない）。
			var living_target: bool = not _is_fixed(b, sim)
			# 敵・中立の召喚物（BATTLE-SUMMON-SKILLS §1.3）が呼び手の味方に当てた分は、呼び手に入れない。
			if earner >= 0 and sim.team[earner] == sim.team[b]:
				earner = -1
			if earner >= 0 and dmg > 0.0 and living_target:
				var ratio := clampf(float(_level_for(b, sim)) / float(level_of(earner)),
					float(rules.get("exp_level_ratio_min", 0.5)), float(rules.get("exp_level_ratio_max", 2.0)))
				# 原作式の技の exp_per（#1985）：flags の 256 倍の桁が 倍率％＋1（0 なら書いていない）。
				var per := (int(ev[k + 3]) >> 8) - 1
				var scale := 1.0 if per < 0 else float(per) / 100.0
				if scale > 0.0:
					_gain(earner, dmg * float(rules.get("exp_hit", 1.0)) * ratio * scale, "hit", earner != a, raised)
			# 受けて耐えた分は、この刻みの後も生きている者にだけ入る。
			var taker := owner_of(b, sim.summon_sources)
			if taker >= 0 and dmg > 0.0 and sim.alive[b] == 1:
				_gain(taker, dmg * float(rules.get("exp_taken", 0.5)), "taken", taker != b, raised)
		elif kind == EV_DEATH:
			if a < 0 or a >= count:
				continue
			if units.has(a):
				units[a].dead = true
			if not last_hit.has(a):
				continue
			var killer := owner_of(int(last_hit[a]), sim.summon_sources)
			if killer >= 0 and sim.team[killer] == sim.team[a]:
				killer = -1
			# 建物は、兵種（物の定義）に has_exp を書いたときだけ壊した者に入る。
			var counts_kill: bool = not _is_fixed(a, sim) or sim.types[sim.utype[a]].has("has_exp")
			if killer >= 0 and counts_kill:
				_gain(killer, _kill_value(a, sim), "kill", killer != int(last_hit[a]), raised)
		elif kind == EV_HEAL:
			if a < 0 or a >= count:
				continue
			var healer := owner_of(a, sim.summon_sources)
			var amount := maxf(0.0, float(ev[k + 4]))
			if healer >= 0 and amount > 0.0:
				_gain(healer, amount * float(rules.get("exp_heal", 1.0)), "heal", healer != a, raised)
		# EV_BUFF（補助）とそれ以外の知らせは読み飛ばす。
	return raised


# 動かない物（城門・家など体力のある建物）か。C++ の fixed を1刻みに1回だけ読む。
var _fixed_cache := PackedByteArray()
func _is_fixed(unit: int, sim) -> bool:
	if _fixed_cache.is_empty() and sim.get("native") != null and sim.native.has_method("get_fixed_units"):
		_fixed_cache = sim.native.get_fixed_units()
	return unit < _fixed_cache.size() and _fixed_cache[unit] != 0


# 勝った側の生き残り（隊長・兵）に exp_win を入れる。何度呼んでも1回だけ。
func finish(win_team: int, sim) -> Array:
	var raised: Array = []
	if finished:
		return raised
	finished = true
	if win_team < 0 or win_team > 1:
		return raised
	var ids := units.keys()
	ids.sort()
	for unit: int in ids:
		if unit < sim.n and sim.team[unit] == win_team and sim.alive[unit] == 1 and not units[unit].dead:
			_gain(unit, float(rules.get("exp_win", 20)), "win", false, raised)
	return raised


# 倒された者の撃破の値 ＝ has_exp（無ければ exp_kill_base）× 相手Lv × boss。
func _kill_value(victim: int, sim) -> float:
	var def: Dictionary = units[victim].def if units.has(victim) else sim.types[sim.utype[victim]]
	var base: Variant = def.get("has_exp", rules.get("exp_kill_base", 10))
	var boss: Variant = units[victim].boss if units.has(victim) else def.get("boss", 1)
	return (float(base) if Growth.is_number(base) else 10.0) * float(_level_for(victim, sim)) * (float(boss) if Growth.is_number(boss) else 1.0)


# 相手のレベル（経験値を持たない召喚物は呼び手のレベル、建物などは 1）。
func _level_for(unit: int, sim) -> int:
	var root := owner_of(unit, sim.summon_sources)
	return level_of(root) if root >= 0 else 1


func _gain(unit: int, amount: float, kind: String, via_summon: bool, raised: Array, scaled := true) -> void:
	var info: Dictionary = units[unit]
	var value := amount
	if scaled:
		value *= (float(info.teach) if info.role == "troop" else 1.0) * exp_rate_get(unit)
	if value <= 0.0 or not is_finite(value):
		return
	var key := "summon" if via_summon else kind
	info.by[key] = float(info.by.get(key, 0.0)) + value
	info.earned = float(info.earned) + value
	var next := Growth.add_exp(int(info.level), float(info.exp), value, info.def, rules)
	info.exp = float(next.exp)
	if int(next.level) > int(info.level):
		info.level = int(next.level)
		_update_change(info)
		level_ups.append([unit, int(info.level)])
		if not raised.has(unit):
			raised.append(unit)


func _update_change(info: Dictionary) -> void:
	var targets: Array = []
	var list: Variant = info.def.get("change", [])
	if list is Array:
		for entry: Variant in list:
			if entry is Dictionary and entry.get("unit") is String and Growth.is_number(entry.get("level", 1)) \
					and int(info.level) >= int(entry.get("level", 1)):
				targets.append(entry.unit)
	info.can_change = targets


func _dynamic(info: Dictionary) -> Array:
	var by: Array = []
	for kind: String in KINDS:
		by.append(float(info.by.get(kind, 0.0)))
	return [int(info.level), float(info.exp), float(info.earned), by, bool(info.dead), _rate_rows(info)]


func _set_dynamic(info: Dictionary, row: Array) -> void:
	info.level = int(row[0])
	info.exp = float(row[1])
	info.earned = float(row[2])
	info.by = {}
	for i in mini(KINDS.size(), (row[3] as Array).size()):
		if float(row[3][i]) != 0.0:
			info.by[KINDS[i]] = float(row[3][i])
	info.dead = bool(row[4])
	info.rates = {}
	if row.size() > 5:
		for rate: Array in row[5]:
			info.rates[String(rate[0])] = [float(rate[1]), int(rate[2])]
	_update_change(info)


# 途中保存の GDScript 側の欄：{"units": [[番号, レベル, 経験値, 得た量, [内訳7つ], 倒れたか, [[倍率の名前, 倍, 終わる刻み], ...]], ...], "finished"}
#   成長②の古い欄（6つ組・内訳6つ）も読める（倍率なし・script の内訳 0）。
func checkpoint_state() -> Dictionary:
	var rows: Array = []
	var ids := units.keys()
	ids.sort()
	for unit: int in ids:
		rows.append([unit] + _dynamic(units[unit]))
	return {"units": rows, "finished": finished}


# 欄の形を確かめる（実行中の戦闘を変える前に呼ぶ）。登録の無い番号は、遅れて出た部隊として後で照合する。
static func checkpoint_valid(state: Variant) -> bool:
	if not state is Dictionary or not state.get("units") is Array or not state.get("finished") is bool:
		return false
	for row: Variant in state.units:
		if not row is Array or row.size() < 6 or row.size() > 7 or not row[0] is int or row[0] < 0:
			return false
		if not Growth.is_number(row[1]) or int(row[1]) < 1 or not Growth.is_number(row[2]) or float(row[2]) < 0.0 \
				or not Growth.is_number(row[3]) or not row[4] is Array or row[4].size() not in [OLD_KIND_COUNT, KINDS.size()] \
				or not row[5] is bool:
			return false
		if row.size() == 7 and not _valid_rate_rows(row[6]):
			return false
		for value: Variant in row[4]:
			if not Growth.is_number(value):
				return false
	return true


# 保存の値に戻す。state が空（古い途中保存）なら出撃時の値に戻す。
func restore_checkpoint(state: Variant) -> bool:
	level_ups.clear()
	if not state is Dictionary or state.is_empty():
		for unit: int in units:
			if _start.has(unit):
				_set_dynamic(units[unit], _start[unit])
		finished = false
		return true
	for row: Array in state.units:
		if not units.has(row[0]):
			return false
	for unit: int in units:
		if _start.has(unit):
			_set_dynamic(units[unit], _start[unit])
	for row: Array in state.units:
		_set_dynamic(units[row[0]], row.slice(1))
	finished = state.finished
	return true


# 人材ごとの戦果：{"level","exp","troop_ranks","can_change"}。troop_ranks は生き残った兵だけを元の並び順で。
#   survived：兵の並び（index）→ 生き残ったか。troop_count：戦果の兵数（そろえる）。
func person_result(leader: int, troop_units: Array, survived: Array, troop_count: int) -> Dictionary:
	if not units.has(leader):
		return {}
	var info: Dictionary = units[leader]
	var ranks: Array = []
	for i in troop_units.size():
		var u: int = troop_units[i]
		if not survived[i] or not units.has(u):
			continue
		var t: Dictionary = units[u]
		var row: Array = [int(t.level), Growth.clean_exp(t.exp)]
		# 兵ごとの伸ばした分は、0 でない項目だけを3つ目に戻す（全部 0 なら [レベル, 経験値] のまま）。
		var extra := {}
		for stat: String in Growth.STATS:
			if float(t.extra.get(stat, 0.0)) != 0.0:
				extra[stat] = Growth._tidy(float(t.extra[stat]))
		# 転職した兵（人材の troop と違う兵種）は4つ目に兵種ID を付ける（3つ目は {} でもよい）。
		var unit := String(t.get("unit", ""))
		var base := String(info.get("base", ""))
		if not base.is_empty() and not unit.is_empty() and unit != base:
			row.append(extra)
			row.append(unit)
		elif not extra.is_empty():
			row.append(extra)
		ranks.append(row)
	ranks = Growth.resize_ranks(ranks, troop_count, clampi(int(rules.get("new_troop_level", 1)), 1, 99))
	return {"level": int(info.level), "exp": Growth.clean_exp(info.exp), "troop_ranks": ranks,
		"can_change": (info.can_change as Array).duplicate()}


# ---- 一時的な倍率と、作者の Lua・技からの増減（成長④ #1362） ----

func set_clock(tick: int, seconds_per_tick: float) -> void:
	now_tick = tick
	tick_seconds = seconds_per_tick if seconds_per_tick > 0.0 else 1.0 / 30.0


# 今の合計倍率（効いている倍率をすべて掛け合わせる。無ければ 1）。持たないユニットは 1。
func exp_rate_get(unit: int) -> float:
	if not units.has(unit):
		return 1.0
	var total := 1.0
	var names: Array = units[unit].rates.keys()
	names.sort()
	for rate_name: String in names:
		var rate: Array = units[unit].rates[rate_name]
		if int(rate[1]) < 0 or now_tick < int(rate[1]):
			total *= float(rate[0])
	return total


# 名前つきの倍率を置く（同じ名前は上書き）。秒 0 は戦闘の終わりまで。時間は戦闘の刻みで数える。
const RATE_SECONDS_FOREVER := 86400.0


func exp_rate_set(unit: int, rate_name: String, rate: float, seconds: float) -> bool:
	if not units.has(unit) or rate_name.is_empty() or rate_name.to_utf8_buffer().size() > RATE_NAME_MAX \
			or not is_finite(rate) or rate < 0.0 or not is_finite(seconds) or seconds < 0.0:
		return false
	# 0 か、とても長い時間（1日以上）は戦闘の終わりまで。大きすぎる数で刻みの計算があふれないようにする。
	var end := -1 if seconds == 0.0 or seconds >= RATE_SECONDS_FOREVER else now_tick + maxi(1, ceili(seconds / tick_seconds - 1e-6))
	units[unit].rates[rate_name] = [minf(rate, RATE_MAX), end]
	_prune_rates(units[unit])
	return true


func exp_rate_clear(unit: int, rate_name: String) -> void:
	if units.has(unit):
		units[unit].rates.erase(rate_name)


# 時間切れの倍率を消す（途中保存を小さく保つ）。
func _prune_rates(info: Dictionary) -> void:
	for rate_name: String in info.rates.keys():
		var end := int(info.rates[rate_name][1])
		if end >= 0 and now_tick >= end:
			info.rates.erase(rate_name)


# 作者の指定で経験値を増減する。増やす分は教育補正・倍率をかけず、内訳は script。
#   減らすのは今のレベルの中の経験値だけ（0 未満にならず、レベルは下がらない）。戻り値：実際に動いた量。
func script_add(unit: int, amount: float, raised: Array) -> float:
	if not units.has(unit) or not is_finite(amount) or amount == 0.0:
		return 0.0
	var info: Dictionary = units[unit]
	if amount > 0.0:
		_gain(unit, amount, "script", false, raised, false)
		return amount
	var taken := minf(float(info.exp), -amount)
	info.exp = Growth._tidy(float(info.exp) - taken)
	return -taken


# 今のレベルの中の経験値を倍にする（1 未満で減る）。
func script_scale(unit: int, rate: float, raised: Array) -> void:
	if units.has(unit) and is_finite(rate) and rate >= 0.0:
		script_add(unit, float(units[unit].exp) * (minf(rate, RATE_MAX) - 1.0), raised)


# from から to へ n を移す（from に残っている分まで）。戻り値：実際に動いた量。
func script_take(from: int, to: int, amount: float, raised: Array) -> float:
	if not units.has(from) or not units.has(to) or from == to or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var moved := -script_add(from, -amount, raised)
	if moved > 0.0:
		script_add(to, moved, raised)
	return moved


# 今のレベルの中の経験値を n にする（#1362）。増やす分は script_add と同じ（倍率なし・内訳 script・
#   必要量に届けばレベルが上がる）。減らしてもレベルは下がらない。
func script_set(unit: int, amount: float, raised: Array) -> void:
	if units.has(unit) and is_finite(amount) and amount >= 0.0:
		script_add(unit, amount - float(units[unit].exp), raised)


# レベルを steps 段上げる（#1362）。経験値（今のレベルの中）はそのまま残し、上がった先の必要量に
#   届いていればさらに上がる。得た量・内訳には数えない（経験値を足したのではないため）。上限で止まる。
func script_level_up(unit: int, steps: int, raised: Array) -> void:
	if not units.has(unit) or steps <= 0:
		return
	var info: Dictionary = units[unit]
	var cap := Growth.level_cap(info.def, rules)
	var target := mini(cap, int(info.level) + steps)
	if target <= int(info.level):
		return
	var next := Growth.add_exp(target, float(info.exp), 0.0, info.def, rules)
	info.level = int(next.level)
	info.exp = float(next.exp)
	_update_change(info)
	level_ups.append([unit, int(info.level)])
	if not raised.has(unit):
		raised.append(unit)


# 読み取り（Lua の exp_get など）。持たないユニットは null。
func read_value(unit: int, what: String, kind := "") -> Variant:
	if not units.has(unit):
		return null
	var info: Dictionary = units[unit]
	var cap := Growth.level_cap(info.def, rules)
	match what:
		"exp_get":
			return float(info.exp)
		"exp_total":
			return Growth.exp_total(int(info.level), float(info.exp), info.def, rules)
		"exp_need":
			return Growth.exp_need(int(info.level), info.def, rules)
		"exp_next":
			return 0.0 if int(info.level) >= cap else maxf(0.0, float(Growth.exp_need(int(info.level), info.def, rules)) - float(info.exp))
		"exp_earned":
			return earned(unit, kind)
		"level_get":
			return int(info.level)
		"level_start":
			return int(_start[unit][0]) if _start.has(unit) else int(info.level)
		# 出撃したときの今のレベルの中の経験値（level_start と組。#1362）。
		"exp_start":
			return float(_start[unit][1]) if _start.has(unit) else float(info.exp)
		# 届いた転職先の兵種ID の一覧（#1362）。
		"can_change":
			return can_change(unit)
		"level_max":
			return cap
		"exp_rate_get":
			return exp_rate_get(unit)
	return null


func _rate_rows(info: Dictionary) -> Array:
	_prune_rates(info)
	var rows: Array = []
	var names: Array = info.rates.keys()
	names.sort()
	for rate_name: String in names:
		rows.append([rate_name, float(info.rates[rate_name][0]), int(info.rates[rate_name][1])])
	return rows


static func _valid_rate_rows(rows: Variant) -> bool:
	if not rows is Array:
		return false
	for rate: Variant in rows:
		if not rate is Array or rate.size() != 3 or not rate[0] is String or String(rate[0]).is_empty() \
				or not Growth.is_number(rate[1]) or float(rate[1]) < 0.0 or not rate[2] is int or int(rate[2]) < -1:
			return false
	return true
