# #1776 原作式の技：sound の欄で効果音を鳴らす。自作の数値と、本体にある音の ID だけを使う。
#   部品が出たら1回だけ知らせる、表示側が受け取るときだけ積む、音の番号は途中保存で残る。
# 使い方：godot --headless --path . --script res://tests/check_classic_sound.gd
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
	_shape()
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_rays"), "戦闘ライブラリが原作式の技に対応している"):
		_battle()
	print("check_classic_sound: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	_check(Classic.field("sound")[2] == "text", "sound は文字の欄")


static func skill_with(part: Dictionary) -> Dictionary:
	var base := {"func": "missile", "str": {"type": "attack", "pct": 0}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"rush": 3, "rush_interval": 2}
	return {"name": "試しの音", "kind": "classic", "entry": "p", "parts": {"p": base.merged(part, true)}}


func _make_sim(skill: Dictionary, play: bool) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cs_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cs_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cs_caster", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cs", {"cs": skill})},
		{"team": 1, "leader": "cs_foe", "x": 22, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cs_a", "cs_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = play
	sim.setup(map, stage, units, rules, 7, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _sounds(sim: Sim) -> Array:
	var out := []
	for ev: Dictionary in sim.view_events:
		if ev.get("type") == "sound":
			out.append(ev)
	return out


func _battle() -> void:
	var sim := _make_sim(skill_with({"sound": "ui_decide"}), true)
	var first_tick := -1
	var shots_seen := 0
	for i in 90:
		sim.step()
		if first_tick < 0 and not _sounds(sim).is_empty():
			first_tick = i
			shots_seen = sim.native.get_classic_shots().size() / 8
	var got := _sounds(sim)
	_check(first_tick >= 0, "部品が出ると効果音の知らせが来る")
	_check(not got.is_empty() and got[0].name == "ui_decide", "知らせに音の ID が入る")
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_check(not got.is_empty() and got[0].unit == caster, "知らせに撃った人が入る")
	_check(shots_seen <= 3, "連射でも出た刻みに1回（その刻みの弾 %d）" % shots_seen)
	var per_cast := got.size()
	var quiet := _make_sim(skill_with({"sound": "ui_decide"}), false)
	for i in 90:
		quiet.step()
	_check(_sounds(quiet).is_empty(), "表示側が受け取らない戦闘（画面なし）では積まない")
	var none := _make_sim(skill_with({"sound": "@"}), true)
	for i in 90:
		none.step()
	_check(_sounds(none).is_empty(), "@ や書いていない sound は鳴らさない")
	_check(per_cast >= 1, "鳴った回数 %d" % per_cast)
	var a := _make_sim(skill_with({"sound": "ui_decide"}), true)
	a.prepare_checkpoint()
	for i in 10:
		a.step()
	var saved := a.capture_checkpoint()
	var b := _make_sim(skill_with({"sound": "ui_decide"}), true)
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "効果音つきの部品の途中保存を読み戻せる（%s）" % b.checkpoint_problem)
	a.view_events.clear()
	b.view_events.clear()
	for i in 80:
		a.step()
		b.step()
	_check(_sounds(a).size() == _sounds(b).size() and not _sounds(a).is_empty(), "読み戻した後も同じように鳴る")
