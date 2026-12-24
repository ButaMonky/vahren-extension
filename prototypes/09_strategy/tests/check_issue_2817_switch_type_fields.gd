# #2817 地図を切り替えた後の途中保存を読み戻しても、途中保存に入らない兵種の欄（例：逃げる retreat_hp_pct）が残る。
#   地図切替の後の保存を別の戦闘で読み戻し、HP が減ったら逃げるか（#1992 と同じ組み）を確かめる。対照は切替の無い保存。
#   自作の数値だけを使う。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2817_switch_type_fields.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NEXT_MAP := "maps/st_field.json"

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	for switch: bool in [false, true]:
		var label := "切替の後" if switch else "切替なし"
		var sim := _make(switch)
		var other := _make(switch)
		if not _check(sim.prepare_checkpoint() and other.prepare_checkpoint(), "%s 保存の準備 %s" % [label, sim.checkpoint_problem]):
			continue
		for i in 45:
			sim.step()
		_check(sim.map_switches == (1 if switch else 0), "%s 地図の切替の数 %d" % [label, sim.map_switches])
		var saved := sim.capture_checkpoint()
		_check(not saved.is_empty() and other.restore_checkpoint(saved), "%s 読み戻す %s" % [label, other.checkpoint_problem])
		for i in 400:
			other.step()
		var x: float = (other.pos[1] as Vector2).x
		_check(x < 12.0, "%s 読み戻した戦闘でも HP が減ると逃げる（x %.1f）" % [label, x])
	print("check_issue_2817_switch_type_fields: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 味方の陣（x 4）と、敵の前（x 14）に立つ逃げる人（#1992 の試験と同じ組み）。
func _make(switch: bool) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["rt_anchor"] = data.units.soldier.merged({"name": "陣", "hp": 100000, "atk": 0}, true)
	units["rt_body"] = data.units.soldier.merged({"name": "逃げる人", "hp": 1000, "atk": 0, "def": 0, "retreat_hp_pct": 90}, true)
	units["rt_foe"] = data.units.soldier.merged({"name": "敵", "hp": 100000, "atk": 60}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "rt_anchor", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "rt_body", "x": 14, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "rt_foe", "x": 15, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["rt_a", "rt_b"], "_attack_team": 0, "squads": squads, "map": "maps/st_field.json"}
	if switch:
		stage["events"] = [{"when": {"type": "time", "t": 0.3}, "do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 1.0}]}]
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim
