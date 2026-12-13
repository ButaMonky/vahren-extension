# #1992 HP が減ると逃げる（原作 brave）：兵種の retreat_hp_pct より HP の割合が下がると、同じ陣営の出た位置の
#   平均へ retreat_speed 倍の速さで走り、retreat_line の台詞を出す。書いていなければ逃げない。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1992_retreat.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	var stay := _run({})
	_check(stay.x > 13.0 and stay.lines == 0, "retreat_hp_pct が無ければ逃げない（x %.1f）" % stay.x)
	var run := _run({"retreat_hp_pct": 90, "retreat_line": "まって@se_none"})
	_check(run.x < 12.0, "HP が 90%% を切ると味方の陣の方へ逃げる（x %.1f）" % run.x)
	_check(run.lines == 1, "逃げ始めたときに台詞を1回出す（%d 回）" % run.lines)
	var bad := _run({"retreat_hp_pct": 95})
	_check(absf(bad.x - stay.x) < 0.001, "範囲の外の値は使わない（x %.1f）" % bad.x)
	print("check_issue_1992_retreat: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 味方の陣（x 4）と、敵の前（x 14）に立つ人。敵に叩かれた後の x と台詞の数を返す。
func _run(extra: Dictionary) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["rt_anchor"] = data.units.soldier.merged({"name": "陣", "hp": 100000, "atk": 0}, true)
	units["rt_body"] = data.units.soldier.merged({"name": "逃げる人", "hp": 1000, "atk": 0, "def": 0}, true).merged(extra, true)
	units["rt_foe"] = data.units.soldier.merged({"name": "敵", "hp": 100000, "atk": 60}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "rt_anchor", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "rt_body", "x": 14, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "rt_foe", "x": 15, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["rt_a", "rt_b"], "_attack_team": 0, "squads": squads}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var lines := 0
	for i in 400:
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "line":
				lines += 1
		sim.view_events.clear()
	return {"x": (sim.pos[1] as Vector2).x, "lines": lines}
