# #1866 原作式の技：待ちが明けても使えない技（体力が半分を切るまでの必殺技など）しか届かないときは、立ち止まらずに歩く。
#   自作の数値だけを使う。遠くまで届く必殺技（1つ目）と近くの技（2つ目）を持つ撃ち手が、敵へ近づいて2つ目の技を使う。
#   対照：必殺技が使えるとき（体力が半分未満）は、その場で必殺技を使う。待ち（ゲージ）だけで使えないときは歩かない。
# 使い方：godot --headless --path . --script res://tests/check_issue_1866_stand_without_usable_skill.gd
extends SceneTree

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
	# 迫真戦記の移植テストと同じ新方式（combat vt）で見る。
	for vt in [true]:
		var label := "新方式" if vt else "旧方式"
		var sim := _make(shot("se_sp", 640, 1), [more(shot("se_near", 96), "gd_near")], vt)
		var x0: float = sim.pos[0].x
		var seq := _uses(sim, 900)
		_check(sim.pos[0].x > x0 + 3.0, "%s：使えない必殺技しか届かないので敵へ歩く（%.1f → %.1f）" % [label, x0, sim.pos[0].x])
		_check(seq.count("se_near") >= 1 and seq.count("se_sp") == 0, "%s：近づいて2つ目の技を使う（%s）" % [label, seq])
		var still := _make(shot("se_far", 640), [more(shot("se_near2", 96), "gd_near2")], vt)
		var x1: float = still.pos[0].x
		var seq2 := _uses(still, 900)
		_check(absf(still.pos[0].x - x1) < 1.5 and seq2.count("se_far") >= 2, "%s：使える遠くの技があれば、その場で撃つ（今までどおり、%.1f → %.1f）" % [label, x1, still.pos[0].x])
	print("check_issue_1866_stand_without_usable_skill: %d passed, %d failed" % [passed, failed])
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


func _make(main: Dictionary, extra: Array, vt := false, hurt := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["gd_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["gd_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "gd_caster", "x": 6, "y": 12, "facing": [1, 0], "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "gd_main", {"gd_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "gd_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["gd_a", "gd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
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
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.native.order_attack(0, 1)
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


