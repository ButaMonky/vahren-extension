# 物の定義の壊れ方：damaged_at・burning_at（体力の割合）・burn_rate（景観物の燃える速さ）・break_signal（壊れた合図）。
# 書いていない物は今までと同じ（60%・35%・8〜12%・合図なし）であることも確かめる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Structures := preload("res://scripts/structures.gd")
const SEED := 4242

var passed := 0
var failed := 0


func _initialize() -> void:
	_ratios()
	_structure()
	_scenery()
	print("物の壊れ方の設定 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _ratios() -> void:
	_check(is_equal_approx(Structures.damaged_ratio({}), Structures.DAMAGED) and is_equal_approx(Structures.burning_ratio({}), Structures.BURNING),
		"書いていなければ決まった割合")
	_check(is_equal_approx(Structures.damaged_ratio({"damaged_at": 90}), 0.9) and is_equal_approx(Structures.burning_ratio({"burning_at": 150}), 1.0),
		"割合は % で読み、0〜100 に収める")
	_check(Structures.damaged_ratio({"damaged_at": "x"}) == Structures.DAMAGED, "数でない値は決まった割合")
	_check(Structures.break_signal({"break_signal": "  門が落ちた "}) == "門が落ちた" and Structures.break_signal({"break_signal": 3}) == "",
		"合図の名前は前後の空白を除く・文字でなければ無し")


func _structure() -> void:
	var data := Data.load_all()
	var raw := MapModel.blank_dict(16, 12)
	raw.objects = [{"id": "test_wall", "x": 8, "y": 5, "team": 1}, {"id": "test_wall_plain", "x": 8, "y": 8, "team": 1}]
	var defs: Dictionary = data.objects.duplicate()
	defs.test_wall = {"name": "試しの壁", "hp": 300, "armor": 0, "passable": false, "damaged_at": 95, "break_signal": "壁が壊れた",
		"broken": {"passable": true, "height": 0}}
	defs.test_wall_plain = {"name": "普通の壁", "hp": 300, "armor": 0, "passable": false, "broken": {"passable": true, "height": 0}}
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "archer", "x": 6, "y": 5, "facing": [1, 0], "troops": []},
		{"team": 0, "leader": "archer", "x": 6, "y": 8, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 15, "y": 11, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, SEED, [], data.effects, data.move_types)
	if not _check(sim.structures.list.size() == 2, "壁を二つ置く"): return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var wall: Dictionary = sim.structures.list[0]
	var plain: Dictionary = sim.structures.list[1]
	sim.order_attack(0, wall.squad)
	sim.order_attack(1, plain.squad)
	var wall_ratio := -1.0
	var plain_ratio := -1.0
	for i in 3000:
		sim.step()
		if wall_ratio < 0 and wall.state == "damaged":
			wall_ratio = sim.hp[wall.unit] / sim.max_hp[wall.unit]
		if plain_ratio < 0 and plain.state == "damaged":
			plain_ratio = sim.hp[plain.unit] / sim.max_hp[plain.unit]
		if wall.state == "broken" and plain_ratio >= 0: break
	_check(wall_ratio > 0.85 and wall_ratio < 0.95, "damaged_at 95 の壁は体力 95%% 未満で壊れかけ（%.2f）" % wall_ratio)
	_check(plain_ratio > 0.45 and plain_ratio < 0.6, "書いていない壁は 60%% 未満で壊れかけ（%.2f）" % plain_ratio)
	_check(wall.state == "broken" and sim.battle_signals().has("壁が壊れた"), "壊れると合図が戦果に入る")
	_check(not sim.battle_signals().has(""), "合図の無い物は何も送らない")


func _scenery() -> void:
	var data := Data.load_all()
	var raw := MapModel.blank_dict(16, 12)
	raw.objects = [{"id": "test_tree", "x": 7, "y": 5}, {"id": "test_tree_plain", "x": 7, "y": 8}]
	var defs: Dictionary = data.objects.duplicate()
	defs.test_tree = {"name": "試しの木", "hp": 100, "scenery": true, "burnable": true, "passable": true,
		"burning_at": 95, "burn_rate": 50, "break_signal": "木が燃え落ちた"}
	defs.test_tree_plain = {"name": "普通の木", "hp": 100, "scenery": true, "burnable": true, "passable": true}
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 1, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	# 二本の木に同じ弱い被害（毎秒 10）を 1 秒だけ与える
	var programs := [{"tracks": [
		{"type": "hazard", "dps": 10.0, "shape": "circle", "center": [7.5, 5.5], "radius": 0.3, "t0": 0.1, "t1": 1.1},
		{"type": "hazard", "dps": 10.0, "shape": "circle", "center": [7.5, 8.5], "radius": 0.3, "t0": 0.1, "t1": 1.1}]}]
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, SEED, programs, data.effects, data.move_types)
	var items: Array = sim.scenery.list
	if not _check(items.size() == 2, "景観の木を二本置く"): return
	for i in 200:
		sim.step()
	var custom: Dictionary = items[0]
	var plain: Dictionary = items[1]
	_check(String(custom.get("life_state", "")) == "broken", "burning_at 95・burn_rate 50 の木は燃え落ちる")
	_check(String(plain.get("life_state", "normal")) in ["normal", "damaged"] and float(plain.hp) > 80.0,
		"書いていない木は弱い被害では燃えない（体力 %.0f）" % float(plain.hp))
	_check(sim.battle_signals().has("木が燃え落ちた"), "景観物が壊れても合図が戦果に入る")
