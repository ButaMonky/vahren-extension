# 章の報酬と支払いを人材に記録し、分岐・保存・勢力資金との独立を確認する。
extends "res://tests/check_chapter_economy.gd"

const Author := preload("res://scripts/strategy/scenario_authoring.gd")

func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc.persons[0].money = 20
	var core = Strategy.make_core(doc)
	core.new_game(690)
	var person: Dictionary = core.persons[doc.persons[0].id]
	var id: String = person.id
	var fid: String = person.faction
	var balance: int = core.faction(fid).money
	var initial: Variant = Flow.evaluate_condition("return person_money('%s') == 20 and person_money('missing') == nil" % id, {"world": _facts(core)})
	_check(initial is bool and initial,
		"初期所持金と存在しない人材の違いを読み分ける")
	_check(_event(core, "set_person_money('%s', 50)\nadd_person_money('%s', 30)\nadd_person_money('%s', -25)" % [id,id,id])
		and person.money == 55 and core.faction(fid).money == balance, "報酬と支払いは本人だけに反映する")
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return _facts(core)
	_check(flow.start({"id": "pay", "name": "護衛の報酬", "start": "reward", "nodes": [
		{"id": "reward", "kind": "lua_effect", "lua": "add_person_money('%s', 70)" % id, "next": "check"},
		{"id": "check", "kind": "branch", "lua": "return person_money('%s') == 125" % id, "yes": "go", "no": "stop"},
		{"id": "go", "kind": "end", "text": "遠征へ向かった。"}, {"id": "stop", "kind": "end", "text": "次の依頼を待つ。"}]})
		and flow.current_id == "go" and person.money == 125, "続くLua条件は同じ章の報酬を反映して分岐する")
	var signature: String = core.state_hash()
	_check(not _event(core, "add_faction_money('%s', 10)\nadd_person_money('%s', -126)" % [fid,id])
		and core.state_hash() == signature, "残高不足では勢力資金を含めて処理の全体を取り消す")
	_check(not _event(core, "add_person_money('%s', 1)\nset_person_money('missing', 12)" % id)
		and core.state_hash() == signature, "存在しない人材への支払いは先の報酬も取り消す")
	_check(not _event(core, "set_person_money('%s', 1.5)" % id)
		and not _event(core, "set_person_money('%s', 1000000001)" % id), "小数と上限を超える残高を拒否する")
	var reopened = Strategy.make_core(doc)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(saved).is_empty() and reopened.persons[id].money == 125
		and reopened.faction(fid).money == balance, "通常の保存を開き直すと個人と勢力の残高が別々に戻る")
	var damaged := saved.duplicate(true)
	damaged.persons[0].money = -1
	var before_bad_load: String = reopened.state_hash()
	_check("所持金" in reopened.from_dict(damaged) and reopened.state_hash() == before_bad_load,
		"壊れた保存に含まれる負の所持金を拒否して現在の戦略を維持する")
	var invalid := doc.duplicate(true)
	invalid.persons[0].money = "20"
	_check("所持金" in Author.validate(invalid), "作品の検査で文字になった初期所持金を示す")
	_check(Flow.evaluate_condition("set_person_money('%s', 7)\nreturn true" % id, {"world": _facts(core)}) is String,
		"読み取り専用の条件から支払えない")
	var with_no_wallet: Variant = Flow.evaluate_condition("return person_money('%s') == 0" % doc.persons[1].id, {"world": _facts(core)})
	_check(with_no_wallet is bool and with_no_wallet and not core.persons[doc.persons[1].id].has("money"),
		"旧作品の人材は所持金0として扱い、それだけで保存の項目は増えない")
	var balance_lua := "add_person_money('%s', -125)\nif person_money('%s') == 0 then add_person_money('%s', 7) end" % [id,id,id]
	var published := Flow.new()
	published.apply_world_changes = core.apply_world_changes
	published.world_state = func(): return _facts(core)
	_check(published.start({"id": "spend", "name": "清算", "start": "payment", "nodes": [
		{"id": "payment", "kind": "lua_effect", "lua": balance_lua, "next": "end"},
		{"id": "end", "kind": "end", "text": "清算が済んだ。"}]}) and person.money == 7,
		"同じLua変更内でも先に引いた金額を読める")
	print("人材の所持金と章の報酬 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))

func _facts(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(), {}, core.factions)
