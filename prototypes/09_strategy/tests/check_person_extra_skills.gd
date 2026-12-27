# #1112 人材に複数の攻撃の技（battle_extra_skills）を持たせ、章の Lua で覚える・忘れる、セーブ、次の出撃、戦闘で使う。
#   戦闘は原作と同じく 1つ目の技 → ほかの技の順に見て、届いて使える最初の技を使う（研究 REF_SIMPLE_BATTLE_ENGINE §5.1）。
#   自作の数値と作品の見本（b04_skill_sample）の技だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_person_extra_skills.gd
extends "res://tests/check_chapter_economy.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const SquadAuthoring := preload("res://scripts/strategy/squad_authoring.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0


func _run() -> void:
	_helpers()
	_chapter_and_save()
	_replace_main()
	if _check_native():
		_battle_new_style()
		_battle_classic()
	print("人材のほかの攻撃の技 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check_native() -> bool:
	var ok := ClassDB.class_has_method("BattleNative", "set_unit_type_skill_alternates")
	_check(ok, "戦闘ライブラリが新方式のほかの技に対応している")
	return ok


func _sample_skills() -> Dictionary:
	return Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json").battle_skills


func _helpers() -> void:
	var skills := _sample_skills()
	_check(Skill.person_extra_skills_problem(["b04_dispel", "b04_volley"], skills, "b04_mark").is_empty(), "検査：攻撃の技の並びは正しい")
	_check(not Skill.person_extra_skills_problem(["b04_mark"], skills, "b04_mark").is_empty(), "検査：1つ目と同じ技は誤り")
	_check(not Skill.person_extra_skills_problem(["b04_dispel", "b04_dispel"], skills).is_empty(), "検査：重なりは誤り")
	_check(not Skill.person_extra_skills_problem(["b04_guard_lesson"], skills).is_empty(), "検査：常に効く技は誤り")
	_check(not Skill.person_extra_skills_problem(["b04_heal"], skills).is_empty() and not Skill.person_extra_skills_problem(["b04_song"], skills).is_empty(),
		"検査：回復・補助の技は誤り")
	_check(not Skill.person_extra_skills_problem(["missing"], skills).is_empty(), "検査：作品に無い技は誤り")
	var eight := []
	for i in 8:
		eight.append("b04_mark")
	_check(not Skill.person_extra_skills_problem(eight, skills).is_empty(), "検査：8件以上は誤り")
	var dropped := []
	var cleaned := Skill.clean_person_extra_skills(["b04_dispel", "missing", "b04_dispel", "b04_heal", "b04_mark"], skills, "b04_mark", dropped)
	_check(cleaned == ["b04_dispel"] and dropped.size() == 4, "読み込み：使えない技・重なり・1つ目と同じ技を捨てる")
	var person := {"id": "x", "battle_skill": "b04_mark"}
	_check(Skill.person_learn_skill(person, "b04_dispel", skills) and person.battle_extra_skills == ["b04_dispel"], "覚える：後ろに足す")
	_check(not Skill.person_learn_skill(person, "b04_dispel", skills) and not Skill.person_learn_skill(person, "b04_mark", skills),
		"覚える：持っている技は足さない")
	_check(not Skill.person_learn_skill(person, "b04_heal", skills), "覚える：回復の技は足さない")
	_check(Skill.person_forget_skill(person, "b04_dispel") and not person.has("battle_extra_skills"), "忘れる：空になれば欄を消す")
	_check(not Skill.person_forget_skill(person, "b04_mark"), "忘れる：1つ目の技は外さない")


func _chapter_and_save() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	doc.battle_skills = _sample_skills()
	var core = Strategy.make_core(doc)
	core.new_game(957)
	var mio: Dictionary = core.persons.mio
	mio.battle_skill = "b04_mark"
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	_check(flow.start({"id": "learn", "name": "弓の稽古", "start": "teach", "nodes": [
		{"id": "teach", "kind": "lua_effect",
			"lua": "learn_person_skill('mio','b04_dispel')\nlearn_person_skill('mio','b04_volley')\nif person_has_skill('mio','b04_volley') then add_person_money('mio', 5) end",
			"next": "check"},
		{"id": "check", "kind": "branch",
			"lua": "return person_has_skill('mio','b04_dispel') and person_has_skill('mio','b04_mark') and not person_has_skill('mio','b04_heal')",
			"yes": "pass", "no": "fail"},
		{"id": "pass", "kind": "end", "text": "覚えた。"}, {"id": "fail", "kind": "end", "text": "覚えられなかった。"}]})
		and flow.current_id == "pass", "章の Lua：覚えた技を同じ Lua と直後の条件の両方で読める")
	_check(mio.get("battle_extra_skills") == ["b04_dispel", "b04_volley"] and mio.battle_skill == "b04_mark",
		"章の Lua：覚えた順にほかの技へ入り、1つ目は変わらない")
	var signature: String = core.state_hash()
	_check(not _event(core, "add_person_money('mio', 1)\nlearn_person_skill('mio','missing')") and core.state_hash() == signature,
		"章の Lua：作品に無い技なら同じ区間の変更も取り消す")
	_check(not _event(core, "learn_person_skill('mio','b04_guard_lesson')") and core.state_hash() == signature,
		"章の Lua：常に効く技は覚えられない")
	_check(not _event(core, "learn_person_skill('absent','b04_dispel')") and core.state_hash() == signature, "章の Lua：他の人材と取り違えない")
	_check(_event(core, "forget_person_skill('mio','b04_dispel')") and mio.get("battle_extra_skills") == ["b04_volley"], "章の Lua：忘れる")
	_check(_event(core, "set_person_combat_form('mio','archer','b04_volley')") and mio.battle_skill == "b04_volley"
		and not mio.has("battle_extra_skills"), "昇格で1つ目にした技は、ほかの技から外れる")
	_check(_event(core, "learn_person_skill('mio','b04_mark')\nlearn_person_skill('mio','b04_dispel')")
		and mio.get("battle_extra_skills") == ["b04_mark", "b04_dispel"], "章の Lua：もう一度覚えさせる")
	var resumed = Strategy.make_core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and resumed.persons.mio.get("battle_extra_skills") == ["b04_mark", "b04_dispel"], "セーブ：開き直してもほかの技が残る")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	for p: Dictionary in saved.persons:
		if p.id == "mio":
			p.battle_extra_skills = ["b04_mark", "gone", "b04_dispel"]
	var cleaned = Strategy.make_core(doc)
	_check(cleaned.from_dict(saved).is_empty() and cleaned.persons.mio.get("battle_extra_skills") == ["b04_mark", "b04_dispel"],
		"セーブ：作品から消えた技は読み込みで外す")
	var stage := Battle.build_stage(resumed, resumed.make_attack(["mio"], "pass"), "attack")
	var rows: Array = stage.squads[0].get("leader_extra_skills", [])
	_check(rows.map(func(row: Dictionary) -> String: return row.id) == ["b04_mark", "b04_dispel"]
		and rows[0].skill == doc.battle_skills.b04_mark, "次の出撃：ほかの技を部隊へ並び順のまま渡す")
	var sample: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json")
	var first: Dictionary = sample.persons[0]
	first.erase("battle_skill")
	first.battle_extra_skills = ["b04_mark", "b04_dispel"]
	_check(String(Authoring.validate(sample)).is_empty(), "作品の検査：攻撃の技を並べた人材は通る")
	first.battle_extra_skills = ["b04_heal"]
	_check(String(Authoring.validate(sample)).contains("回復"), "作品の検査：回復の技をほかの技に入れると誤り")


