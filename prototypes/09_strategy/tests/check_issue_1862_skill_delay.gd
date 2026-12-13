# #1862 原作式の技の delay（使った後の待ち）：技を使えたら、撃ち手は delay＋1 回の行動のあいだ、どの技も使わない。自作の数値だけを使う。
#   技が1つなら撃つ回が減る、2つでも待っている間は2つ目も使わない、途中保存で残る、新方式でも効く。
# 使い方：godot --headless --path . --script res://tests/check_issue_1862_skill_delay.gd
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
	_single()
	_two_skills()
	_checkpoint()
	_vt()
	print("check_issue_1862_skill_delay: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 音の名前で、どの技を使ったかを見分ける。
static func shot(sound: String, gun := "", delay := 0) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"sound": sound}
	if not gun.is_empty():
		part["gun_delay"] = gun
	if delay > 0:
		part["delay"] = delay
	return {"name": sound, "kind": "classic", "entry": "p", "parts": {"p": part}}


static func more(skill: Dictionary, id: String) -> Dictionary:
	return {"skill": skill, "classic": Classic.resolve(skill, id, {id: skill})}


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
	var stage := {"_owners": ["gd_a", "gd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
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


func _single() -> void:
	var free := _uses(_make(shot("se_free"), []), 600).size()
	var waited := _uses(_make(shot("se_wait", "", 2), []), 600).size()
	_check(free >= 6 and waited >= 2 and waited * 2 < free, "技が1つで delay があると撃つ回が減る（%d → %d）" % [free, waited])


func _two_skills() -> void:
	# gun_delay と違い、delay の待ちの間はほかの技も使わない（原作 §5.1：待ち +0x1E538 > 0 なら技を使わない）。
	var free := _uses(_make(shot("se_a0"), [more(shot("se_b0"), "gd_b0")]), 600).size()
	var seq := _uses(_make(shot("se_a", "", 2), [more(shot("se_b"), "gd_b")]), 600)
	_check(seq.count("se_b") == 0, "待っている間は2つ目の技も使わない（2つ目 %d 回）" % seq.count("se_b"))
	_check(seq.count("se_a") >= 2 and seq.size() * 2 < free, "撃つ回が減る（%d → %d）" % [free, seq.size()])
	# 2つ目の技だけに delay がある：1つ目は待ちが無いので、2つ目を使った後もしばらく何も使わない。
	var gun := _uses(_make(shot("se_c", "c*2"), [more(shot("se_d", "", 3), "gd_d")]), 600)
	var after_d_gap := true
	for i in range(1, gun.size()):
		if gun[i - 1] == "se_d" and gun[i] == "se_d":
			after_d_gap = false
	_check(gun.count("se_d") >= 1 and after_d_gap, "2つ目の技の delay も撃ち手の待ちになる（%s）" % [gun])


func _checkpoint() -> void:
	var a := _make(shot("se_e", "", 3), [more(shot("se_f"), "gd_f")])
	a.prepare_checkpoint()
	_uses(a, 130)
	var saved := a.capture_checkpoint()
	var b := _make(shot("se_e", "", 3), [more(shot("se_f"), "gd_f")])
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "delay の残りを途中保存から読み戻せる（%s）" % b.checkpoint_problem)
	var after_a := _uses(a, 300)
	var after_b := _uses(b, 300)
	_check(after_a == after_b, "読み戻した後も同じ時に技を使う（%s / %s）" % [after_a, after_b])


func _vt() -> void:
	var free := _uses(_make(shot("se_g0"), [], true), 900).size()
	var seq := _uses(_make(shot("se_g", "", 2), [more(shot("se_h"), "gd_h")], true), 900)
	_check(seq.count("se_h") == 0 and seq.count("se_g") >= 2 and seq.size() * 2 < free, "新方式でも待っている間はどの技も使わない（%d → %d、2つ目 %d 回）" % [free, seq.size(), seq.count("se_h")])
