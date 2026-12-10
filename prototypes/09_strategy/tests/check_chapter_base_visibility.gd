# 戦略イベントで倉を隠しても、領有と駐留を失わず再公開できるかを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const WORK := "res://data/strategy/bridge_repair.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	doc.persons[0].base = "depot"
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var before: Dictionary = core.persons.mio.duplicate(true)
	var income: int = core.income_of("ferrymen")
	_check(core.is_road_active("port", "depot") and core.is_base_visible("depot"), "公開中の倉には道がある")
	_check(_effect(core, 'set_base_visible("depot", false)\nif base_is_visible("depot") ~= false then set_base_visible("missing", false) end',
		'return base_is_visible("depot") == false'), "同じLuaと次の条件で倉の非公開を読める")
	_check(not core.is_base_visible("depot") and core.persons.mio == before and core.bases.depot.owner == "ferrymen"
		and core.persons_in("depot").is_empty(), "駐留と領有は残り、公開中の候補からだけ外れる")
	_check(not core.is_road_active("port", "depot") and not core.is_road_active("depot", "port")
		and not core.can_move(["mio"], "port").is_empty() and core.income_of("ferrymen") == income - 10,
		"両方向の道と公開中の収入・移動から外れる")
	_check("非公開" in core.hire_troops("mio", before.troop)
		and "非公開" in core.domestic_check({}, core.persons.mio, "depot", "ferrymen"),
		"非公開の駐留部隊は補充や内政を行えない")
	_check(not _effect(core, 'set_base_visible("port", false)') and core.is_base_visible("port"),
		"最後の公開拠点は隠せない")
	_check(not _effect(core, 'set_base_visible("depot", true)\nset_base_visible("missing", false)')
		and not core.is_base_visible("depot"), "不明なIDを含む自動処理は反映しない")
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(save).is_empty() and not restored.is_base_visible("depot")
		and restored.persons.mio.base == before.base and restored.persons.mio.faction == before.faction
		and int(restored.persons.mio.troops) == int(before.troops) and not restored.is_road_active("port", "depot"),
		"保存再開しても非公開と駐留を保つ")
	_check(_effect(restored, 'set_base_visible("depot", true)', 'return base_is_visible("depot")')
		and restored.is_base_visible("depot") and restored.can_move(["mio"], "port").is_empty(),
		"再公開すると同じ部隊で同じ道を通れる")
	var malformed := save.duplicate(true)
	for site: Dictionary in malformed.bases:
		if site.id == "depot":
			site.chapter_hidden = "yes"
	_check(not restored.from_dict(malformed).is_empty() and restored.is_base_visible("depot"), "壊れた保存値を拒否する")
	var road_core = Strategy.make_core(doc)
	road_core.new_game(937)
	_check(_effect(road_core, 'set_road_open("port", "depot", false)\nset_base_visible("depot", false)')
		and _effect(road_core, 'set_base_visible("depot", true)')
		and not road_core.is_road_active("port", "depot"), "再公開しても別に閉じた道は開かない")
	var unknown: Variant = Flow.evaluate_condition('return base_is_visible("unknown") == nil', {"world": _facts(core)})
	_check(unknown is bool and unknown, "知らないIDはnilで、非公開とは区別する")
	print("章の拠点公開 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _facts(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(), {"year": 1, "month": 5})


func _effect(core, source: String, expected := "return true") -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = _facts.bind(core)
	return flow.start({"id": "test", "name": "倉", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "branch"},
		{"id": "branch", "kind": "branch", "lua": expected, "yes": "ok", "no": "bad"},
		{"id": "ok", "kind": "end", "text": "成功"},
		{"id": "bad", "kind": "end", "text": "失敗"},
	]}) and flow.current().id == "ok"


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
