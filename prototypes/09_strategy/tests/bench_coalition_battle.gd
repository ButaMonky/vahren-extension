# 自作の平地で、両軍120部隊と召喚を既存の戦闘計算に渡して測る。
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")

const SQUADS_PER_SIDE := 120
const TROOPS := 7
const PEOPLE_PER_SIDE := SQUADS_PER_SIDE * (TROOPS + 1)
const SEED := 621
const TICKS := 900
const CASTER_SLOT := 9
const WAVE_SIZE := 2

var _failures := 0
var _passes := 0


func _initialize() -> void:
	var data := DataLoader.load_all()
	var version := Engine.get_version_info()
	print("Godot %s / %s / %s" % [version.string, OS.get_name(), OS.get_processor_name()])
	print("128×108 の平地、両軍AI、種 %d、最大 %d 刻み（%d Hz）" % [SEED, TICKS, data.rules.tick_rate])
	_run(data, false)
	_run(data, true)
	print("検査：成功 %d、失敗 %d" % [_passes, _failures])
	quit(int(_failures != 0))


# 部隊の先頭座標を指定せず、通常の配置区域から自動配置する。
func _new_battle(data: Dictionary, with_summons: bool) -> BattleSim:
	var map_data := BattleMap.blank_dict(128, 108)
	map_data.deploy = [
		{"role": "attack", "dir": "west", "team": 0, "rect": [[4, 4], [53, 103]]},
		{"role": "defend", "team": 1, "rect": [[74, 4], [123, 103]]},
	]
	var squads: Array[Dictionary] = []
	for team in 2:
		for slot in SQUADS_PER_SIDE:
			var squad := {"team": team, "leader": "knight", "troops": [{"type": "soldier", "count": TROOPS}]}
			if with_summons and slot == CASTER_SLOT:
				squad.leader = "archer"
				var wave := Skill.summon_wave("平原の応援", "soldier")
				wave.reach = 20.0
				wave.windup = 0.2
				wave.count = WAVE_SIZE
				wave.alive_cap = WAVE_SIZE
				squad["leader_skill"] = wave
			squads.append(squad)
	var stage := {"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}}, "squads": squads}
	var map := BattleMap.new()
	map.setup(map_data, data.terrains, data.rules, data.objects)
	var sim := BattleSim.new()
	sim.setup(map, stage, data.units, data.rules, SEED, [], data.effects, data.move_types)
	return sim


# 個々の部隊に8体が入り、全員の陣営と初期位置を識別できるか確かめる。
func _check_setup(sim: BattleSim) -> bool:
	var units_ok := sim.n == 2 * PEOPLE_PER_SIDE and sim.alive_count(0) == PEOPLE_PER_SIDE \
		and sim.alive_count(1) == PEOPLE_PER_SIDE
	var squads_ok := sim.squad_n == 2 * SQUADS_PER_SIDE and sim.stage_squad_ids.size() == sim.squad_n
	_check(units_ok, "両軍とも初期960体")
	_check(squads_ok, "初期240部隊をすべて生成")
	if not units_ok or not squads_ok:
		return false
	var seen_squads := {}
	var seen_positions := {}
	var membership_ok := true
	for slot in sim.stage_squad_ids.size():
		var squad := sim.stage_squad_ids[slot]
		if squad < 0 or squad >= sim.squad_n or seen_squads.has(squad):
			membership_ok = false
			continue
		seen_squads[squad] = true
		var side := int(slot >= SQUADS_PER_SIDE)
		membership_ok = membership_ok and sim.squad_team[squad] == side \
			and sim.squad_members[squad].size() == TROOPS + 1 \
			and sim.squad_members[squad].has(sim.squad_leader[squad])
		for unit in sim.squad_members[squad]:
			membership_ok = membership_ok and sim.team[unit] == side and sim.squad_of[unit] == squad
			var position := sim.pos[unit]
			if not seen_positions.has(position):
				seen_positions[position] = true
	_check(membership_ok, "片側120部隊と指揮官・兵の所属")
	_check(seen_positions.size() == sim.n, "初期1,920体の座標に重複がない")
	return membership_ok


func _run(data: Dictionary, with_summons: bool) -> void:
	var start := Time.get_ticks_usec()
	var sim := _new_battle(data, with_summons)
	var setup_ms := (Time.get_ticks_usec() - start) / 1000.0
	print("召喚%s：準備 %.2f ms" % ["あり" if with_summons else "なし", setup_ms])
	if not _check_setup(sim):
		return

	var caster_ids := PackedInt32Array([
		sim.squad_leader[sim.stage_squad_ids[CASTER_SLOT]],
		sim.squad_leader[sim.stage_squad_ids[SQUADS_PER_SIDE + CASTER_SLOT]],
	])
	var first_waves := false
	var timings := PackedFloat64Array()
	var first_units := sim.n
	var first_squads := sim.squad_n
	var initial_pos := sim.pos[caster_ids[0]]
	# 両軍AIのまま、召喚なしの回で1部隊に前進を命じる。
	if not with_summons:
		sim.order_move(sim.squad_of[caster_ids[0]], initial_pos + Vector2(12, 0))
		_check(sim.squad_goal[sim.squad_of[caster_ids[0]]].is_equal_approx(initial_pos + Vector2(12, 0)), "前進命令が対象部隊に届く")

	for step in TICKS:
		start = Time.get_ticks_usec()
		sim.step()
		timings.append((Time.get_ticks_usec() - start) / 1000.0)
		if with_summons and not first_waves and sim.n >= first_units + 2 * WAVE_SIZE:
			var from_blue := 0
			var from_red := 0
			for unit in range(first_units, sim.n):
				if sim.summon_sources[unit] == caster_ids[0] and sim.team[unit] == 0 and sim.alive[unit] == 1:
					from_blue += 1
				if sim.summon_sources[unit] == caster_ids[1] and sim.team[unit] == 1 and sim.alive[unit] == 1:
					from_red += 1
			first_waves = sim.n == first_units + 2 * WAVE_SIZE and sim.squad_n == first_squads + 2 \
				and from_blue == WAVE_SIZE and from_red == WAVE_SIZE
			print("召喚の最初の増加：刻み %d、ユニット %d→%d、部隊 %d→%d、増加分の生存 青%d・赤%d" %
				[step + 1, first_units, sim.n, first_squads, sim.squad_n, from_blue, from_red])
			_check(first_waves, "両陣営の術者が2体ずつ別部隊に追加")
			if not first_waves:
				break
		if sim.winner != -1:
			break
	if with_summons and not first_waves and sim.n < first_units + 2 * WAVE_SIZE:
		_check(false, "両陣営の初回召喚を確認（終了時の累計 %d体）" % sim.n)
	var survivors := sim.alive_count(0) + sim.alive_count(1)
	_check(survivors < sim.n, "両軍AIで戦闘が進み、戦闘不能が出る")
	timings.sort()
	var p50 := timings[ceili(timings.size() * 0.50) - 1]
	var p95 := timings[ceili(timings.size() * 0.95) - 1]
	var p99 := timings[ceili(timings.size() * 0.99) - 1]
	print("%d刻み：p50 %.2f / p95 %.2f / p99 %.2f / 最大 %.2f ms。生存 青%d・赤%d、勝者 %d" %
		[timings.size(), p50, p95, p99, timings[-1], sim.alive_count(0), sim.alive_count(1), sim.winner])


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("OK ", label)
	else:
		_failures += 1
		print("NG ", label)
