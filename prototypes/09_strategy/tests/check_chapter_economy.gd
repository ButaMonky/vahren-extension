# 章で決めた資金・雇用条件を保存し、通常の補充で使うことを確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
var passed := 0
var failed := 0


# オートロードが用意されてから試験を始める。
func _initialize() -> void:
	_run.call_deferred()


# 資金の変更、雇用の許可、失敗した補充と保存をまとめて確かめる。
func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var soldier: Dictionary = Loader.load_json("res://data/units.json").soldier
	doc.unit_defs = {"harbor_watch": soldier.merged({"name": "港の番兵"}, true)}
	var core = Strategy.make_core(doc)
	core.new_game(690)
	var person: Dictionary = core.persons.p01
	var fid: String = person.faction
	var group: Dictionary = core.faction(fid)
	var old_type: String = person.troop
	var old_count: int = person.troops
	group.money = 0
	if not "archery" in person.skills:
		person.skills.append("archery")
	_check(old_count > 0 and old_type != "archer" and core.can_hire_type(person, "archer").is_empty(),
		"兵種の切り替えは資金不足以外の条件を満たす")
	var failed_hire: String = core.hire_troops("p01", "archer")
	_check("お金が足りません" in failed_hire and person.troop == old_type and person.troops == old_count,
		"資金不足で兵種変更に失敗しても既存の兵は残る")
	var effect := "set_faction_money('%s', 170)\nadd_faction_money('%s', -20)\nset_faction_hire_rule('%s','harbor_watch','allow')\nset_faction_hire_rule('%s','soldier','block')" % [fid,fid,fid,fid]
	_check(_event(core, effect) and group.money == 150, "章のLuaから資金を設定して減額する")
	_check(core.can_hire_type(person, "harbor_watch").is_empty() and not core.can_hire_type(person, "soldier").is_empty(),
		"作品の兵種を許可し、指定した既存兵種の補充を止める")
	var world := Flow.world_facts([], [], {}, core.factions)
	_check(Flow.evaluate_condition("return faction_money('%s') == 150 and faction_hire_rule('%s','soldier') == 'block'" % [fid, fid], {"world": world}) == true,
		"章の条件から残高と雇用の指定を読める")
	_check(Flow.evaluate_condition("set_faction_money('%s', 0)\nreturn true" % fid, {"world": world}) is String,
		"読み取り専用の条件Luaから資金を変更できない")
	var signature: String = core.state_hash()
	_check(not _event(core, "add_faction_money('%s', -151)\nset_faction_hire_rule('%s','soldier','standard')" % [fid,fid])
		and core.state_hash() == signature, "資金不足を起こす変更は雇用の指定も含めて取り消す")
	_check(not _event(core, "add_faction_money('%s', 1)\nset_faction_hire_rule('%s','griffin','allow')" % [fid,fid])
		and core.state_hash() == signature, "内政専用の兵種を通常雇用へ追加しない")
	var resumed = Strategy.make_core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and resumed.faction(fid).money == 150 and resumed.can_hire_type(resumed.persons.p01, "harbor_watch").is_empty(),
		"通常の保存を開き直しても資金と許可が残る")
	_check(resumed.hire_troops("p01", "harbor_watch").is_empty() and resumed.persons.p01.troop == "harbor_watch"
		and resumed.faction(fid).money == 150 - resumed.persons.p01.troops * resumed.troop_cost("harbor_watch"),
		"通常補充の成功で新しい部隊と支払いを確定する")
	_check(_event(core, "set_faction_hire_rule('%s','soldier','standard')" % fid)
		and core.can_hire_type(person, "soldier").is_empty(),
		"標準へ戻すと兵種本来の雇用条件が復帰する")
	print("章の資金と雇用 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 実際の章処理を使い、個別コマンドの途中失敗も確認する。
func _event(core, source: String) -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	return flow.start({"id": "supply", "name": "港の補給", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "支援が届いた。"},
	]})


# 成功と失敗を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
