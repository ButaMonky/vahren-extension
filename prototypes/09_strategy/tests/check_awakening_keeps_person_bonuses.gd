# 覚醒後も本人の補正を保持し、戦闘・戦略のセーブへ引き継ぐ。
extends "res://tests/check_lasting_awakening.gd"


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var sample: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json")
	doc.battle_skills = sample.battle_skills
	var core = Strategy.make_core(doc)
	core.new_game(951)
	_check(_event(core, "set_person_battle_bonus('mio','hp',20)\nset_person_battle_bonus('mio','atk',7)"),
		"章のLuaでミオの体力+20・攻撃+7を記録する")
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(core, attack, "attack")
	var base: Dictionary = Loader.units_for(stage).archer
	var track := TRACK.duplicate()
	track.awakening_skill = "b04_mark"
	var form := Cuts.awakening(track)
	var alternate := {"type": "person_skill", "at": 0.0, "person": "mio", "target": "ren", "skill": "b04_mark"}
	var sim := _battle(stage, track, true, [alternate])
	var reload := _battle(stage, track, true, [alternate])
	_check(sim.prepare_checkpoint() and reload.prepare_checkpoint(), "覚醒のある戦闘の途中保存を準備")
	var start: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var original_position := sim.pos[start]
	var original_max: PackedFloat32Array = sim.native.get_max_hp()
	sim.native.add_hazard({"shape": "circle", "center": original_position, "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 600})
	sim.step()
	var before: PackedFloat32Array = sim.native.get_hp()
	var unit: int = sim.awaken_person(form)
	var max_hp: PackedFloat32Array = sim.native.get_max_hp()
	var after: PackedFloat32Array = sim.native.get_hp()
	var profile: Dictionary = sim.types[sim.utype[start]]
	_check(unit == start and profile.hp == float(base.hp) + 20.0 and profile.atk == float(base.atk) + 7.0
		and profile.has("homing_shot") and sim.pos[unit] == original_position,
		"同じ本人が位置・能力補正を持ったまま弓兵と新しい技へ変わる")
	var scripted: int = sim._scripted_skill_types.get([sim.utype[start], "b04_mark"], -1)
	_check(scripted >= 0 and sim.types[scripted].atk == float(base.atk) + 7.0,
		"覚醒後の本人に台本が別に発動させる技にも攻撃補正が入る")
	_check(before[start] < original_max[start] and is_equal_approx(after[start] / max_hp[start], before[start] / original_max[start])
		and max_hp[start] == float(base.hp) + 20.0, "新しい最大体力でも変身前の残り体力の割合を維持する")
	_check(reload.restore_checkpoint(sim.capture_checkpoint()) and reload.native.get_max_hp() == max_hp
		and reload.native.get_hp() == after and reload.type_ids[reload.utype[start]] == "archer",
		"覚醒の途中保存を再開しても補正と負傷を維持する")
	reload.withdraw_person_squad("mio")
	core.apply_battle(attack, Battle.collect(reload, stage))
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and restored.persons.mio.leader == "archer" and restored.persons.mio.battle_skill == "b04_mark"
		and Battle.build_stage(restored, attack, "attack").squads[0].leader_battle_bonuses == {"hp": 20.0, "atk": 7.0},
		"本人の帰還後は戦略セーブを経ても覚醒した兵種・技・補正で出撃する")
	var stock_stage := stage.duplicate(true)
	stock_stage["_legacy_awakening_without_bonuses"] = true
	var legacy := _battle(stock_stage, track)
	var legacy_reload := _battle(stock_stage, track)
	_check(legacy.prepare_checkpoint() and legacy_reload.prepare_checkpoint(), "旧方式の初期兵種表を用意")
	var legacy_unit := legacy.awaken_person(form)
	_check(legacy_unit >= 0 and legacy_reload.restore_checkpoint(legacy.capture_checkpoint())
		and legacy_reload.native.get_max_hp()[legacy_unit] == float(base.hp),
		"旧方式の戦闘中セーブは保存時の変身結果で再開する")
	_check_two_people(stage, base)
	_check_reserve(stage, base)
	print("覚醒した人材の能力補正 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))

func _check_two_people(source: Dictionary, base: Dictionary) -> void:
	var stage := source.duplicate(true)
	var other: Dictionary = stage.squads[0].duplicate(true)
	other.leader_battle_bonuses = {"hp": -5, "atk": 2}
	stage.squads.insert(1, other)
	stage._owners.insert(1, "another")
	var track := TRACK.duplicate()
	track.awakening_person = "another"
	var battle := _battle(stage, TRACK, false, [track])
	var first := battle.awaken_person(Cuts.awakening(TRACK))
	var second := battle.awaken_person(Cuts.awakening(track))
	var health: PackedFloat32Array = battle.native.get_max_hp()
	_check(first >= 0 and second >= 0 and battle.utype[first] != battle.utype[second]
		and is_equal_approx(health[first], float(base.hp) + 20.0) and is_equal_approx(health[second], float(base.hp) - 5.0),
		"技を指定しない同じ兵種の覚醒でも二人の補正を取り違えない")

func _check_reserve(source: Dictionary, base: Dictionary) -> void:
	var data := Loader.load_all()
	var terrain := Map.blank_dict(36, 24)
	terrain.areas = {"north_gate": [[6, 8], [8, 10]]}
	var map := Map.new()
	map.setup(terrain, data.terrains, data.rules, data.objects)
	var stage := source.duplicate(true)
	for index: int in stage.squads.size():
		stage.squads[index].merge({"x": 4.5 if index == 0 else 31.5, "y": 8.5,
			"facing": [1, 0] if index == 0 else [-1, 0], "hold": true, "troops": []}, true)
	stage.squads.append({"team": 0, "leader": "soldier", "troops": [], "x": 3.5, "y": 6.5, "facing": [1, 0], "hold": true})
	stage._owners.append("")
	var arrival := {"type": "person_arrival", "at": 0.2, "person": "mio", "area": "north_gate"}
	var battle := Sim.new()
	battle.setup(map, stage, data.units, data.rules, 951, [{"name": "北門の予備隊", "tracks": [arrival, TRACK]}],
		data.effects, data.move_types)
	var pending := battle.pending_reserve("mio") and battle.stage_squad_ids[0] == -1
	for frame: int in 10:
		battle.step()
	var arrived: bool = battle.battle_person_state("mio") == "alive" and battle.stage_squad_ids[0] >= 0
	var unit := battle.awaken_person(Cuts.awakening(TRACK))
	_check(pending and arrived and unit >= 0 and is_equal_approx(battle.native.get_max_hp()[unit], float(base.hp) + 20.0),
		"途中参加する予備隊も出現後の覚醒で本人の補正を引き継ぐ")
