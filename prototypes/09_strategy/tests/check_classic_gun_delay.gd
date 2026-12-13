# #1824 原作式の技の gun_delay（名前*回数）：使った後、同じ名前の技を回数＋1 回の行動のあいだ使わない。自作の数値だけを使う。
#   技が1つなら撃つ回が減る、2つなら待っている間は2つ目を使う、同じ名前の技は待ちを分け合う、途中保存で残る。
# 使い方：godot --headless --path . --script res://tests/check_classic_gun_delay.gd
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
	_parse()
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_classic_gun_delay"), "戦闘ライブラリが gun_delay に対応している"):
		_single()
		_two_skills()
		_shared_name()
		_checkpoint()
		_vt()
		_many_keys()
	print("check_classic_gun_delay: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _parse() -> void:
	_check(Sim.gun_delay_of("dash*3", "x") == ["dash", 3], "名前*回数を読む")
	_check(Sim.gun_delay_of("*2", "x") == ["x", 2] and Sim.gun_delay_of("2", "x") == ["x", 2], "名前が無ければ技の名前")
	_check(Sim.gun_delay_of("a*0", "x").is_empty() and Sim.gun_delay_of("a*z", "x").is_empty() and Sim.gun_delay_of("@", "x").is_empty(), "回数が無い・1 未満は無し")


# 音の名前で、どの技を使ったかを見分ける。
static func shot(sound: String, gun := "") -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"sound": sound}
	if not gun.is_empty():
		part["gun_delay"] = gun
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


# #1980：名前の種類は 4096 まで（前は 256 まで）。
func _many_keys() -> void:
	var sim := _make(shot("se_many", "m*2"), [])
	_check(sim.native.set_unit_type_classic_gun_delay(0, 300, 2) and sim.native.set_unit_type_classic_gun_delay(0, Sim.GUN_KEYS - 1, 2),
		"名前の番号 300・4095 を登録できる")
	_check(not sim.native.set_unit_type_classic_gun_delay(0, Sim.GUN_KEYS, 2), "名前の番号 4096 は登録できない")


func _single() -> void:
	var free := _uses(_make(shot("se_free"), []), 600).size()
	var waited := _uses(_make(shot("se_wait", "w*2"), []), 600).size()
	_check(free >= 6 and waited >= 2 and waited * 2 < free, "技が1つで gun_delay があると撃つ回が減る（%d → %d）" % [free, waited])


func _two_skills() -> void:
	var seq := _uses(_make(shot("se_a", "a*2"), [more(shot("se_b"), "gd_b")]), 600)
	var a := seq.count("se_a")
	var b := seq.count("se_b")
	_check(a >= 2 and b >= 2, "待っている間は2つ目の技を使う（1つ目 %d 回・2つ目 %d 回）" % [a, b])
	var back_to_back := false
	for i in range(1, seq.size()):
		if seq[i] == "se_a" and seq[i - 1] == "se_a":
			back_to_back = true
	_check(not back_to_back, "1つ目の技を続けて使わない")
	var plain := _uses(_make(shot("se_a2"), [more(shot("se_b2"), "gd_b2")]), 600)
	_check(plain.count("se_b2") == 0, "gun_delay が無ければ1つ目ばかり使う（今までと同じ）")


func _shared_name() -> void:
	# 2つの技が同じ名前の待ちを持つ：1つ目を使うと2つ目も待ちになる。
	var seq := _uses(_make(shot("se_c", "same*2"), [more(shot("se_d", "same*2"), "gd_d")]), 600)
	_check(seq.count("se_d") == 0 and seq.count("se_c") >= 2, "同じ名前の技は待ちを分け合う（2つ目 %d 回）" % seq.count("se_d"))


func _checkpoint() -> void:
	var a := _make(shot("se_e", "e*3"), [more(shot("se_f"), "gd_f")])
	a.prepare_checkpoint()
	_uses(a, 120)
	var saved := a.capture_checkpoint()
	var b := _make(shot("se_e", "e*3"), [more(shot("se_f"), "gd_f")])
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "gun_delay の残りを途中保存から読み戻せる（%s）" % b.checkpoint_problem)
	var after_a := _uses(a, 240)
	var after_b := _uses(b, 240)
	_check(after_a == after_b, "読み戻した後も同じ順に技を使う（%s / %s）" % [after_a, after_b])


func _vt() -> void:
	# 新方式（行動のゲージ）でも、待っている間は2つ目の技を使う。
	var seq := _uses(_make(shot("se_g", "g*2"), [more(shot("se_h"), "gd_h")], true), 900)
	_check(seq.count("se_g") >= 2 and seq.count("se_h") >= 2, "新方式でも待っている間は2つ目の技を使う（1つ目 %d 回・2つ目 %d 回）" % [seq.count("se_g"), seq.count("se_h")])
