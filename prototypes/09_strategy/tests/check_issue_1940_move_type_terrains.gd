# #1940 動き方：地形の id ごとの指定（terrains）・地形の重さで遅くしない（even）・戦場ごとの動き方・上限 40。
# 自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1940_move_type_terrains.gd
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)


func _make(data: Dictionary, stage_moves: Dictionary, move: String) -> BattleSim:
	var m: Dictionary = BattleMap.blank_dict(30, 6)
	m["terrain_palette"] = {"g": "grass", "f": "forest"}
	var rows: Array = []
	for y in 6:
		rows.append("g".repeat(15) + "f".repeat(15))
	m["terrain"] = rows
	var map := BattleMap.new()
	map.setup(m, data["terrains"], data["rules"], data["objects"])
	var units: Dictionary = data["units"].duplicate(true)
	var walker: Dictionary = (units["soldier"] as Dictionary).duplicate(true)
	walker["move"] = move
	units["walker"] = walker
	var squads := [{"team": 0, "leader": "walker", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 28.5, "y": 4.5, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"squads": squads}
	if not stage_moves.is_empty():
		stage["move_types"] = stage_moves
	var sim := BattleSim.new()
	sim.setup(map, stage, units, data["rules"], 5, [], data["effects"], data["move_types"])
	for t in 2:
		sim.set_auto(t, false)
	return sim


func _cell(sim: BattleSim, id: String, x: int) -> Array:
	return sim.move_cell(sim.move_defs[id], x + 2 * 30, sim._terrain_ids[sim._selected[x + 2 * 30]])


func _initialize() -> void:
	var data := DataLoader.load_all()
	var raw := {"hk_even": {"name": "どこでも同じ", "even": true},
		"hk_fast": {"name": "草で速い", "even": true, "terrains": {"grass": {"cost_mul": 0.5, "speed_mul": 1.0}, "forest": {"enter": false}}},
		"hk_tag": {"name": "印と地形", "tags": {"林": {"speed_mul": 0.5}}, "terrains": {"forest": {"speed_mul": 3.0}}}}
	var defs := EffectData.move_types(raw)
	_check(defs.hk_even.get("even") == true, "even を読む")
	_check(defs.hk_fast.terrains.grass.cost_mul == 0.5 and defs.hk_fast.terrains.forest.enter == false, "terrains を読む")

	var sim := _make(data, raw, "hk_fast")
	_check(sim.move_ids.has("hk_even") and sim.move_ids.has("hk_fast"), "戦場の move_types を作品の動き方に足す")
	_check(sim.move_ids.has("aquatic"), "作品の動き方も残る")
	var even_grass := _cell(sim, "hk_even", 3)
	var even_forest := _cell(sim, "hk_even", 20)
	_check(even_grass[1] == 10 and even_forest[1] == 10 and is_equal_approx(even_forest[2], 1.0),
		"even：森でも重さ 10・速さ 1（地形の重さで遅くしない）")
	var fast_grass := _cell(sim, "hk_fast", 3)
	_check(fast_grass[1] == 5, "terrains の cost_mul を重さに掛ける（%d）" % fast_grass[1])
	_check(_cell(sim, "hk_fast", 20)[0] == 0, "terrains の enter false で入れない")
	var tag_forest := _cell(sim, "hk_tag", 20)
	_check(is_equal_approx(tag_forest[2], 1.5), "印の後に地形の id の指定も掛ける（%.2f）" % tag_forest[2])
	var foot := _make(data, {}, "foot")
	_check(not foot.move_ids.has("hk_even"), "戦場に move_types が無ければ今までどおり")

	var many := {}
	for k in 45:
		many["hk_%02d" % k] = {"name": str(k), "even": true}
	var big := _make(data, many, "hk_00")
	_check(big.move_ids.size() == BattleSim.MAX_MOVE_TYPES and BattleSim.MAX_MOVE_TYPES == 40, "追加の動き方は 40 個まで（%d）" % big.move_ids.size())
	# 途中保存：追加の動き方が 6 個より多くても保存して戻せる（C++ の検査を 40 に上げた）。
	var saved := _make(data, many, "hk_00")
	var again := _make(data, many, "hk_00")
	var ready := saved.prepare_checkpoint() and again.prepare_checkpoint()
	for i in 30:
		saved.step()
	var bytes := saved.capture_checkpoint() if ready else PackedByteArray()
	_check(not bytes.is_empty() and again.restore_checkpoint(bytes) and again.tick == saved.tick,
		"動き方が 40 個でも途中保存から戻せる")
	print("check_issue_1940_move_type_terrains: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
