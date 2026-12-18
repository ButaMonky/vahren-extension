# §39.4。横向きの静止光線が軸上の敵に届き、元の縦長矩形にいた敵には当たらないこと。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Effects := preload("res://scripts/effect_data.gd")


func _initialize() -> void:
	var data := Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	var base: Dictionary = units.soldier.merged({"hp": 10000, "move": 0, "speed": 100, "hprec": 0}, true)
	units["caster"] = base
	units["target"] = base.merged({"attack": 0}, true)
	var part := {"func": "missile", "w": 8, "h": 320, "range": 320, "speed": 0, "time": 5,
		"center": "end", "homing": true, "d360": true, "bom": true, "str": {"type": "fix", "pct": 50}}
	var skill := {"kind": "classic", "name": "光線", "entry": "p", "parts": {"p": part}}
	var squads := [{"leader": "caster", "team": 0, "hold": true, "x": 6, "y": 8, "troops": [], "facing": [1,0],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "beam", {"beam": skill})}]
	# 近い標的を狙い、その奥の敵にも届く。横に外れた敵と射程外の敵には届かない。
	for p in [Vector2i(9,8), Vector2i(14,8), Vector2i(11,12), Vector2i(19,8)]:
		squads.append({"leader": "target", "team": 1, "hold": true, "x": p.x, "y": p.y,
				"troops": [], "facing": [-1,0]})
	var vt := {"damage_min": 1.0, "damage_max": 1.0, "damage_min2": 1.0, "damage_max2": 1.0, "army_retreat": false}
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "combat": "vt", "vt": vt, "squads": squads}
	var board := Map.new()
	board.setup(Map.blank_dict(24,20), data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	var rules: Dictionary = data.rules.merged({"combat":"vt", "vt":vt}, true)
	sim.setup(board, stage, units, rules, 51, [], Effects.effects_v2(data.effects), data.move_types)
	for tick in 200:
		sim.step()
		if sim.hp[1] < 10000 or sim.hp[3] < 10000:
			break
	var hits := []
	for i in 5:
		hits.append(roundi(10000 - sim.hp[i]))
	print("check_classic_beam: 術者・手前・奥・横・射程外の被害 ", hits)
	quit(0 if hits == [0, 50, 50, 0, 0] else 1)
