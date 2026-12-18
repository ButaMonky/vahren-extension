# 飛び道具から呼ぶ召喚部品を合成し、通常戦闘で出現時刻と兵種・強さを見る。
# 親の発動までの時間は固定せず、同じ種で待ちだけを変えて比較する。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Effects := preload("res://scripts/effect_data.gd")

var data: Dictionary
var passed := 0
var failed := 0


# next3 の初回、同じ経路の待ち付き、親が終わるときの召喚を比較する。
func _initialize() -> void:
	data = Loader.load_all()
	var first := _observe(false, 0)
	# 入口に個人上限がない後続召喚。仮の12体や、敵軍を含む人数で途中停止しない。
	_check(_count(0, 30) == 20, "上限省略の後続は20発とも召喚")
	# 弾から出た召喚は個人の上限 summon_max を見ない（原作 0x54DF15 は軍の数だけ、#2243）。書いてあっても20発とも召喚。
	_check(_count(12, 30) == 20, "明示した12体の個人上限も後続の召喚には効かない")
	_check(_count(0, 13) == 13, "味方1人と予約12体で上限と同値なら、次の1体までは通る")
	for motion in ["throw", "arc"]:
		_check_landing(motion)
	_check_scatter()
	var delayed := _observe(false, 12)
	var last := _observe(true, 0)
	_check(first >= 0 and delayed > first, "子の wait_time だけ出現が遅くなる")
	_check(first >= 0 and last > first, "next_last は親の最初のコマでは出ない")
	print("check_classic_chain_summon: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 個別の失敗を記録し、別経路も続けて調べる。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 当たり判定のない静止弾を親にして、標的の体格や命中率の影響を受けないようにする。
func _battle(last: bool, delay: int, rush: int = 2, personal: int = 2, army: int = 500, motion: String = "") -> Sim:
	var parent := {"func": "missile", "special": true, "check": 320, "range": 320, "speed": 0, "time": 8, "damage": -2}
	if motion == "scatter":
		# 固定半径の5発。遠い敵を狙っても、術者の周りに散らばる。
		parent.merge({"range": 0, "speed": 0, "time": 0, "damage": -3, "random_space": 64,
				"random_space_min": 64, "rush": 5, "rush_interval": 5}, true)
	elif not motion.is_empty():
		# 発動可能な距離は10マスだが、着地点は3マス先。ばらつきは指定しない。
		parent.merge({"movetype": motion, "range": 96, "speed": 12, "time": 0, "damage": -3}, true)
	parent["next" if last else "next3"] = ["child"]
	parent["next_last" if last else "next_first"] = true
	var child := {"func": "summon", "add2": "chain_a, chain_b", "wait_time": delay, "summon_level": 50, "rush": rush}
	if motion == "scatter":
		child.merge({"time": 12, "w": 64, "h": 96}, true)
	var skill := {"name": "連鎖召喚試験", "kind": "classic", "entry": "start", "parts": {"start": parent, "child": child}}
	var units: Dictionary = data.units.duplicate(true)
	units["caller"] = data.units.archer.merged({"hp": 1000, "atk": 0, "speed": 0.0}, true)
	if personal > 0:
		units.caller.summon_max = personal
	else:
		units.caller.erase("summon_max")
	for id in ["chain_a", "chain_b"]:
		units[id] = data.units.soldier.merged({"speed": 0.0, "growth": {"hp": 10}}, true)
	units["target"] = data.units.soldier.merged({"hp": 100000, "atk": 0, "speed": 0.0}, true)
	var board := Map.new()
	board.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "caller", "leader_level": 10, "x": 6, "y": 8, "facing": [1, 0], "hold": true,
			"troops": [], "leader_skill": skill, "leader_classic": Classic.resolve(skill, "chain", {"chain": skill})},
		{"team": 1, "leader": "target", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["side_a", "side_b"], "_attack_team": 0, "squads": squads,
		"_growth_rules": Growth.rules_with({"exp": 100000000, "exp_mul": 1.0, "level_max": 10})}
	var sim := Sim.new()
	var rules: Dictionary = data.rules.duplicate(true)
	rules["vt"] = {"btl_unitmax": army, "attack_ai": ["auto", "auto"]}
	sim.setup(board, stage, units, rules, 53, [], Effects.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# rush を二重に展開した場合も検出できるよう、最初の召喚後も戦闘を進める。
func _observe(last: bool, delay: int) -> int:
	var sim := _battle(last, delay)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var start: int = sim.n
	var first := -1
	for tick in 180:
		sim.step()
		if first < 0 and sim.n > start:
			first = tick
	var label := "%s 待ち%d " % ["next_last" if last else "next3", delay]
	_check(sim.n == start + 2, label + "子の rush と術者の召喚上限で2体")
	for i in range(start, mini(sim.n, start + 2)):
		var kind: int = sim.utype[i]
		_check(i < sim.summon_sources.size() and sim.summon_sources[i] == caster and sim.team[i] == 0, label + "術者を継承")
		_check(sim.type_ids[kind] in ["chain_a", "chain_b"], label + "子の add2 から選択")
		var hp: float = Growth.stats_at(sim.types[kind], 5, {}, sim._classic_growth_rules).hp
		_check(hp > float(sim.types[kind].hp) and is_equal_approx(sim.max_hp[i], hp), label + "術者レベル10の50%でレベル5")
	return first

# 同じ刻みにまとまって出る後続でも個人・軍別の残り枠を超えないか調べる。
func _count(personal: int, army: int) -> int:
	var sim := _battle(true, 0, 20, personal, army)
	var start: int = sim.n
	for tick in 180:
		sim.step()
	return sim.n - start


# 標的が6マス先でも、その足元ではなく親弾の射程で後続召喚する。
func _check_landing(motion: String) -> void:
	var sim := _battle(true, 0, 1, 1, 500, motion)
	var start: int = sim.n
	for tick in 180:
		sim.step()
		if sim.n > start:
			_check(sim.pos[start].distance_to(Vector2(9, 8)) < 0.01, motion + " の着地点で召喚 " + str(sim.pos[start]))
			return
	_check(false, motion + " の発動距離は check を使う")


# 召喚先が埋まっていると実体は近い空き位置を選ぶため、演出と実体を別々に測る。
func _check_scatter() -> void:
	var sim := _battle(true, 0, 1, 5, 500, "scatter")
	var start: int = sim.n
	var origin: Vector2 = sim.pos[sim.squad_leader[sim.stage_squad_ids[0]]]
	var fires := {}
	var first_ok := true
	var all_land := true
	for tick in 200:
		sim.step()
		var rows: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var at := j * 8
			if rows[at+5] != 64 or rows[at+6] != 96 or fires.has(ids[j]):
				continue
			var p := Vector2(rows[at+1], rows[at+2])
			if fires.is_empty() and absf(p.distance_to(origin) - 2.0) > 0.01:   # anchor が空いている1体目は厳密に
				first_ok = false
			fires[ids[j]] = p
	# 2体目以降は空きが無ければ近くの空きへ出る。光の着く所＝子の出た所（0.5タイル以内）で確かめる。
	var spawned: Array[Vector2] = []
	for k in range(start, sim.n):
		spawned.append(sim.pos[k])
	for p: Vector2 in fires.values():
		var best := 1e9
		for q in spawned:
			best = minf(best, p.distance_to(q))
		if best > 0.5:
			all_land = false
	var all_near := first_ok and all_land
	_check(sim.n == start + 5, "静止散布の召喚数は5体")
	_check(fires.size() == 5 and all_near, "術者から64pxの位置に各召喚の演出を出す")
	_check(fires.size() == 5 and fires.values()[0] != fires.values()[1], "連射ごとに別の方向を抽選する")
