# 章でレベルを変え、補充枠・兵数・経験値と通常の保存再開を確かめる。
extends "res://tests/check_chapter_person_promotion.gd"

const Author := preload("res://scripts/strategy/scenario_authoring.gd")


func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	var core = Strategy.make_core(doc)
	core.new_game(963)
	var person: Dictionary = core.persons.mio
	person.exp = 2
	var base_cap: int = core.max_troops(person)
	var limit_at_start: Variant = Flow.evaluate_condition(
		"return person_level('mio') == 1 and person_level('unknown') == nil", {"world": _facts(core)})
	_check(limit_at_start is bool and limit_at_start, "既存作品の現在レベルと存在しない人材を読み分ける")
	var chapter := Flow.new()
	chapter.apply_world_changes = core.apply_world_changes
	chapter.world_state = func(): return _facts(core)
	_check(chapter.start({"id": "training", "name": "渡し守の指揮訓練", "start": "train", "nodes": [
		{"id": "train", "kind": "lua_effect", "lua": "set_person_level('mio', 3)\nset_person_level('mio', person_level('mio') + 1)", "next": "judge"},
		{"id": "judge", "kind": "branch", "lua": "return person_level('mio') == 4", "yes": "go", "no": "wait"},
		{"id": "go", "kind": "end", "text": "部隊を率いて出撃できる。"}, {"id": "wait", "kind": "end", "text": "訓練は続く。"}]})
		and chapter.current_id == "go" and person.level == 4 and person.exp == 2
		and core.max_troops(person) > base_cap, "章で訓練を反映し、条件・配下の定員を更新して経験値は保つ")
	var stage := Battle.build_stage(core, core.make_attack(["mio"], "pass"), "attack")
	_check(stage.squads[0].get("leader_level") == 4, "通常出撃の編成へ本人の現在レベルを渡す")
	var faction: Dictionary = core.faction(person.faction)
	faction.money = 1000
	_check(core.hire_troops("mio", person.troop).is_empty() and person.troops == core.max_troops(person),
		"訓練後の定員まで通常の補充で兵を増やせる")
	var expanded: int = person.troops
	_check(_event(core, "set_person_level('mio', 1)") and person.level == 1 and person.troops == expanded
		and not core.hire_troops("mio", person.troop).is_empty() and person.troops == expanded,
		"レベルが下がっても兵は残り、定員を超えている間は追加できない")
	var signature: String = core.state_hash()
	_check(not _event(core, "set_person_level('mio', 2)\nset_person_level('unknown', 3)")
		and not _event(core, "set_person_level('mio', 0)") and not _event(core, "set_person_level('mio', 1000)")
		and not _event(core, "set_person_level('mio', 1.5)") and signature == core.state_hash(),
		"不正な人材と範囲・小数を拒否し、同じ章の変更を取り消す")
	var denied: Variant = Flow.evaluate_condition("set_person_level('mio', 2)\nreturn true", {"world": _facts(core)})
	_check(denied is String, "条件用Luaはレベルを変更できない")
	var reopened = Strategy.make_core(doc)
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(save).is_empty() and reopened.persons.mio.level == 1 \
		and reopened.persons.mio.exp == 2 and reopened.persons.mio.troops == expanded,
		"戦略セーブを再開しても経験値・定員を超えた兵数・レベルをそのまま保つ")
	var invalid_save := save.duplicate(true)
	invalid_save.persons[0].level = 0
	_check("レベル" in reopened.from_dict(invalid_save) and reopened.persons.mio.level == 1,
		"無効な保存を拒否し、現在の進行を維持する")
	invalid_save.persons[0].level = 1.0e100
	_check("レベル" in reopened.from_dict(invalid_save) and reopened.persons.mio.level == 1,
		"整数に変換できない保存値を拒否し、現在の進行を維持する")
	var old_high_level := save.duplicate(true)
	old_high_level.persons[0].level = 1001
	_check(reopened.from_dict(old_high_level).is_empty() and reopened.persons[old_high_level.persons[0].id].level == 1001,
		"普通の成長で作者入力の上限を超えた旧セーブも開ける")
	var bad_doc := doc.duplicate(true)
	bad_doc.persons[0].level = 1.5
	_check("レベル" in Author.validate(bad_doc), "作者の作品からも端数の初期レベルを検出する")
	print("章の人材レベル 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