# #2834 B：章の Lua で1つ目の技を替えると、前の1つ目の技は持っていない扱いになる（同じ Lua の中と、直後の条件の両方）。
func _replace_main() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	doc.battle_skills = _sample_skills()
	var core = Strategy.make_core(doc)
	core.new_game(957)
	var mio: Dictionary = core.persons.mio
	mio.battle_skill = "b04_mark"
	mio.battle_extra_skills = ["b04_dispel"]
	var money := int(mio.get("money", 0))
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	var held := "not person_has_skill('mio','b04_mark') and person_has_skill('mio','b04_volley') and person_has_skill('mio','b04_dispel')"
	_check(flow.start({"id": "promote", "name": "昇格", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect",
			"lua": "set_person_combat_form('mio','archer','b04_volley')\nif %s then add_person_money('mio', 5) end" % held, "next": "check"},
		{"id": "check", "kind": "branch", "lua": "return " + held, "yes": "pass", "no": "fail"},
		{"id": "pass", "kind": "end", "text": "替わった。"}, {"id": "fail", "kind": "end", "text": "前の技が残った。"}]})
		and flow.current_id == "pass", "主技の置き換え：直後の条件で前の1つ目の技を持っていない（%s）" % flow.current_id)
	_check(int(mio.get("money", 0)) == money + 5, "主技の置き換え：同じ Lua の中でも前の1つ目の技を持っていない")
	_check(_scene(core, "set_person_combat_form('mio','archer','')\nif not person_has_skill('mio','b04_volley') then add_person_money('mio', 1) end")
		and int(mio.get("money", 0)) == money + 6, "主技を空にすると、前の1つ目の技を持っていない")
	# 前の1つ目の技を覚えさせてから替えると、本体ではほかの技に残る。表もそれに合わせる（同じ Lua と、区間を分けた場合）。
	mio.battle_skill = "b04_mark"
	mio.erase("battle_extra_skills")
	# 試験用の _event は場面の状態を渡さない（表が空になる）ので、状態を渡す流れで確かめる。
	var flow1 := Flow.new()
	flow1.apply_world_changes = core.apply_world_changes
	flow1.world_state = func(): return _facts(core)
	_check(flow1.start({"id": "keep1", "name": "残して昇格", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": "learn_person_skill('mio','b04_mark')\nset_person_combat_form('mio','archer','b04_volley')\nif person_has_skill('mio','b04_mark') then add_person_money('mio', 1) end", "next": "end"},
		{"id": "end", "kind": "end", "text": "残った。"}]})
		and int(mio.get("money", 0)) == money + 7 and "b04_mark" in mio.get("battle_extra_skills", []),
		"前の1つ目の技を覚えさせてから替えると、同じ Lua の中でも持っている（%d %s）" % [int(mio.get("money", 0)) - money, str(mio.get("battle_extra_skills"))])
	mio.battle_skill = "b04_mark"
	mio.erase("battle_extra_skills")
	var flow2 := Flow.new()
	flow2.apply_world_changes = core.apply_world_changes
	flow2.world_state = func(): return _facts(core)
	_check(flow2.start({"id": "keep", "name": "残して昇格", "start": "learn", "nodes": [
		{"id": "learn", "kind": "lua_effect", "lua": "learn_person_skill('mio','b04_mark')", "next": "change"},
		{"id": "change", "kind": "lua_effect", "lua": "set_person_combat_form('mio','archer','b04_volley')", "next": "check"},
		{"id": "check", "kind": "branch", "lua": "return person_has_skill('mio','b04_mark')", "yes": "pass", "no": "fail"},
		{"id": "pass", "kind": "end", "text": "残った。"}, {"id": "fail", "kind": "end", "text": "消えた。"}]})
		and flow2.current_id == "pass" and "b04_mark" in mio.get("battle_extra_skills", []),
		"区間を分けて覚えさせてから替えても、直後の条件で持っている（%s）" % flow2.current_id)


