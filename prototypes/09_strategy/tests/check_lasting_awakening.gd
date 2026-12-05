# 覚醒した隊長が帰還すると、同じ人材の姿を次の出撃へ引き継ぐ。
extends "res://tests/check_chapter_economy.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Cuts := preload("res://scripts/battle_cutscene.gd")
const WORK := "res://data/strategy/rebuilt_pass.json"
const TRACK := {"type": "cutscene", "pause_battle": true, "awakening_person": "mio",
	"awakening_unit": "archer", "awakening_persistent": true}


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var example: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json")
	doc.battle_skills = example.battle_skills
	var core = Strategy.make_core(doc)
	core.new_game(951)
	core.persons.mio.battle_skill = "old_personal_override"
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(core, attack, "attack")
	var form := Cuts.awakening(TRACK)
	_check(form.get("persistent") == true, "作者が選んだ永続指定を覚醒の実行へ渡す")
	var sim := _battle(stage, TRACK)
	var resumed := _battle(stage, TRACK)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "途中保存を準備する")
	var unit: int = sim.awaken_person(form)
	_check(unit >= 0 and sim.type_ids[sim.utype[unit]] == "archer", "戦闘中は同じユニットが弓兵になる")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()), "覚醒直後から戦闘を再開する")
	_finish(resumed)
	var result := Battle.collect(resumed, stage)
	_check(result.get("awakenings", {}).get("mio") == {"unit": "archer", "skill": ""},
		"保存して再開しても生き残った本人の変身を戦果に含める")
	var old := {"id": core.persons.mio.id, "faction": core.persons.mio.faction,
		"level": core.persons.mio.level, "exp": core.persons.mio.exp}
	core.apply_battle(attack, result)
	var facts := {"world": Flow.world_facts(core.bases.values(), core.persons.values(), {}, core.factions)}
	var condition: Variant = Flow.evaluate_condition('return person_unit("mio") == "archer" and person_unit("missing") == nil', facts)
	_check(condition is bool and condition, "章のLuaは覚醒後の本人を判定できる")
	var person: Dictionary = core.persons.mio
	_check(person.leader == "archer" and person.get("battle_skill", "") == "" and person.id == old.id
		and person.faction == old.faction and person.level == old.level and person.exp == old.exp,
		"本人・所属・経験を保ち、元の個人技の上書きを外す")
	var reopened = Strategy.make_core(doc)
	_check(reopened.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and Battle.build_stage(reopened, attack, "attack").squads[0].leader == "archer",
		"戦略セーブの再開後、次の出撃にも新しい兵種を使う")
	var temporary := TRACK.duplicate()
	temporary.erase("awakening_persistent")
	var transient := _battle(stage, temporary)
	transient.awaken_person(Cuts.awakening(temporary))
	_finish(transient)
	_check(not Battle.collect(transient, stage).has("awakenings"), "今までどおり一時的な変身も使える")
	_returning_scenarios(doc, attack, stage)
	print("覚醒の戦略引き継ぎ 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _returning_scenarios(doc: Dictionary, attack: Dictionary, stage: Dictionary) -> void:
	var form := Cuts.awakening(TRACK)
	var temporary := TRACK.duplicate()
	temporary.awakening_unit = "soldier"
	temporary.erase("awakening_persistent")
	var learned := TRACK.duplicate()
	learned.awakening_skill = "b04_mark"
	var living := _battle(stage, TRACK, true, [temporary, learned])
	var leader := living.awaken_person(form)
	_check(living.awaken_person(Cuts.awakening(learned)) == leader, "後の永続指定で本人の技も更新する")
	_check(living.awaken_person(Cuts.awakening(temporary)) == leader
		and living.type_ids[living.utype[leader]] == "soldier", "一時指定は戦闘中の兵種を変更する")
	living.withdraw_person_squad("mio")
	var result := Battle.collect(living, stage)
	_check(result.survivors.mio.withdrawn and result.awakenings.mio == {"unit": "archer", "skill": "b04_mark"},
		"本人が途中撤退しても最後の永続指定の兵種と技で帰還する")

	var core = Strategy.make_core(doc)
	core.new_game(951)
	core.apply_battle(attack, result)
	var reopened = Strategy.make_core(doc)
	_check(reopened.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and reopened.persons.mio.battle_skill == "b04_mark"
		and Battle.build_stage(reopened, attack, "attack").squads[0].leader_skill == doc.battle_skills.b04_mark,
		"次の出撃で作品専用の技を覚醒した本人に割り当てる")

	var lost := _battle(stage, TRACK, true)
	var original := lost.awaken_person(form)
	lost.native.add_hazard({"shape": "circle", "center": lost.pos[original], "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 30000})
	for step in 5:
		lost.step()
	var promoted := Battle.collect(lost, stage)
	_check(lost.battle_person_state("mio") == "defeated" and promoted.survivors.mio == {"leader": false, "troops": 1}
		and not promoted.has("awakenings"), "後任の兵は帰還し、倒れた本人の覚醒は引き継がない")


func _battle(stage: Dictionary, track: Dictionary, with_guard := false, other_tracks: Array = []) -> Sim:
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(36, 24), data.terrains, data.rules, data.objects)
	var setup := stage.duplicate(true)
	for i in setup.squads.size():
		setup.squads[i].merge({"x": 4.5 if i == 0 else 31.5, "y": 8.5, "facing": [1, 0] if i == 0 else [-1, 0], "hold": true, "troops": []}, true)
	if with_guard:
		setup.squads[0].troops = [{"type": "soldier", "count": 1}]
	var sim := Sim.new()
	sim.setup(map, setup, data.units, data.rules, 951, [{"name": "港の誓い", "tracks": [track] + other_tracks}], data.effects, data.move_types)
	return sim


func _finish(sim: Sim) -> void:
	for step in 120:
		if sim.winner != -1:
			break
		sim.step()
