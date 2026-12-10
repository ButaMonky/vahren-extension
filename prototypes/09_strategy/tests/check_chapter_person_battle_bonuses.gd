# 章で本人に与えた能力補正を、保存再開と通常出撃で確かめる。
extends "res://tests/check_chapter_person_promotion.gd"

const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")


func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	doc.equipment_defs = {"training_vest": {"name": "訓練着", "slot": "armor", "bonuses": {"hp": 12}, "resist": {}}}
	for p: Dictionary in doc.persons:
		if p.id == "mio":
			p.equipment = {"armor": "training_vest"}
			p.battle_bonuses = {"atk": 3}
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var facts := {"world": _facts(core)}
	var original: Variant = Flow.evaluate_condition("return person_battle_bonus('mio','atk') == 3 and person_battle_bonus('mio','hp') == 0 and person_battle_bonus('missing','hp') == nil and person_battle_bonus('mio','unknown') == nil", facts)
	_check(original is bool and original, "初期補正・未設定・存在しない人材や能力を区別")
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	_check(flow.start({"id": "training", "name": "海峡の訓練", "start": "award", "nodes": [
		{"id": "award", "kind": "lua_effect", "lua": "set_person_battle_bonus('mio','hp',15)\nif person_battle_bonus('mio','hp') == 15 then set_person_battle_bonus('mio','atk',6) end", "next": "test"},
		{"id": "test", "kind": "branch", "lua": "return person_battle_bonus('mio','atk') == 6 and person_battle_bonus('mio','hp') == 15", "yes": "go", "no": "stop"},
		{"id": "go", "kind": "end", "text": "訓練を終え、海峡へ向かう。"}, {"id": "stop", "kind": "end", "text": "訓練を続ける。"}]})
		and flow.current_id == "go", "同じ効果と続く条件で補正を読み分けて分岐")
	var signature: String = core.state_hash()
	_check(not _event(core, "set_person_battle_bonus('mio','hp',10)\nset_person_battle_bonus('mio','fake',1)")
		and not _event(core, "set_person_battle_bonus('missing','hp',10)")
		and not _event(core, "set_person_battle_bonus('mio','speed',21)")
		and core.state_hash() == signature, "人材・能力・範囲が不正なら手前の正しい変更も取り消す")
	var write_from_condition: Variant = Flow.evaluate_condition("set_person_battle_bonus('mio','hp',3)\nreturn true", {"world": _facts(core)})
	_check(write_from_condition is String, "条件用Luaからは能力を変更できない")
	var reopened = Strategy.make_core(doc)
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(save).is_empty() and reopened.persons.mio.battle_bonuses == {"hp": 15.0, "atk": 6.0},
		"通常の戦略セーブで本人の能力補正を再開")
	var broken := save.duplicate(true)
	for p: Dictionary in broken.persons:
		if p.id == "mio":
			p.battle_bonuses = {"hp": "15"}
	_check("能力補正" in reopened.from_dict(broken) and reopened.state_hash() == signature,
		"壊れた補正を含む保存を拒否して現在の進行を維持")
	_check("能力補正" in Author.validate(doc.merged({"persons": broken.persons}, true)), "作者の初期データも検査する")
	var attack: Dictionary = reopened.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(reopened, attack, "attack")
	_check(stage.squads[0].get("leader_battle_bonuses", {}) == {"hp": 15.0, "atk": 6.0}, "再開後の通常出撃に本人の補正が渡る")
	_battle_stats(stage.duplicate(true))
	var boosted_hit := _first_hit(stage, true)
	var standard_hit := _first_hit(stage, false)
	_check(standard_hit > 0.0 and boosted_hit > standard_hit,
		"同じ位置と相手で本人の攻撃補正が実際のダメージを増やす")
	_check(_event(reopened, "set_person_battle_bonus('mio','hp',0)\nset_person_battle_bonus('mio','atk',0)")
		and not reopened.persons.mio.has("battle_bonuses"), "0で指定を消し、兵種と装備の値に戻す")
	print("章の人材の能力補正 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _battle_stats(stage: Dictionary) -> void:
	var other: Dictionary = stage.squads[0].duplicate(true)
	other.erase("leader_equipment")
	other.leader_battle_bonuses = {"hp": 2, "atk": -1}
	stage.squads.insert(1, other)
	var loaded := Loader.load_all(stage)
	var sim := _battle_sim(loaded)
	var squad: int = sim.stage_squad_ids[0]
	var captain: int = sim.squad_leader[squad]
	var base: Dictionary = loaded.units[stage.squads[0].leader]
	var member: int = sim.squad_members[squad][1]
	var troop: Dictionary = loaded.units[stage.squads[0].troops[0].type]
	var hp: PackedFloat32Array = sim.native.get_hp()
	_check(is_equal_approx(hp[captain], float(base.hp) + 27.0)
		and is_equal_approx(float(sim.types[sim.utype[captain]].atk), float(base.atk) + 6.0)
		and is_equal_approx(hp[member], float(troop.hp)),
		"実戦では本人のHPと攻撃に補正し、装備とは合算し配下には加えない")
	var other_id: int = sim.squad_leader[sim.stage_squad_ids[1]]
	_check(is_equal_approx(hp[other_id], float(base.hp) + 2.0)
		and is_equal_approx(float(sim.types[sim.utype[other_id]].atk), float(base.atk) - 1.0),
		"同じ兵種の別の隊長は別の正負の補正で出る")
	sim.step()
	var resumed := _battle_sim(loaded)
	var checkpoint: PackedByteArray = sim.native.capture_checkpoint()
	_check(not checkpoint.is_empty() and resumed.native.restore_checkpoint(checkpoint)
		and resumed.native.get_hp() == sim.native.get_hp(),
		"戦闘途中の保存でも、同じ二人の補正を持つ兵種を復元する")


func _battle_sim(loaded: Dictionary) -> Sim:
	var battle_map := Map.new()
	battle_map.setup(loaded.map, loaded.terrains, loaded.rules, loaded.objects)
	var sim := Sim.new()
	sim.setup(battle_map, loaded.stage, loaded.units, loaded.rules, 937, loaded.gimmicks, loaded.effects, loaded.move_types)
	return sim

func _first_hit(source_stage: Dictionary, boosted: bool) -> float:
	var stage := source_stage.duplicate(true)
	var captain: Dictionary = stage.squads[0]
	var defender: Dictionary = stage.squads.back()
	captain.merge({"x": 6.5, "y": 13.5, "troops": [], "hold": true, "facing": [1, 0]}, true)
	defender.merge({"x": 7.5, "y": 13.5, "troops": [], "hold": true, "facing": [-1, 0]}, true)
	if not boosted:
		captain.erase("leader_battle_bonuses")
	stage.squads = [captain, defender]
	stage.map = "maps/town_workshop.json"
	stage.extra_gimmicks = []
	var loaded := Loader.load_all(stage)
	loaded.rules["damage_random"] = 0.0
	var sim := _battle_sim(loaded)
	var attacker: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var target: int = sim.squad_leader[sim.stage_squad_ids[1]]
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.want_events = true
	for frame: int in 120:
		sim.step()
		for event: Dictionary in sim.events:
			if event.type == "hit" and event.from == attacker and event.to == target:
				return float(event.dmg)
	return 0.0
