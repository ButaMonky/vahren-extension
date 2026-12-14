# #2124 原作式の技：最初の技が func sword（または forward）の兵は近接型（原作のユニット +0x1A4 = 0）。
#   今までは原作式の技を持つ兵が全部「射撃型」になり、近接の兵が敵の手前で下がり続けた。直した後も、別の技（遠くまで
#   「届く」が使えない技）があると、近接の兵がその場で止まり続けた（隣に敵がいるとみなした）。
#   自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_melee_approach.gd
extends SceneTree

const CombatSkill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}




func _initialize() -> void:
	data = Loader.load_all()
	var base: Dictionary = data.units.soldier
	_check(not bool(CombatSkill.apply(base, sword("sw")).get("ranged", true)), "入口が func sword の技は近接型")
	var fw := shot("fw", 96)
	fw.parts.p["forward"] = true
	_check(not bool(CombatSkill.apply(base, fw).get("ranged", true)), "forward の技は近接型")
	_check(bool(CombatSkill.apply(base, shot("ms", 96)).get("ranged", false)), "func missile の技は射撃型のまま")
	# 近接の兵が、遠くまで届く一度きりの技（gun_delay がとても長い）を持っていても、使った後は敵へ寄って斬る。
	var once := shot("far_once", 5000)
	once.parts.p["gun_delay"] = "gd_once*100000"
	once.parts.p["damage"] = -3
	var sim := _make(sword("sw"), [more(once, "gd_far")], true)
	var foe_hp: float = sim.hp[1]
	var seq := _uses(sim, 1500)
	var gap: float = sim.pos[0].distance_to(sim.pos[1])
	_check(gap < 2.0, "近接の兵が敵のそばまで寄る（距離 %.2f マス、半径 %s）" % [gap, sim.types[0].get("radius")])
	_check(seq.count("sw") >= 1 and sim.hp[1] < foe_hp, "寄って近接の技を使う（%s、体力 %.0f → %.0f）" % [seq.slice(0, 6), foe_hp, sim.hp[1]])
	print("check_classic_melee_approach: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 音の名前で、どの技を使ったかを見分ける。
static func shot(sound: String, check := 600, special := 0) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": check, "speed": 6, "w": 8, "h": 8, "range": check,
		"sound": sound}
	if special > 0:
		part["special"] = special
	return {"name": sound, "kind": "classic", "entry": "p", "parts": {"p": part}}


static func more(skill: Dictionary, id: String) -> Dictionary:
	return {"skill": skill, "classic": Classic.resolve(skill, id, {id: skill})}


# 近接の技（入口が func sword）。
static func sword(sound: String) -> Dictionary:
	var part := {"func": "sword", "str": {"type": "attack", "pct": 100}, "sound": sound}
	return {"name": sound, "kind": "classic", "entry": "p", "parts": {"p": part}}


func _make(main: Dictionary, extra: Array, vt := false, hurt := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["gd_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["gd_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "gd_caster", "x": 6, "y": 12, "facing": [1, 0], "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "gd_main", {"gd_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "gd_foe", "x": 26, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["gd_a", "gd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"move_style": "classic"}
	if vt:
		stage["combat"] = "vt"
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if vt:
		# 新方式は speed が行動の速さ（0 だと行動しない）。動かないのは hold で決める。
		units["gd_caster"]["speed"] = 50.0
		rules["combat"] = "vt"
		rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	return sim


# 使った技の音の並び。
func _uses(sim: Sim, ticks: int) -> Array:
	var out := []
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "sound":
				out.append(ev.name)
	return out