# 場面の状態（person_has_skill が読む表）を渡して、Lua を1区間だけ流す。
func _scene(core, source: String) -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	return flow.start({"id": "one", "name": "1区間", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"}, {"id": "end", "kind": "end", "text": "終わり。"}]})


func _facts(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(), {}, core.factions)


func _units() -> Dictionary:
	var units: Dictionary = Loader.load_all().units.duplicate(true)
	units["px_caster"] = units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["px_foe"] = units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	return units


# 人材 person の部隊（SquadAuthoring.apply_person を通す）と、4.5 マス先の動かない的で戦う。
func _make(person: Dictionary, skills: Dictionary) -> Sim:
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squad := {"team": 0, "leader": "px_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": []}
	SquadAuthoring.apply_person(squad, person, skills, {}, {})
	var squads := [squad, {"team": 1, "leader": "px_foe", "x": 10, "y": 12, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["px_a", "px_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, _units(), rules, 11, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 撃ち手の当てた回数。
func _hits(sim: Sim, ticks: int) -> int:
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var count := 0
	for i in ticks:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == EV_HIT and int(ev[k + 1]) == caster:
				count += 1
	return count


func _battle_new_style() -> void:
	var stab := Skill.spear("短い突き")
	stab.reach = 1.0
	var arrow := Skill.homing_shot("遠矢")
	var skills := {"px_stab": stab, "px_arrow": arrow}
	var alone := _hits(_make({"battle_skill": "px_stab"}, skills), 180)
	_check(alone == 0, "新方式：1つ目の技だけでは届かないので当たらない")
	var sim := _make({"battle_skill": "px_stab", "battle_extra_skills": ["px_arrow"]}, skills)
	var both := _hits(sim, 180)
	_check(both >= 1, "新方式：届かない1つ目の代わりに、ほかの技で当てる（%d 回）" % both)
	_check(sim.target_warnings.is_empty(), "新方式：警告は出ない")
	var default_attack := _hits(_make({"battle_extra_skills": ["px_arrow"]}, skills), 180)
	_check(default_attack >= 1, "新方式：1つ目が兵種の既定の攻撃でも、ほかの技を使う（%d 回）" % default_attack)


func _battle_classic() -> void:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600}
	var far_only := {"name": "遠くだけ", "kind": "classic", "entry": "p", "parts": {"p": part.merged({"range_min": 5000}, true)}}
	var near := {"name": "近く", "kind": "classic", "entry": "p", "parts": {"p": part.duplicate()}}
	var skills := {"px_far": far_only, "px_near": near, "px_arrow": Skill.homing_shot("遠矢")}
	_check(_hits(_make({"battle_skill": "px_far"}, skills), 180) == 0, "原作式：1つ目の技が使えない距離なら当たらない")
	var sim := _make({"battle_skill": "px_far", "battle_extra_skills": ["px_arrow", "px_near"]}, skills)
	var got := _hits(sim, 180)
	_check(got >= 1, "原作式：ほかの技（原作式）で当てる（%d 回）" % got)
	_check(sim.target_warnings.any(func(w: String) -> bool: return w.contains("遠矢")), "原作式：方式の違う技は使わずに警告する")
