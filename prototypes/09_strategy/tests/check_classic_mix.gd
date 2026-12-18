# 研究 §9.1。自作の範囲技で混合威力、味方への命中、幻覚、術者の除外を同時に検査。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Effects := preload("res://scripts/effect_data.gd")
const Stats := preload("res://scripts/unit_stats.gd")

var data: Dictionary
var failed := 0


func _initialize() -> void:
	data = Loader.load_all()
	# 攻撃100、魔力200、技術500。物防9、魔抵抗4。負の比率は欄の省略を試す。
	_case("magic_dext", 0, 12, 116)
	_case("magic_dext", -1, 12, 80)
	_case("magic_dext", 200, 12, 44)
	_case("attack_dext", 0, 5, 41)
	_case("attack_magic", 50, 100, 344)
	print("check_classic_mix: 5件中、失敗 %d" % failed)
	quit(1 if failed else 0)


func _case(kind: String, ratio: int, pct: int, expected: int) -> void:
	var units: Dictionary = data.units.duplicate(true)
	var base: Dictionary = units.soldier.merged({"hp": 10000, "move": 0, "speed": 100,
		"attack": 100, "defense": 9, "magdef": 4, "magic": 200, "magic_max": 180, "dext": 500, "hprec": 0}, true)
	units["caster"] = base
	units["target"] = base.merged({"attack": 0, "dext": 1, "consti": {"illusion": 0}}, true)
	var part := {"func": "missile", "w": 512, "h": 512, "range": 256, "speed": 0, "time": 5,
		"attack_us": 2, "bom": true, "add": "ill", "str": {"type": kind, "pct": pct},
		"vt_chain": true, "next3": ["buff"]}
	if ratio >= 0:
		part.str_ratio = ratio
	# 0x54DF61。攻撃に当たった敵と味方だけが、そのコマに1回ずつ魔力を得る。
	var buff := {"func": "heal", "movetype": "drop", "height": 0, "speed": 5,
		"attr": "magic", "str": {"type": "fix", "pct": 10}}
	var skill := {"kind": "classic", "name": "混合", "entry": "p", "parts": {"p": part, "buff": buff}}
	var squads := [{"leader": "caster", "team": 0, "hold": true, "x": 6, "y": 8, "troops": [], "facing": [1,0],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "mix", {"mix": skill})},
		{"leader": "target", "team": 0, "hold": true, "x": 6, "y": 12, "troops": [], "facing": [1,0]},
		{"leader": "target", "team": 1, "hold": true, "x": 12, "y": 8, "troops": [], "facing": [-1,0]}]
	var vt := {"damage_min": 1.0, "damage_max": 1.0, "damage_min2": 1.0, "damage_max2": 1.0,
		"status_rate": [1,1,1,1,1,1,1,1,1,1], "army_retreat": false}
	var stage := {"_owners": ["left", "right"], "_attack_team": 0, "combat": "vt", "vt": vt, "squads": squads}
	var board := Map.new()
	board.setup(Map.blank_dict(24,20), data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	var rules: Dictionary = data.rules.merged({"combat":"vt", "vt":vt}, true)
	sim.setup(board, stage, units, rules, 51, [], Effects.effects_v2(data.effects), data.move_types)
	var hits := []
	var ill := []
	var magic := []
	for tick in 200:
		sim.step()
		if sim.hp[1] == 10000 and sim.hp[2] == 10000:
			continue
		var status: PackedFloat32Array = sim.native.get_vt_status()
		var stats: PackedFloat32Array = sim.native.get_unit_stats()
		for i in 3:
			magic.append(roundi(stats[i * Stats.STAT_NAMES.size() + Stats.STAT_NAMES.find("magic")]))
			hits.append(roundi(10000 - sim.hp[i]))
			ill.append(status[i * Stats.VT_STATUS_IDS.size() + Stats.VT_STATUS_IDS.find("illusion")] < 0)
		break
	if hits != [0, expected, expected] or ill != [false, true, true] or magic != [200, 210, 210]:
		failed += 1
		print("失敗 ", [kind, ratio, pct, expected, hits, ill, magic])
