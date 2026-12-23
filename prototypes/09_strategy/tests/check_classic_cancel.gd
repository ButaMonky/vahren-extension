# #1690 原作式の技 段階4c：撃ち手の動き（slide・forward・follow）と相殺（offset・hard2・collision）。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_cancel.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_slide_battle()
		_check(_hurt("") > 0.0, "相殺の印が無い弾は敵に当たる")
		for tag in ["ch_shield", "ch_blade"]:
			var hurt := _hurt(tag)
			_check(hurt == 0.0, "%s：武器の印が合う弾どうしは相殺する（減った体力 %.0f）" % [tag, hurt])
	print("check_classic_cancel: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var attrs := {"fire": 2}
	var listed := Classic.native_part({"offset": ["fire", "ch_blade"], "offset_attr": "ch_shield", "hard2": "on"}, attrs)
	_check(listed.offset_mode == 2 and listed.offset_tags == PackedInt32Array([2, Classic.weapon_tag("ch_blade")]),
		"offset の一覧は属性の番号と武器の印にする")
	_check(listed.weapon_tag == Classic.weapon_tag("ch_shield") and listed.weapon_tag >= Classic.WEAPON_TAG_BASE and
		listed.hard2 == 1, "offset_attr は武器の印、hard2 の on は 1")
	_check(Classic.native_part({"offset": "fire,ch_blade"}, attrs).offset_tags.size() == 2, "offset はカンマ区切りの文字でもよい")
	_check(Classic.native_part({"offset": "on"}, attrs).offset_mode == 1 and not Classic.native_part({"offset": "off"}, attrs).has("offset_mode"),
		"offset の on は相殺されるだけ、off は無し")
	var moving := Classic.native_part({"slide": -24, "slide_stamp": "on", "follow": 12, "forward": true}, {})
	_check(moving.slide == -24 and moving.slide_stamp == true and moving.follow == true and moving.follow_gap == 12 and
		moving.forward == true, "slide・slide_stamp・follow の数・forward を渡す")
	_check(Classic.NEXT_LISTS[6] == "collision" and Classic.field("collision")[2] == "refs", "collision は部品を指す欄（一覧の番号 6）")
	_check(Classic.weapon_tag("ch_blade") == Classic.weapon_tag("ch_blade") and Classic.weapon_tag("a") != Classic.weapon_tag("b"),
		"武器の印は同じ名前で同じ番号")


static func dash() -> Dictionary:
	return {"name": "試しの踏み込み", "kind": "classic", "entry": "cut",
		"parts": {"cut": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 256, "range": 320, "speed": 10,
			"w": 8, "h": 8, "slide": 32, "slide_speed": 400, "slide_stamp": "on", "offset": "on", "collision": ["puff"]},
			"puff": {"func": "missile", "speed": 0, "time": 5, "damage": -2}}}


func _make_sim() -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cc_runner"] = data.units.archer.merged({"name": "原作式の踏み込み", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cc_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := dash()
	var squads := [
		{"team": 0, "leader": "cc_runner", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cc_dash", {"cc_dash": skill})},
		{"team": 1, "leader": "cc_foe", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cc_a", "cc_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _slide_battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled and sim.prepare_checkpoint(), "collision つきの技を登録し、途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var runner: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var start_x: float = sim.native.get_positions()[runner].x
	var saved := PackedByteArray()
	for i in 60:
		sim.step()
		if saved.is_empty() and not sim.native.get_classic_shots().is_empty():
			saved = sim.capture_checkpoint()
	var core: PackedByteArray = sim.native.capture_checkpoint()
	_check(core.size() > 8 and core[4] == 35, "原作式の技のある途中保存は版35（#1495 以降の原作式の技の欄）")
	var reload := _make_sim()
	reload.prepare_checkpoint()
	_check(not saved.is_empty() and reload.restore_checkpoint(saved), "版35を読み戻せる（%s）" % reload.checkpoint_problem)
	_check(sim.native.get_positions()[runner].x > start_x + 0.5, "slide_stamp：撃ち手が前へ滑って留まる（%.2f → %.2f）" %
		[start_x, sim.native.get_positions()[runner].x])


# #2767 武器の印は 2^24 を超える整数。C++ へ丸めずに渡り、offset の相手と合うことを戦闘で確かめる。
#   tag が空なら相殺なし。向かい合う2人から同じ刻みに弾を撃ち、減った体力の合計を返す。
func _hurt(tag: String) -> float:
	var units: Dictionary = data.units.duplicate(true)
	units["cc_gun"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cc_gun", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "cc_gun", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cc_a", "cc_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var shot := {"func": "missile", "str": {"type": "fix", "pct": 100}, "range": 320, "speed": 8, "w": 32, "h": 32, "time": 60}
	var breaker := shot.duplicate()
	var target := shot.duplicate()
	if not tag.is_empty():
		breaker["offset"] = [tag]
		target["offset"] = "on"
		target["offset_attr"] = tag
	var first: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var second: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var a: int = sim.native.add_classic_part(Classic.native_part(breaker, {}))
	var b: int = sim.native.add_classic_part(Classic.native_part(target, {}))
	sim.native.fire_classic_part(a, first, second, -1)
	sim.native.fire_classic_part(b, second, first, -1)
	sim.classic_enabled = true
	for i in 45:
		sim.step()
	var lost := 0.0
	for hp: float in sim.native.get_hp():
		lost += 1000.0 - hp
	return lost
