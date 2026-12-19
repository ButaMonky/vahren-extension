extends "res://tests/check_classic_missile.gd"
const Share := preload("res://scripts/classic_share.gd")

func _initialize() -> void:
	data = {
		"units": Loader.load_json("res://data/units.json"),
		"rules": Loader.load_json("res://data/rules.json"),
		"terrains": Loader.load_json("res://data/terrains.json"),
		"move_types": Loader.load_json("res://data/move_types.json"),
		"objects": {},
	}
	if not ClassDB.class_has_method("BattleNative", "supports_classic_skill"):
		print("missing exact DLL")
		quit(2)
		return
	for key: Variant in [null, -500, 0, 17, 1.5]:
		var draft := arrow()
		if key != null:
			draft["sortkey"] = key
		var s: Dictionary = JSON.parse_string(JSON.stringify(draft))
		var graph := Classic.resolve(s, "cm_key", {"cm_key": s})
		var a := _battle(s, graph)
		var b := unit_side(s)
		var a_shots := count(a)
		var b_shots := count(b)
		print(key, " valid=", Skill.valid(s), " leader=", a.classic_enabled, "/", a_shots, " unit=", b.classic_enabled, "/", b_shots)
		_check(Skill.valid(s) and a.classic_enabled and b.classic_enabled and a_shots > 0 and a_shots == b_shots, str(key))
	for bad: Variant in ["17", true, [], {}, INF, NAN]:
		var s := arrow()
		s["sortkey"] = bad
		_check(not Skill.valid(s), "invalid sortkey")
	var unknown := arrow()
	unknown["unknown"] = 17
	_check(not Skill.valid(unknown), "unknown field")
	share_and_more()
	print("pass=",passed," fail=",failed)
	quit(1 if failed else 0)

func count(s: Sim) -> int:
	var n := 0
	for i in 100:
		s.step()
		n += int(not s.native.get_classic_shots().is_empty())
	return n

func unit_side(skill: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28,24),data.terrains,data.rules,data.objects)
	var u := _types()
	u.cm_archer["classic_skills"] = ["cm_key"]
	var stage := {
		"_owners": ["cm_a","cm_b"], "_attack_team": 0, "_battle_transform_skills": {"cm_key":skill}, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"squads": [{"team":0,"leader":"cm_archer","x":6,"y":8,"facing":[1,0],"hold":true,"troops":[]},
			{"team":1,"leader":"cm_dummy","x":11,"y":8,"facing":[-1,0],"hold":true,"troops":[]}],
	}
	var s := Sim.new()
	s.setup(map,stage,u,data.rules,43,[],{},data.move_types)
	s.set_auto(0,false)
	s.set_auto(1,false)
	return s


func share_and_more() -> void:
	var defs := {}
	for row: Array in [["base", 0], ["equal2", 0], ["first", -10], ["equal3", 0]]:
		var skill := arrow()
		skill["sortkey"] = row[1]
		defs[row[0]] = JSON.parse_string(JSON.stringify(skill))
	var leader := {}
	_check(Share._add_to_leader(leader, ["base"], [["equal2", 1], ["first", 1], ["equal3", 1]], defs), "skill sharing")
	var ids: Array = [leader.leader_skill_id]
	for row: Dictionary in leader.leader_classic_more:
		ids.append(row.id)
	_check(ids == ["first", "base", "equal2", "equal3"], "sort and stable ties")
	_check(defs.first.sortkey == -10 and defs.equal2.sortkey == 0, "sharing retains source sortkeys")
	var sim := Sim.new()
	sim.native = ClassDB.instantiate("BattleNative")
	var row := {"skill":defs.equal2, "classic":Classic.resolve(defs.equal2, "equal2", defs)}
	_check(sim._classic_more({"leader_classic_more":[row]}, true, {}, {}).size()==1, "direct secondary skill")
	_check(sim._classic_more(leader, true, {}, {}).size()==3, "shared secondary skills")
