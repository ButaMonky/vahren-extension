# 章Luaで人材の戦功と信用を別々に記録する。
extends "res://tests/check_chapter_person_rewards.gd"

func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc.persons[0].merits = 3
	doc.persons[0].trust = 4
	var core = Strategy.make_core(doc)
	core.new_game(690)
	var id: String = doc.persons[0].id
	var other_id: String = doc.persons[1].id
	var person: Dictionary = core.persons[id]
	var initial := "return person_merits('%s') == 3 and person_trust('%s') == 4 and person_merits('%s') == 0 and person_trust('missing') == nil" % [id,id,other_id]
	var initial_result: Variant = Flow.evaluate_condition(initial, {"world": _facts(core)})
	_check(initial_result is bool and initial_result, "初期値・旧作品の0・存在しない人材を読み分ける")
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	var award := "add_person_merits('%s', 7); if person_merits('%s') == 10 then add_person_trust('%s', 2) end" % [id,id,id]
	_check(flow.start({"id": "report", "name": "渡し場の報告", "start": "award", "nodes": [
		{"id": "award", "kind": "lua_effect", "lua": award, "next": "judge"},
		{"id": "judge", "kind": "branch", "lua": "return person_merits('%s') == 10 and person_trust('%s') == 6" % [id,id], "yes": "command", "no": "wait"},
		{"id": "command", "kind": "end", "text": "渡し場の指揮を任された。"},
		{"id": "wait", "kind": "end", "text": "次の報告を待つ。"}]})
		and flow.current_id == "command" and person.get("merits") == 10 and person.get("trust") == 6,
		"同じ効果と続く条件で更新を読み、分岐を確定する")
	_check(_event(core, "add_person_merits('%s', -20); add_person_trust('%s', -1)" % [id,id])
		and person.get("merits") == 0 and person.get("trust") == 5, "負の加算は0で止まり、戦功と信用は独立する")
	var signature: String = core.state_hash()
	_check(not _event(core, "add_person_merits('%s', 1); add_person_trust('missing', 1)" % id)
		and core.state_hash() == signature, "存在しない人材への更新で他の変更も取り消す")
	_check(not _event(core, "add_person_trust('%s', 0.25)" % id)
		and not _event(core, "add_person_merits('%s', 1000000001)" % id)
		and core.state_hash() == signature, "小数と上限を超える更新を拒否する")
	_check(Flow.evaluate_condition("add_person_trust('%s', 1); return true" % id, {"world": _facts(core)}) is String, "条件から信用を変更できない")
	var reopened = Strategy.make_core(doc)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(saved).is_empty() and reopened.persons[id].get("merits") == 0
		and reopened.persons[id].get("trust") == 5 and not reopened.persons[other_id].has("merits"), "保存再開と未設定のままの旧人材")
	var broken := saved.duplicate(true)
	broken.persons[0].trust = -1
	_check("信用" in reopened.from_dict(broken) and reopened.state_hash() == signature, "無効な保存を拒否し現在の進行を維持する")
	doc.persons[0].merits = "3"
	_check("戦功" in Author.validate(doc), "無効な初期値を作品の検査で指摘する")
	print("章の人材戦功・信用 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
