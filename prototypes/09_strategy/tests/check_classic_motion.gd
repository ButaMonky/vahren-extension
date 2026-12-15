# #1495 原作式の技 段階4：動きの型と変化（docs/codex/tasks/CLASSIC-SKILL.md §2.3）。自作の数値だけを使う。
#   movetype を C++ の番号にして渡す、投げる弾が空中で高さを持って落ちた所で当たる、途中保存で空中の弾が戻る。
# 使い方：godot --headless --path . --script res://tests/check_classic_motion.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	_shape()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが動きの型に対応している"):
		data = Loader.load_all()
		_throw_battle()
	print("check_classic_motion: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var names := {"": 0, "drop": 1, "swing": 2, "throw": 3, "arc": 4, "circle": 5, "nope": 0}
	var ok := true
	for name: String in names:
		ok = ok and Classic.native_part({"movetype": name}, {}).movetype == names[name]
	_check(ok, "movetype の名前を C++ の番号にする（知らない名前はまっすぐ）")
	var out := Classic.native_part({"height": 40, "homing2": 5, "resize_w": 2, "resize_w_max": 30, "a": 128,
		"circle_spin": 2}, {})
	_check(out.height == 40 and out.homing2 == 5 and out.resize_w_max == 30 and out.a == 128 and out.circle_spin == 2,
		"段階4の数の欄を渡す")
	_check(Classic.native_part({"homing": true}, {}).homing == 180 and Classic.native_part({"homing": false}, {}).homing == 0
		and Classic.native_part({"homing": "fix"}, {}).homing == 1810 and Classic.native_part({"homing": 7}, {}).homing == 7,
		"homing を真偽で書いても on（180）・off（0）として渡す")
	_check(not Classic.native_part({"anime": 3, "bright": true}, {}).has("anime"), "見た目だけの欄（anime など、#1689）は渡さない")
	_check(Classic.WORKING_STAGE >= 4 and not Classic.field("throw_max").is_empty(), "段階4の欄は戦闘で効き、表にある")


static func lob() -> Dictionary:
	return {"name": "試しの投げ", "kind": "classic", "entry": "rock",
		"parts": {"rock": {"func": "missile", "movetype": "throw", "str": {"type": "attack", "pct": 100}, "check": 288,
			"speed": 4, "height": 50, "w": 16, "h": 16, "time": 2}}}


func _make_sim() -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cm_thrower"] = data.units.soldier.merged({"name": "原作式の投げ手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cm_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := lob()
	var squads := [
		{"team": 0, "leader": "cm_thrower", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cm_lob", {"cm_lob": skill})},
		{"team": 1, "leader": "cm_foe", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cm_a", "cm_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _throw_battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled and sim.prepare_checkpoint(), "投げる技を登録し、途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var thrower: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var highest := 0.0
	var saved := PackedByteArray()
	var looks_at_save := PackedFloat32Array()
	var hits := 0
	var first_hit_high := -1.0
	for i in 150:
		sim.step()
		var looks: PackedFloat32Array = sim.native.get_classic_shot_looks()
		if looks.size() >= 4:
			highest = maxf(highest, looks[0])
			if saved.is_empty() and looks[0] > 20.0:
				saved = sim.capture_checkpoint()
				looks_at_save = looks
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == EV_HIT and int(ev[k + 1]) == thrower:
				hits += 1
				if first_hit_high < 0.0:
					first_hit_high = highest
	_check(sim.native.get_classic_shot_looks().size() == sim.native.get_classic_shots().size() / 2,
		"見た目の値は弾1つに4つ（弾の8つと同じ順）")
	_check(highest > 40.0 and highest <= 160.0, "投げた弾は空中で高さを持つ（いちばん高くて %.1f px）" % highest)
	_check(hits >= 1, "落ちた所で的に当たる（%d 回）" % hits)
	if not _check(not saved.is_empty(), "空中の弾がある所で途中保存できた"):
		return
	_check(saved.size() > 8, "途中保存の中身がある")
	var reload := _make_sim()
	reload.prepare_checkpoint()
	_check(reload.restore_checkpoint(saved), "版35を読み戻せる（%s）" % reload.checkpoint_problem)
	var back: PackedFloat32Array = reload.native.get_classic_shot_looks()
	_check(back.size() == looks_at_save.size() and back.size() >= 4 and is_equal_approx(back[0], looks_at_save[0]),
		"読み戻すと空中の弾の高さが戻る")
