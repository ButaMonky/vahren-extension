extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	var source: Script = load("res://scripts/strategy/scenario_authoring.gd")
	if source == null:
		print("NG: scenario authoring is unavailable")
		quit(1)
		return
	var doc = source.new()
	_check(doc.open("res://data/strategy/scenario.json") == OK, "existing scenario opens")
	var original: Dictionary = doc.data.duplicate(true)
	_check(doc.move_base("b01", Vector2(350, 256)), "existing base moves")
	_check(doc.get_base("b01").x == 350 and original.bases[0].x == 300, "move changes draft only")
	var id: String = doc.add_base("City Gate", Vector2(480, 305), "town", "blue")
	_check(not id.is_empty() and doc.get_base(id).name == "City Gate", "base has a stable ID")
	_check(doc.set_road("b01", id, true), "two bases connect by road")
	_check(not doc.set_road(id, "b01", true), "the reverse is the same road")
	_check(doc.set_retreat(id, "b01", true), "retreat is directional")
	_check(doc.set_retreat("b01", id, true), "opposite retreat can be authored separately")
	_check(not doc.remove_base("b01"), "capital and garrison cannot be left dangling")
	var path := "user://strategy_authoring_%s.json" % Time.get_ticks_usec()
	_check(doc.save(path) == OK, "edited draft saves")
	var reopened = source.new()
	_check(reopened.open(path) == OK, "saved draft opens")
	_check(reopened.get_base(id).x == 480 and ["b01", id] in reopened.data.roads
		and [id, "b01"] in reopened.data.retreat_routes, "base, road, and retreat round-trip")
	var core = preload("res://scripts/strategy/strategy_data.gd").make_core()
	core.scenario = reopened.data
	core.new_game(510)
	var defender := {"faction": "blue", "level": 1, "base": "b01"}
	core._retreat(defender, "b01")
	_check(defender.base == id, "strategy battle retreat uses the authored direction first")
	core.bases[id].owner = "red"
	core._retreat(defender, "b01")
	_check(defender.base != id, "retreat will not put a survivor in an enemy base")
	_check(reopened.remove_base(id) and reopened.data.roads == original.roads
		and reopened.data.retreat_routes.is_empty(), "removal clears only related paths")
	_check(reopened.data.factions == original.factions and reopened.data.persons == original.persons,
		"scenario's original factions and personnel are preserved")
	DirAccess.remove_absolute(path)
	print("戦略の作業文書　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
