# #1985 原作式の技の exp_per：当てたときの経験値の倍率。off＝入らない、on＝そのまま、数＝その %。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1985_exp_per.gd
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
	_check(Classic.native_part({"func": "missile", "exp_per": "off"}, {}).get("exp_per") == 0
		and Classic.native_part({"func": "missile", "exp_per": "on"}, {}).get("exp_per") == 100
		and Classic.native_part({"func": "missile", "exp_per": 25}, {}).get("exp_per") == 25
		and not Classic.native_part({"func": "missile"}, {}).has("exp_per"), "off＝0、on＝100、数＝その %、書かなければ渡さない")
	var plain := _hit_exp(null)
	var half := _hit_exp(50)
	var none := _hit_exp("off")
	var same := _hit_exp("on")
	_check(plain > 0.0, "書かなければ当てた経験値が入る（%.1f）" % plain)
	_check(none == 0.0, "off なら入らない（%.1f）" % none)
	_check(is_equal_approx(same, plain), "on はそのまま（%.1f）" % same)
	_check(absf(half - plain * 0.5) < 0.01 * plain + 0.001, "50 は半分（%.1f / %.1f）" % [half, plain])
	print("check_issue_1985_exp_per: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(exp_per: Variant) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"sound": "se_exp"}
	if exp_per != null:
		part["exp_per"] = exp_per
	return {"name": "exp", "kind": "classic", "entry": "p", "parts": {"p": part}}


# 撃ち手（0）が当てて得た経験値。
func _hit_exp(exp_per: Variant) -> float:
	var sim := _make(shot(exp_per), [], false)
	for i in 300:
		sim.step()
	if sim.growth == null or not sim.growth.units.has(0):
		return -1.0
	return float(sim.growth.units[0].by.get("hit", 0.0))


func _make(main: Dictionary, extra: Array, vt := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["gd_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["gd_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "gd_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "gd_main", {"gd_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "gd_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["gd_a", "gd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL), "_growth_on": true}
	if vt:
		stage["combat"] = "vt"
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if vt:
		# 新方式は speed が行動の速さ（0 だと行動しない）。動かないのは hold で決める。
		units["gd_caster"]["speed"] = 50.0
		units["gd_caster"]["move"] = 0.0
		rules["combat"] = "vt"
		rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim
