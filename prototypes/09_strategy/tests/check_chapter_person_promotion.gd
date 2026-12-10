# 章の昇格を条件・戦略セーブ・次の部隊へ渡す。
extends "res://tests/check_chapter_economy.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const SKILL := "b04_mark"


func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	var example: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json")
	doc.battle_skills = example.battle_skills
	doc.unit_defs = {"lighthouse_guard": Loader.load_json("res://data/units.json").archer.merged({"name": "灯台守"}, true)}
	var core = Strategy.make_core(doc)
	core.new_game(957)
	var person: Dictionary = core.persons.mio
	person.money = 40
	var before: Dictionary = person.duplicate(true)
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	_check(flow.start({"id":"promotion", "name":"灯台の任命", "start":"award", "nodes":[
		{"id":"award", "kind":"lua_effect", "lua":"set_person_combat_form('mio','lighthouse_guard','b04_mark')\nif person_unit('mio') == 'lighthouse_guard' and person_battle_skill('mio') == 'b04_mark' then add_person_money('mio', 10) end", "next":"check"},
		{"id":"check", "kind":"branch", "lua":"return person_unit('mio') == 'lighthouse_guard' and person_battle_skill('mio') == 'b04_mark' and person_money('mio') == 50", "yes":"pass", "no":"fail"},
		{"id":"pass","kind":"end","text":"灯台守に就任した。"},{"id":"fail","kind":"end","text":"任命は保留された。"}]})
		and flow.current_id == "pass", "同じLuaと直後の条件の両方で昇格後の状態を参照する")
	_check(person.get("leader") == "lighthouse_guard" and person.get("battle_skill") == SKILL and person.get("money") == 50,
		"同じ本人に作品の兵種・技と任命時の報酬を反映")
	var unchanged := person.duplicate(true)
	unchanged.merge({"leader": before.leader, "money": before.money}, true)
	unchanged.erase("battle_skill")
	_check(unchanged == before, "所属・配下・経験・位置など本人の別の項目は引き継ぐ")
	var example_facts := {"world": _facts(core)}
	var missing: Variant = Flow.evaluate_condition("return person_battle_skill('absent') == nil", example_facts)
	_check(missing is bool and missing, "存在しない人材の技はnil")
	var signature: String = core.state_hash()
	_check(not _event(core, "add_person_money('mio', 1)\nset_person_combat_form('mio','missing','b04_mark')")
		and core.state_hash() == signature, "存在しない兵種なら報酬も取り消す")
	_check(not _event(core, "set_person_combat_form('mio','archer')\nset_person_combat_form('mio','archer','missing')")
		and core.state_hash() == signature, "存在しない技なら同じ区間の先の昇格も取り消す")
	_check(not _event(core, "set_person_combat_form('missing','archer')") and core.state_hash() == signature,
		"他の人材と取り違えない")
	var resumed = Strategy.make_core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty(), "昇格後の戦略セーブを開く")
	var attack: Dictionary = resumed.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(resumed, attack, "attack")
	_check(stage.squads[0].leader == "lighthouse_guard" and stage.squads[0].leader_skill == doc.battle_skills[SKILL],
		"通常出撃に作品の兵種と戦闘技を渡す")
	_check(_event(resumed, "set_person_combat_form('mio','knight')") and resumed.persons.mio.leader == "knight" and resumed.persons.mio.get("battle_skill") == SKILL,
		"技を省略した昇格では今の技を維持する")
	_check(_event(resumed, "set_person_combat_form('mio','archer','')") and not resumed.persons.mio.has("battle_skill"),
		"空文字列なら個人の技を外して兵種の既定へ戻す")
	print("章の昇格と次の出撃 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _facts(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(), {}, core.factions)
