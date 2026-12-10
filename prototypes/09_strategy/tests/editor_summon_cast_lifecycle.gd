# 作者画面で作った召喚で、対象が消えた場合と術者側の中断を見比べる。
extends "res://tests/check_summon_skill_editor.gd"

const WINDUP_TICKS := 15
const WAIT_LIMIT := 240


# 親の試験で制作・割り当て・保存を済ませた技を、そのまま通常戦闘に渡す。
func _check_battle(assigned: Dictionary) -> void:
	for mode: String in ["outside", "target_down", "caster_down", "caster_withdraws", "reuse"]:
		if not await _open_trial(assigned, mode == "outside"):
			return
		_check_trial(current_scene.sim, mode)
		await _close_trial()


# 対象や術者が外れても、両陣営を残して戦闘終了の影響と区別する。
func _open_trial(assigned: Dictionary, outside: bool) -> bool:
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	trial._seed = SEED
	trial._owners = ["pilot", "foe", "rear", "enemy_rear"]
	trial._attack_team = 0
	trial.squads[0].leader_skill = assigned
	trial.squads[0].hold = true
	trial.squads[1].leader = "archer"
	trial.squads[1].hold = true
	if outside:
		trial.squads[1].x = 16.5
	for side: int in [0, 1]:
		trial.squads.append({"leader": "archer", "team": side, "x": 32.5, "y": 3.5 + side * 23.0,
			"facing": [1, 0], "troops": [], "hold": true})
	if outside:
		trial.squads[2].x = 8.5
		trial.squads[2].y = 12.5
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": trial}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "再読込した召喚技で通常戦闘を開始"):
		bridge.battle_request.clear()
		return false
	await scene_changed
	bridge.battle_request.clear()
	current_scene.paused = true
	current_scene.sim.set_auto(0, false)
	current_scene.sim.set_auto(1, false)
	return true


# 対象の死亡は確定した召喚を消さない。術者の死亡・撤退では発動前に取り消す。
func _check_trial(sim, mode: String) -> void:
	var caster: int = sim.squad_leader[0]
	var enemy: int = sim.squad_leader[1]
	var original: int = sim.n
	if mode == "outside":
		var no_cast := true
		for _tick in 90:
			sim.step()
			no_cast = no_cast and sim.native.get_summon_casts().is_empty()
		_check(no_cast and sim.n == original and sim.winner == -1,
			"敵が射程外にしかいなければ、味方が近くても詠唱を始めない")
		return
	for _tick in WAIT_LIMIT:
		sim.step()
		if not sim.native.get_summon_casts().is_empty():
			break
	var casting: PackedFloat32Array = sim.native.get_summon_casts()
	if not _check(casting.size() == 4 and int(casting[0]) == caster and int(sim.native.get_targets()[caster]) == enemy
			and sim.n == original, "射程内の敵をきっかけに、術者が詠唱を始める（%s）" % mode):
		return
	var cast_tick: int = sim.tick
	var cooldown: float = sim.types[sim.utype[caster]].get("cooldown", 1.0)
	var cooldown_scale: float = sim.native.get_unit_mods(caster)[2]
	if mode == "target_down":
		_fell_next_tick(sim, enemy)
	elif mode == "caster_down":
		_fell_next_tick(sim, caster)
	elif mode == "caster_withdraws":
		_check(sim.native.withdraw_squad(0), "詠唱中の術者の部隊を撤退させる")
	for _tick in range(1, WINDUP_TICKS):
		sim.step()
	_check(sim.n == original and sim.winner == -1, "発動直前でも兵は増えず、両軍が残る（%s）" % mode)
	sim.step()
	if mode in ["caster_down", "caster_withdraws"]:
		_check(sim.alive[caster] == 0 and sim.n == original and sim.native.get_summon_casts().is_empty(),
			"術者が倒れるか撤退すると、詠唱と予約した出現が消える（%s）" % mode)
		return
	var sources: PackedInt32Array = sim.native.get_summon_sources()
	if not _check(sim.tick == cast_tick + WINDUP_TICKS and sim.n == original + 2
			and sources.count(caster) == 2, "下見と同じ15刻み後に、選んだ兵を2体出す（%s）" % mode):
		return
	var center: Vector2 = sim.pos[caster]
	var first: Vector2 = sim.pos[original]
	var second_place: Vector2 = sim.pos[original + 1]
	_check(sim.team[original] == sim.team[caster] and sim.team[original + 1] == sim.team[caster]
		and center.distance_to(first) < 5.0 and center.distance_to(second_place) < 5.0,
		"召喚した2体は選ばれた敵の位置ではなく術者の近くに味方として出る")
	if mode == "target_down":
		_check(sim.alive[enemy] == 0, "選んだ敵が倒れても、確定済みの一時部隊は出現する")
		for _tick in 60:
			sim.step()
		_check(sim.n == original + 2 and sim.native.get_summon_casts().is_empty(),
			"次の射程内の敵がいなければ、生存枠に空きがあっても再使用しない")
		return
	for _tick in WAIT_LIMIT:
		sim.step()
		if not sim.native.get_summon_casts().is_empty():
			break
	var second: PackedFloat32Array = sim.native.get_summon_casts()
	var gap: int = sim.tick - cast_tick
	var minimum := ceili(cooldown * cooldown_scale * sim.rules.tick_rate - 0.0001)
	if not _check(second.size() == 4 and gap >= minimum and gap <= minimum + 1 and sim.n == original + 2,
			"再使用は通常の攻撃間隔を待ち、次の詠唱と発動を分ける（%d刻み）" % gap):
		return
	for _tick in WINDUP_TICKS:
		sim.step()
	_check(sim.native.get_summon_sources().count(caster) == 3,
		"再発動では、生存上限までの不足分だけを出す")


# 戦闘の時刻付き危険区域を使い、次の刻みで指定した一人だけを倒す。
func _fell_next_tick(sim, unit: int) -> void:
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[unit], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 100000.0})
