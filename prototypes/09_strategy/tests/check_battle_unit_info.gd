# 一時停止中の情報の窓（簡易）：マウスの近くのユニットを拾い、名前・体力などを出す。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_battle_unit_info.gd
extends SceneTree

const Info := preload("res://scripts/battle_unit_info.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var data := Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	units["ui_a"] = data.units.soldier.merged({"name": "見る人", "hp": 120, "atk": 7}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(20, 12), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "squads": [
		{"team": 0, "leader": "ui_a", "x": 3, "y": 6, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 15, "y": 6, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, units, data.rules.duplicate(true), 3, [], EffectData.effects_v2(data.effects), data.move_types)
	var a: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var text := Info.info_text(sim, a)
	_check(text.contains("見る人") and text.contains("味方"), "名前と陣営を出す")
	_check(text.contains("体力 120 / 120"), "体力を出す")
	_check(text.contains("攻撃 7"), "能力を出す")
	var panel := Info.new()
	root.add_child(panel)
	var to_screen := func(i: int) -> Vector2: return sim.pos[i] * 32.0
	panel.update_hover(sim, sim.pos[a] * 32.0 + Vector2(5, 5), to_screen)
	_check(panel.visible and panel.unit == a, "近くにマウスがあれば、そのユニットを出す")
	panel.update_hover(sim, Vector2(-500, -500), to_screen)
	_check(not panel.visible, "誰もいない所では隠す")
	print("check_battle_unit_info: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
