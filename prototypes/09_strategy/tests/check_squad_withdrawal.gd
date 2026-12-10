# 指定部隊だけが離脱し、死傷と帰還が区別されることを確認する。
extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const WITHDRAW := {"type": "person_withdraw", "at": 0.2, "person": "escort"}
var data := Loader.load_all()
var stage := {"_attack_team": 0, "_owners": ["escort", "front", "guard"], "squads": [
	{"team": 0, "leader": "soldier", "x": 5.5, "y": 6.5, "facing": [1, 0], "hold": true,
		"troops": [{"type": "soldier", "count": 2}]},
	{"team": 0, "leader": "soldier", "x": 15.5, "y": 14.5, "facing": [1, 0], "hold": true, "troops": []},
	{"team": 1, "leader": "soldier", "x": 37.5, "y": 27.5, "facing": [-1, 0], "hold": true, "troops": []},
]}
var passed := 0
var failed := 0


# オートロードの読み込みを待つ。
func _initialize() -> void:
	_run.call_deferred()


# 途中保存・生存者の集計・戦略戦果を確認する。
func _run() -> void:
	var sim := _fixture([WITHDRAW, WITHDRAW.duplicate(true)])
	var before := _fixture([WITHDRAW, WITHDRAW.duplicate(true)])
	var after := _fixture([WITHDRAW, WITHDRAW.duplicate(true)])
	_check(sim.prepare_checkpoint() and before.prepare_checkpoint() and after.prepare_checkpoint(),
		"初期状態から途中保存を用意")
	_damage(sim, sim.squad_members[0][1])
	_advance(sim, 5)
	_check(sim.battle_person_state("escort") == "alive" and before.restore_checkpoint(sim.capture_checkpoint()),
		"発令前の生存兵と途中保存を確認")
	sim.step()
	before.step()
	_check(sim.battle_person_state("escort") == "withdrawn" and sim.squad_alive[0] == 0 and sim.alive_count(0) == 1
		and sim.winner == -1, "生き残った指定部隊だけが撤退し、戦闘を継続")
	var notifications: PackedFloat32Array = sim.native.get_events()
	var deaths := 0
	for i in range(0, notifications.size(), 5):
		if int(notifications[i]) == 1:
			deaths += 1
	_check(deaths == 0 and sim.native.capture_checkpoint().decode_u32(4) == 17
		and _fixture([]).native.capture_checkpoint().decode_u32(4) < 17,
		"撤退は死亡を通知せず、撤退した戦闘だけ新しい記録を使う")
	var result := StrategyBattle.collect(sim, stage)
	var escort: Dictionary = result.survivors.get("escort", {})
	_check(escort.get("withdrawn", false) and escort.leader and escort.troops == 1,
		"撤退した本人と生存兵だけを戦果に数える")
	_check(StrategyBattle.collect(before, stage) == result and after.restore_checkpoint(sim.capture_checkpoint())
		and StrategyBattle.collect(after, stage) == result and before.checksum() == sim.checksum()
		and after.checksum() == sim.checksum(), "撤退前後からの再開で戦闘状態と帰還人数が一致")
	_advance(after, 12)
	_check(after.battle_person_state("escort") == "withdrawn" and after.alive_count(0) == 1,
		"重複命令とロード後の刻みで二重に処理しない")
	var dead := _fixture([WITHDRAW])
	_damage(dead, dead.squad_members[0][0])
	_advance(dead, 6)
	var stranded: Dictionary = StrategyBattle.collect(dead, stage).survivors.get("escort", {})
	_check(stranded.get("withdrawn", false) and not stranded.leader and stranded.troops == 2
		and dead.battle_person_state("escort") == "defeated", "本人が戦闘不能でも後任と生存兵を撤退させる")

	var all := _fixture([WITHDRAW, WITHDRAW.merged({"person": "front"}, true)])
	_advance(all, 6)
	_check(all.winner == 1 and all.alive_count(0) == 0, "最後の部隊の撤退後は相手側が勝利")
	var reserve := _fixture([WITHDRAW, {"type": "person_arrival", "at": 0.3, "person": "escort", "area": "dock"}])
	_advance(reserve, 10)
	_check(reserve.battle_person_state("escort") == "alive" and reserve.alive_count(0) == 4,
		"未到着への撤退指示は、後から来る予備隊を消さない")

	_strategy_return()
	print("指定部隊の撤退 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 生存人数と占領時の扱いを既存の戦略コアで確認する。
func _strategy_return() -> void:
	var core = StrategyData.make_core()
	core.new_game(690)
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	if not _check(not attack.is_empty(), "通常の戦略出撃を作る"):
		return
	var origin: String = core.persons.p01.base
	var exp: int = core.persons.p01.exp
	core.apply_battle(attack, {"winner": "attack", "survivors": {"p01": {"leader": false, "troops": 2, "withdrawn": true}}})
	_check(core.persons.p01.base == origin and core.persons.p01.troops == 2 and core.persons.p01.exp == exp
		and core.persons.p01.acted and core.bases.b15.owner == attack.attacker, "勝利しても撤退者は出撃元へ帰還し、生存兵を維持")
	var defense = StrategyData.make_core()
	defense.new_game(690)
	var counter: Dictionary = defense.make_attack(["p01"], "b15")
	if not _check(not counter.defenders.is_empty(), "守備の人材が参加する"):
		return
	var guard: String = counter.defenders[0]
	var guard_exp: int = defense.persons[guard].exp
	defense.apply_battle(counter, {"winner": "defend", "survivors": {guard: {"leader": true, "troops": 2, "withdrawn": true}}})
	_check(defense.persons[guard].troops == 2 and defense.persons[guard].base == "b15"
		and defense.persons[guard].exp == guard_exp, "防衛に勝っても個別撤退者に勝利経験を付けない")


# 離脱以外の計算は通常の部隊戦と同じ部品を使う。
func _fixture(tracks: Array) -> Sim:
	var map := Map.new()
	var blank := Map.blank_dict(40, 30)
	blank.areas = {"dock": [[5, 6], [5, 6]]}
	map.setup(blank, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 331, [{"name": "撤退の合図", "tracks": tracks}], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 一人だけを事前に戦闘不能にし、撤退が兵を復活させないことを確かめる。
func _damage(sim: Sim, unit: int) -> void:
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[unit], "radius": 0.12,
		"t0": 1, "t1": 2, "dps": 300000.0})


# 指定の刻みまたは決着まで進める。
func _advance(sim: Sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


# 結果を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
