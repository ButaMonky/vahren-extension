# #1588 原作式の技 段階6：wave（波のように進む）。自作の数値だけを使う。
#   原作の wave の文字列を C++ の欄にする、波打つ弾が左右に揺れながら進む、途中保存で揺れ方が戻る。
# 使い方：godot --headless --path . --script res://tests/check_classic_wave.gd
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
	_battle()
	print("check_classic_wave: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	_check(Classic.wave_values("300") == {"wave_rate": 3.0, "wave_mode": 1}, "数だけは左右に振る（1コマの角度×100）")
	var on := Classic.wave_values("on*-250, fix*12, rotate")
	_check(on.wave_mode == 1 and on.wave_rate == -2.5 and on.wave_oneside == 100 and on.wave_fix == 12 and on.wave_rotate == true,
		"on は始めの向きを数の符号に、fix・rotate も読む")
	var free := Classic.wave_values("200, free*150, interval*8, hold*30, min*-50, max*50, oneside*40")
	_check(free.wave_mode == 2 and free.wave_rate == 1.5 and free.wave_interval == 8 and free.wave_hold == 30 and
		free.wave_min == -0.5 and free.wave_max == 0.5 and free.wave_oneside == 40, "後に書いた free が勝ち、min・max は角度×100")
	_check(Classic.wave_values(null).is_empty() and Classic.native_part({}, {}).get("wave_mode", 0) == 0, "書かなければ波打たない")
	_check(Classic.native_part({"wave": "on*500", "wave_rotate": "on"}, {}).wave_rotate == true, "wave_rotate の欄も読む")
	_check(int(Classic.field("wave")[3]) <= Classic.WORKING_STAGE, "エディターでは戦闘で効く欄として出す")


static func skill_with(part: Dictionary) -> Dictionary:
	var base := {"func": "missile", "str": {"type": "attack", "pct": 0}, "check": 600, "speed": 3, "w": 8, "h": 8,
		"range": 600, "hard": 1}
	return {"name": "試しの波", "kind": "classic", "entry": "p", "parts": {"p": base.merged(part, true)}}


func _make_sim(skill: Dictionary) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cw_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cw_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cw_caster", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cw", {"cw": skill})},
		{"team": 1, "leader": "cw_foe", "x": 22, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cw_a", "cw_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 7, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 最初の弾の縦の位置（マス）の、いちばん上といちばん下の差。
func _spread(skill: Dictionary) -> float:
	var sim := _make_sim(skill)
	var lo := INF
	var hi := -INF
	for i in 90:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		if shots.size() >= 8:
			lo = minf(lo, shots[2])
			hi = maxf(hi, shots[2])
	return hi - lo if hi >= lo else -1.0


func _battle() -> void:
	var plain := _spread(skill_with({}))
	var wavy := _spread(skill_with({"wave": "on*1000"}))
	_check(plain >= 0.0 and plain < 0.1, "波の無い弾はまっすぐ（縦の幅 %.2f マス）" % plain)
	_check(wavy > 1.0, "wave の弾は左右に揺れながら進む（縦の幅 %.2f マス）" % wavy)
	var sim := _make_sim(skill_with({"wave": "free*700, interval*5, hold*20, min*-100, max*100"}))
	_check(sim.prepare_checkpoint(), "途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var saved := PackedByteArray()
	var after := PackedFloat32Array()
	for i in 80:
		sim.step()
		if saved.is_empty() and sim.native.get_classic_shots().size() >= 8 and i > 20:
			saved = sim.capture_checkpoint()
			for k in 20:
				sim.step()
			after = sim.native.get_classic_shots()
			break
	if not _check(not saved.is_empty() and after.size() >= 8, "飛んでいる波の弾がある所で途中保存できた"):
		return
	var again := _make_sim(skill_with({"wave": "free*700, interval*5, hold*20, min*-100, max*100"}))
	again.prepare_checkpoint()
	_check(again.restore_checkpoint(saved), "版35を読み戻せる（%s）" % again.checkpoint_problem)
	for k in 20:
		again.step()
	_check(again.native.get_classic_shots() == after, "読み戻した後も同じ揺れ方で進む")
