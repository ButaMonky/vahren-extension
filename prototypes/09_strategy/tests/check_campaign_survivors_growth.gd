# 通常決着・時間切れ・撤退を、元の隊長と兵の状態から戦略へ戻して照合する。
extends "res://tests/check_chapter_economy.gd"

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const WORK := "res://data/strategy/rebuilt_pass.json"
const WITHDRAW := {"name": "灯台から離脱", "tracks": [{"type": "person_withdraw", "at": 0.6, "person": "mio"}]}


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var timed = _core(doc)
	var attack: Dictionary = timed.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(timed, attack, "attack")
	var original := _fixture(stage, [])
	var reopened := _fixture(stage, [])
	var prepared := original.prepare_checkpoint() and reopened.prepare_checkpoint()
	var captain: int = original.squad_members[0][0]
	_kill(original, captain)
	_advance(original, 6)
	_check(original.battle_person_state("mio") == "defeated" and original.squad_leader[0] != captain and _live_count(original, 0) == 2,
		"元の隊長だけが倒れ、昇格した兵を含む配下二人が戦闘を続ける")
	_check(prepared and reopened.restore_checkpoint(original.capture_checkpoint()),
		"隊長が交代した戦闘を途中保存して再開する")
	_advance(reopened, 125)
	var result := Battle.collect(reopened, stage)
	_check(result.get("timeout", false) and result.survivors.mio == {"leader": false, "troops": 2},
		"時間切れでは元の隊長の戦闘不能と帰還兵二人を正しく返す")
	var old: Dictionary = timed.persons.mio.duplicate(true)
	timed.apply_battle(attack, result)
	_check(timed.persons.mio.troops == 2 and timed.persons.mio.base == old.base
		and timed.persons.mio.exp == old.exp and timed.bases.pass.owner == attack.defender,
		"時間切れは拠点を動かさず、出撃元へ兵だけを戻し経験値を足さない")
	var restored = _core(doc)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(timed.to_dict()))).is_empty()
		and restored.persons.mio.troops == 2 and restored.persons.mio.exp == old.exp,
		"帰還後の戦略保存でも数と経験を維持する")

	var pulled = _core(doc)
	var withdrawn := _fixture(stage, [WITHDRAW])
	_kill(withdrawn, withdrawn.squad_members[0][0])
	_advance(withdrawn, 30)
	result = Battle.collect(withdrawn, stage)
	_check(result.survivors.mio == {"leader": false, "troops": 2, "withdrawn": true},
		"指定部隊の撤退でも元の隊長と二人の兵を区別する")
	pulled.apply_battle(attack, result)
	_check(pulled.persons.mio.troops == 2 and pulled.persons.mio.base == old.base and pulled.persons.mio.exp == old.exp,
		"撤退後の戦略でも生存兵だけが同じ出撃元に帰還する")

	_ordinary_results(doc, stage, attack)
	_defender_returns(doc)
	_defend_and_refill(doc)
	print("戦果の帰還兵と経験の点検 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _ordinary_results(doc: Dictionary, stage: Dictionary, attack: Dictionary) -> void:
	var core = _core(doc)
	var sim := _fixture(stage, [])
	_kill(sim, sim.squad_members[0][0])
	_advance(sim, 6)
	var before := Battle.collect(sim, stage)
	_check(sim.winner == -1 and before.survivors.mio == {"leader": false, "troops": 2}, "全軍撤退の戦果でも後任と生存兵を元の隊長から区別する")
	var retreat = _core(doc)
	before["retreat"] = true
	retreat.apply_battle(attack, before)
	_check(retreat.persons.mio.troops == 2 and retreat.persons.mio.base == attack.from
		and retreat.persons.mio.exp == 0 and retreat.bases.pass.owner == attack.defender,
		"全軍撤退では二人とも出撃元へ戻り、経験値と領有は変わらない")

	_kill(sim, sim.squad_members[1][0])
	_advance(sim, 15)
	var result := Battle.collect(sim, stage)
	_check(sim.winner == 0 and sim.battle_person_state("mio") == "defeated"
		and sim.squad_leader[0] != sim.squad_members[0][0] and _live_count(sim, 0) == 2
		and result.survivors.mio == {"leader": false, "troops": 2},
		"通常の攻撃勝利でも元の隊長の戦闘不能と兵二人を別々に数える")
	core.apply_battle(attack, result)
	_check(core.bases.pass.owner == attack.attacker and core.persons.mio.troops == 2
		and core.persons.mio.base == attack.from and core.persons.mio.exp == 0,
		"占領は成立し、倒れた隊長は経験値を得ず配下二人が出撃元に帰る")
	var resumed = _core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and resumed.persons.mio.troops == 2 and resumed.persons.mio.base == attack.from and resumed.persons.mio.exp == 0,
		"通常勝利の保存再開でも帰還した二人と経験値を維持する")


func _defender_returns(doc: Dictionary) -> void:
	var core = _core(doc)
	var attack: Dictionary = core.make_attack(["suzu"], "port")
	var stage := Battle.build_stage(core, attack, "defend")
	stage.squads[0].troops = []
	var sim := _fixture(stage, [], true)
	var captain: int = sim.squad_members[1][0]
	_kill(sim, captain)
	_advance(sim, 6)
	_kill(sim, sim.squad_members[0][0])
	_advance(sim, 15)
	var result := Battle.collect(sim, stage)
	_check(sim.winner == 0 and sim.battle_person_state("mio") == "defeated" and _live_count(sim, 1) == 2
		and result.survivors.mio == {"leader": false, "troops": 2}, "通常の防衛勝利でも後任と生存兵二人が元の隊長とは別に戻る")
	core.apply_battle(attack, result)
	_check(core.bases.port.owner == attack.defender and core.persons.mio.base == attack.to
		and core.persons.mio.exp == 0 and core.persons.mio.troops == 2 and core.persons.ren.exp == 1,
		"防衛拠点には二人が残り、戦闘不能の本人は経験値を得ず、もう一人の生存隊長には付く")


func _defend_and_refill(doc: Dictionary) -> void:
	var core = _core(doc)
	var levels := []
	var experiences := []
	var clean_wins := true
	for i in 3:
		while core.current_faction() != "coast":
			core.end_faction_turn()
		var problem: String = core.can_attack(["suzu"], "port")
		if not problem.is_empty(): print("防衛戦の出撃条件 ", problem)
		clean_wins = clean_wins and problem.is_empty()
		var attack: Dictionary = core.make_attack(["suzu"], "port")
		var stage := Battle.build_stage(core, attack, "defend")
		stage.squads[0].troops = []
		# 少人数の攻め手を試験に配置する。決着は最後の攻め手が倒れる通常の条件。
		var sim := _fixture(stage, [], true)
		_kill(sim, sim.squad_members[0][0])
		_advance(sim, 12)
		var result := Battle.collect(sim, stage)
		clean_wins = clean_wins and sim.winner == 0 and result.winner == "defend"
		core.apply_battle(attack, result)
		levels.append(int(core.persons.mio.level))
		experiences.append(int(core.persons.mio.exp))
		core.end_faction_turn()
	print("防衛戦の成長 ", JSON.stringify({"wins": clean_wins, "levels": levels, "xp": experiences}))
	_check(clean_wins and levels == [1, 1, 2] and experiences == [1, 2, 0],
		"三度の通常防衛戦で経験値が勝利ごとに増え、レベル2に上がる")
	var person: Dictionary = core.persons.mio
	var treasury: Dictionary = core.faction(person.faction)
	var available: int = treasury.money
	var cap: int = core.max_troops(person)
	var cost: int = (cap - person.troops) * core.troop_cost(person.troop)
	_check(cap == 9 and core.hire_troops("mio", person.troop).is_empty()
		and person.troops == 9 and treasury.money == available - cost,
		"昇格後の上限九人まで補充し、増えた人数分だけ勢力資金を使う")
	var resumed = _core(doc)
	var loaded: bool = resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
	var next: Dictionary = resumed.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(resumed, next, "attack")
	_check(loaded and resumed.persons.mio.level == 2 and resumed.persons.mio.exp == 0
		and stage.squads[0].troops[0].count == 9, "再開後の通常出撃もレベルと九人の兵を引き継ぐ")


func _core(doc: Dictionary):
	var core = Strategy.make_core(doc)
	core.new_game(958)
	core.persons.mio.troops = 2
	return core


func _fixture(stage: Dictionary, programs: Array, keep_defenders := false) -> Sim:
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(48, 28), data.terrains, data.rules, data.objects)
	var setup := stage.duplicate(true)
	setup.time_limit_sec = 3
	for i in setup.squads.size():
		setup.squads[i].merge({"x": 8.5 if i == 0 else 39.5, "y": 8.5 + 6.0 * i,
			"facing": [1, 0] if i == 0 else [-1, 0], "hold": true}, true)
		if i > 0 and not keep_defenders:
			setup.squads[i].troops = []
	var sim := Sim.new()
	sim.setup(map, setup, data.units, data.rules, 958, programs, data.effects, data.move_types)
	return sim


func _kill(sim: Sim, member: int) -> void:
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[member], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 30000})


func _advance(sim: Sim, until: int) -> void:
	for step in range(sim.tick, until):
		if sim.winner != -1:
			break
		sim.step()


func _live_count(sim: Sim, squad: int) -> int:
	var count := 0
	for unit: int in sim.squad_members[squad]:
		count += sim.alive[unit]
	return count
