# 技のLuaを判定してから、実際の戦闘で発動を始めるかを確かめる。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SOURCE := "return battle_tick() >= 55 and caster_hp() == caster_max_hp() and target_hp() == target_max_hp()"

var _passed := 0
var _failed := 0


# オートロードの初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 受け付けるデータ、発動の保留、成立、異常時の保留を確認する。
func _run() -> void:
	var spell := Skill.area_burst("朝の光")
	spell.merge({"cast_lua": SOURCE, "pulse_count": 3, "pulse_interval": 0.15, "windup": 0.2}, true)
	_check(Skill.valid(spell) and Skill.apply({}, spell).get("cast_lua") == SOURCE, "Lua本文を作品から戦闘へ渡す")
	_check(not Skill.valid(spell.merged({"cast_lua": 12}, true)), "Lua本文は文字列だけを受け取る")
	_check(not Skill.valid(spell.merged({"cast_lua": "あ".repeat(22000)}, true)), "Lua本文をUTF-8で64 KiBまでに収める")
	for manual: bool in [true, false]:
		var sim := _make_battle(spell, manual)
		var target: int = sim.squad_leader[1]
		var before := true
		var at_tick := -1
		var hits := 0
		for frame in 90:
			sim.step()
			var bursting: PackedFloat32Array = sim.native.get_area_bursts()
			if sim.tick < 55:
				before = before and bursting.is_empty() and sim.hp[target] == sim.max_hp[target]
			if at_tick < 0 and not bursting.is_empty():
				at_tick = sim.tick
			var impacts: PackedFloat32Array = sim.native.get_area_impacts()
			if not impacts.is_empty():
				hits += 1
		_check(before and at_tick == 55, "条件が偽なら溜めず、真になった刻みで発動する 手動=%s" % str(manual))
		_check(hits == 3 and sim.hp[target] < sim.max_hp[target],
			"一発目で相手の体力が減っても、始まった3回の連続発動は終わる 手動=%s" % str(manual))
	for code: String in ["return 1", "while true do end"]:
		var failed_cast := _make_battle(spell.merged({"cast_lua": code}, true), true)
		var target: int = failed_cast.squad_leader[1]
		var no_cast := true
		for frame in 65:
			failed_cast.step()
			no_cast = no_cast and failed_cast.native.get_area_bursts().is_empty()
		_check(no_cast and failed_cast.hp[target] == failed_cast.max_hp[target], "真偽値以外・命令上限では発動しない")
	_check_wounded_enemy(spell)
	_check_heal()
	_check_rejected_heal_target()
	_check_period_and_cast(spell)
	_check_invalid_period_callable(spell)
	_check_checkpoint(spell)
	if "--bench" in OS.get_cmdline_user_args():
		_benchmark()
	print("技の発動条件Lua　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 同じ相手を傷つけてから、体力を読む条件が発動することを確かめる。
func _check_wounded_enemy(spell: Dictionary) -> void:
	var authored := spell.merged({"cast_lua": "return target_hp() < target_max_hp()"}, true)
	for manual: bool in [true, false]:
		var sim := _make_battle(authored, manual)
		var target: int = sim.squad_leader[1]
		_injure(sim.native, Vector2(6.5, 5.5), 75.0, 55)
		var first := -1
		var target_before := true
		for frame in 70:
			sim.step()
			if sim.tick < 55:
				target_before = target_before and sim.hp[target] == sim.max_hp[target]
			if first == -1 and not sim.native.get_area_bursts().is_empty():
				first = sim.tick
		_check(target_before and first >= 55 and first <= 56 and sim.hp[target] < 175.0,
			"同じ敵が傷つくと発動する 手動=%s" % str(manual))


# 味方選択が終わった後で、選ばれた味方の体力を条件に使う。
func _check_heal() -> void:
	var heal := Skill.ally_heal("傷を包む光")
	heal.cast_lua = "return battle_tick() >= 55 and caster_hp() == caster_max_hp() and target_hp() / target_max_hp() < 0.75"
	var sim := _make_battle(heal, true, true)
	var caster: int = sim.squad_leader[0]
	var ally: int = sim.squad_leader[2]
	_injure(sim.native, Vector2(5.0, 5.5), 75.0, 40)
	_injure(sim.native, Vector2(4.5, 3.5), 25.0, 40)
	var no_early := true
	var actual: Array = []
	for frame in 69:
		sim.step()
		var events: PackedFloat32Array = sim.native.get_heal_events()
		if sim.tick >= 42 and sim.tick < 55:
			no_early = no_early and events.is_empty() and is_equal_approx(sim.hp[ally], 175.0)
		for i in range(0, events.size(), 3):
			actual.append([sim.tick, int(events[i]), int(events[i + 1]), roundi(events[i + 2])])
	_check(no_early and actual == [[55, caster, ally, 25]],
		"傷が最大の味方で回復条件を評価し、成立すると一度だけ回復する")
	_check(is_equal_approx(sim.hp[ally], 200.0) and is_equal_approx(sim.hp[sim.squad_leader[3]], 225.0),
		"選ばれなかった味方を回復せず、回復で閾値を超えた味方は再発動しない")


func _check_rejected_heal_target() -> void:
	var heal := Skill.ally_heal("傷を包む光")
	heal.cast_lua = "return target_hp() >= 200 or battle_tick() >= 44"
	var sim := _make_battle(heal, true, true)
	_injure(sim.native, Vector2(5.0, 5.5), 75.0, 40)
	_injure(sim.native, Vector2(4.5, 3.5), 25.0, 40)
	for step in 43:
		sim.step()
	var first: int = sim.squad_leader[2]
	var second: int = sim.squad_leader[3]
	_check(sim.hp[first] == 175.0 and sim.hp[second] == 225.0 and sim.native.get_heal_events().is_empty(),
		"第一候補が条件で弾かれたら、条件に通る次点を回復しない")
	sim.step()
	_check(sim.hp[first] == 200.0 and sim.hp[second] == 225.0 and sim.native.get_heal_events().size() == 3,
		"条件が真へ変わった最初の刻みに、第一候補を回復する")


# 周期Luaが減らした体力を、次の刻みに発動条件Luaで読み取る。
func _check_period_and_cast(spell: Dictionary) -> void:
	var authored := spell.merged({
		"cast_lua": "return caster_hp() < caster_max_hp() and target_hp() < target_max_hp()",
	}, true)
	var sim := _make_battle(authored, true, false, true)
	var caster: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	for i in 29:
		sim.step()
	_check(is_equal_approx(sim.hp[caster], 250.0) and is_equal_approx(sim.hp[target], 250.0)
		and sim.native.get_area_bursts().is_empty(), "周期前は体力が減らず、発動条件も偽のまま")
	sim.step()
	_check(is_equal_approx(sim.hp[caster], 233.0) and is_equal_approx(sim.hp[target], 233.0)
		and sim.native.get_area_bursts().is_empty(), "同じ戦闘で周期Luaを処理し、この刻みには発動しない")
	sim.step()
	_check(not sim.native.get_area_bursts().is_empty(), "周期で減った体力を次の刻みの発動条件Luaが読み取る")



# 既存の公開入口は、空のコールバックなら従来の効果処理を続ける。
func _check_invalid_period_callable(spell: Dictionary) -> void:
	var sim := _make_battle(spell, true, false, true)
	for i in 30:
		sim.native.step_effect_pulses(sim._period_lua_mask, Callable())
	var hp: PackedFloat32Array = sim.native.get_hp()
	_check(sim.native.get_tick() == 30 and hp[sim.squad_leader[0]] == 250.0,
		"空の周期コールバックでも例外なく固定の効果処理で進む")


# 発動途中から同じ本文を再開し、変更本文への再開は拒否する。
func _check_checkpoint(spell: Dictionary) -> void:
	var original := _make_battle(spell, true)
	var matching := _make_battle(spell, true)
	var changed := _make_battle(spell.merged({"cast_lua": "return false"}, true), true)
	var prepared := original.prepare_checkpoint() and matching.prepare_checkpoint() and changed.prepare_checkpoint()
	for i in 58:
		original.step()
	var active: PackedFloat32Array = original.native.get_area_bursts()
	var saved: PackedByteArray = original.capture_checkpoint()
	var opened := prepared and not saved.is_empty() and matching.restore_checkpoint(saved)
	_check(opened and not active.is_empty() and matching.tick == 58
		and original.native.capture_checkpoint() == matching.native.capture_checkpoint(),
		"発動の途中保存を同じLua本文で開き直せる")
	var before: PackedByteArray = changed.capture_checkpoint()
	_check(prepared and not saved.is_empty() and not before.is_empty() and not changed.restore_checkpoint(saved)
		and changed.capture_checkpoint() == before, "発動条件Luaを変えた戦闘は読まず、再開前の状態を保つ")
	var hits := 0
	for i in 28:
		original.step()
		if opened:
			matching.step()
		var impacts: PackedFloat32Array = original.native.get_area_impacts()
		if not impacts.is_empty():
			hits += 1
	_check(opened and hits == 3 and original.native.capture_checkpoint() == matching.native.capture_checkpoint(),
		"途中保存から再開した連続発動も元の戦闘と同じ結果になる")


# 火の効果を一刻みだけ置き、通常の戦闘処理から体力を減らす。
func _injure(battle: Object, pos: Vector2, loss: float, tick: int) -> void:
	battle.add_hazard({"shape": "circle", "center": pos, "radius": 0.1,
		"t0": tick, "t1": tick + 1, "dps": loss * 30.0})



# 攻撃や表示のない平地で、発動可能な128人が毎刻み偽を返す負荷を測る。
func _benchmark() -> void:
	var ready := _make_scale("return true")
	for i in 10:
		ready.step()
	var bursts: PackedFloat32Array = ready.native.get_area_bursts()
	_check(bursts.size() == 128 * 5, "射程内の計測盤面では128人全員が10刻み以内に発動できる")
	var baseline := _make_scale("")
	var scripted := _make_scale("return false")
	var ticks := 180
	for i in 16:
		baseline.step()
		scripted.step()
	var normal_us: Array[float] = []
	var script_us: Array[float] = []
	for run in 5:
		normal_us.append(_sample_tick_cost(baseline, ticks))
		script_us.append(_sample_tick_cost(scripted, ticks))
	normal_us.sort()
	script_us.sort()
	print("発動条件Lua計測 128術者＋128敵、180刻み×5回、1刻みの中央値: 射程外・Luaなし %.3f ms / 射程内・常に偽 %.3f ms"
		% [normal_us[2] / 1000.0, script_us[2] / 1000.0])
	_check(baseline.hp == baseline.max_hp and scripted.hp == scripted.max_hp,
		"計測の両戦場で攻撃や体力変化が発生しない")


# 一戦の描画を伴わない更新をまとめて計る。
func _sample_tick_cost(sim: Sim, ticks: int) -> float:
	var start := Time.get_ticks_usec()
	for i in ticks:
		sim.step()
	return float(Time.get_ticks_usec() - start) / ticks


# 両陣営の位置と兵種をそろえ、Luaなし側だけ射程を短くして攻撃を止める。
func _make_scale(source: String) -> Sim:
	var data := Loader.load_all(Loader.load_json("res://data/stage_motion.json"))
	var map := Map.new()
	map.setup(Map.blank_dict(96, 72), data.terrains, data.rules, data.objects)
	var skill := Skill.area_burst("計測の光")
	skill.reach = 0.1 if source.is_empty() else 6.0
	if not source.is_empty():
		skill.cast_lua = source
	var squads: Array = []
	for row in 16:
		for col in 8:
			var position := Vector2(4.5 + col * 11, 3.5 + row * 4)
			squads.append({"team": 0, "leader": "caster", "facing": [1, 0], "x": position.x,
				"y": position.y, "hold": true, "troops": [], "leader_skill": skill})
			squads.append({"team": 1, "leader": "guard", "facing": [-1, 0], "x": position.x + 3.0,
				"y": position.y, "hold": true, "troops": []})
	var sim := _start(map, {"squads": squads}, data, 0.01)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim



# 戦闘を作る通常の入口で、投射前後を観察できる盤面を用意する。
func _make_battle(skill: Dictionary, manual: bool, with_allies := false, periodic := false) -> Sim:
	var data := Loader.load_all(Loader.load_json("res://data/stage_motion.json"))
	var map := Map.new()
	if periodic:
		data.effects.cast_test_period = {"name": "発動条件を試す地面", "duration_sec": 3.0,
			"period_sec": 0.1, "period_lua": "if battle_tick() == 30 then damage(17) end"}
		data.terrains.grass.effects = [{"id": "cast_test_period", "stacks": 1}]
	map.setup(Map.blank_dict(14, 14), data.terrains, data.rules, data.objects)
	var stage := {"squads": [
		{"team": 0, "leader": "caster", "facing": [1, 0], "x": 3.5, "y": 5.5,
			"hold": true, "troops": [], "leader_skill": skill},
		{"team": 1, "leader": "guard", "facing": [-1, 0], "x": 6.5, "y": 5.5,
			"hold": true, "troops": []},
	]}
	if with_allies:
		for location: Vector2 in [Vector2(5.0, 5.5), Vector2(4.5, 3.5)]:
			stage.squads.append({"team": 0, "leader": "guard", "facing": [1, 0], "x": location.x,
				"y": location.y, "hold": true, "troops": []})
	var sim := _start(map, stage, data, 0.01 if with_allies or periodic else 8.0)
	sim.set_auto(0, not manual)
	sim.set_auto(1, false)
	if manual:
		sim.order_attack(0, 1)
	return sim


# 味方と敵の体力・足場・攻撃のばらつきを試験ごとにそろえる。
func _start(map: Map, stage: Dictionary, data: Dictionary, caster_cooldown: float) -> Sim:
	var stock: Dictionary = data.units
	var units := {
		"caster": stock.archer.merged({"hp": 250.0, "atk": 20.0, "def": 0.0, "speed": 0.0,
			"range": 7.0, "radius": 0.25, "cooldown": caster_cooldown}, true),
		"guard": stock.soldier.merged({"hp": 250.0, "atk": 0.0, "def": 0.0, "speed": 0.0,
			"range": 0.01, "radius": 0.25}, true),
	}
	var rules: Dictionary = data.rules.duplicate(true)
	rules.damage_random = 0.0
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 175, [], data.effects, data.move_types)
	return sim


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
