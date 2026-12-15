# #2306 本人に付く演出だけを出生直後から表示する。本人が消えたら子の寿命も待たない。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var failed := 0


func _initialize() -> void:
	var data := Loader.load_all()
	_run(data, {}, true)
	_run(data, {"time": 100}, false)
	_run(data, {"attack_us": 1}, false)
	_run(data, {"str": {"type": "fix", "pct": 2}}, false)
	print("check_issue_2306_light: %d failed" % failed)
	quit(1 if failed else 0)


func _run(data: Dictionary, change: Dictionary, active: bool) -> void:
	var map := Map.new()
	map.setup(Map.blank_dict(40, 20), data.terrains, data.rules, data.objects)
	var root := {"func": "missile", "w": 100, "h": 100, "time": 1000000, "special": true,
		"hard": 60, "attack_us": 7, "homing": true, "next": ["ring"], "check": 9999}.merged(change, true)
	var glow := {"func": "missile", "w": 47, "h": 47, "time": 60, "homing": true, "damage": -3}
	var skill := {"name": "常時演出", "kind": "classic", "entry": "emit", "parts": {"emit": root, "ring": glow}}
	var skills := {"light": skill}
	var unit := {"name": "試験用", "hp": 100000, "attack": 0, "defense": 0, "speed": 100,
		"move": 0.0, "range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": data.units.soldier.chip}
	var squads := [
		{"team": 0, "leader": "body", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "light", skills)},
		{"team": 0, "leader": "body", "x": 6, "y": 15, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "body", "x": 30, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["light_a", "light_b"], "_attack_team": 0, "squads": squads,
		"combat": "vt", "vt": {"frames_per_sec": 25}, "_battle_transform_skills": skills}
	var sim := Sim.new()
	sim.setup(map, stage, {"body": unit}, data.rules, 2306, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var owner: int = sim.squad_leader[sim.stage_squad_ids[0]]
	for tick in 280:
		if tick == 260:
			sim.native.adjust_unit_hp(owner, -1000000)
		sim.step()
		if tick < 3 or (tick >= 260 and tick < 264):
			continue
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var lights := 0
		var parents := 0
		for j in range(0, shots.size(), 8):
			if int(shots[j + 7]) == owner:
				lights += int(shots[j + 5] == 47)
				parents += int(shots[j + 5] == 100)
		var expected := int(active and tick < 260)
		if lights != expected or parents != expected or sim.winner >= 0:
			failed += 1
			print("演出の数が不一致 ", [change, tick, expected, parents, lights, sim.winner])
			return

