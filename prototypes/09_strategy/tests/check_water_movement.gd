# 標準の水を通常の戦闘で渡り、作者が指定した水や動き方も確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const MOVES := ["foot", "fly", "horse", "aquatic"]
const WIDTH := 40
const HEIGHT := 12
const START := 3.5
const GOAL := 36.5
const WATER_START := 12
const WATER_END := 28
const MIN_SAMPLES := 5

var _ok := 0
var _ng := 0


func _initialize() -> void:
	var data := Loader.load_all()
	_check(data.terrains.water.passable and data.terrains.water.move_cost == 20, "標準の水は通れて重さ20")
	var normal := _run_battle(data, {})
	for i in MOVES.size():
		var report := _speeds(normal[i], MOVES[i])
		_check(report.x > 0.0 and report.y > 0.0 and report.z > 0.0,
			"%sで平地から水を渡り、反対側の平地へ着く" % MOVES[i])
		if report.x > 0.0:
			var expected := float([0.5, 1.0, 0.5, 2.0][i])
			_check(absf(report.y / report.x - expected) < 0.02, "水での移動速度が%sの設定通り" % MOVES[i])
			_check(absf(report.z / report.x - 1.0) < 0.02, "渡った後は%sの陸上速度に戻る" % MOVES[i])
	var special := _run_battle(data, {"cost": null})
	var custom_foot := _speeds(special[0], "歩き（作者が通行を禁止）")
	_check(custom_foot.x > 0.0 and custom_foot.y == 0.0 and custom_foot.z == 0.0
		and float(special[0].last_x) < WATER_START, "作者が通行を禁止した水を歩兵は渡らない")
	var custom_aquatic := _speeds(special[3], "水上歩行（作者が通行を禁止）")
	_check(custom_aquatic.x > 0.0 and custom_aquatic.z > 0.0
		and absf(custom_aquatic.y / custom_aquatic.x - 4.0) < 0.03,
		"水上歩行の個別指定で通行禁止を越え、元の速度倍率も保つ")
	print("水を渡る試験　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _run_battle(data: Dictionary, water: Dictionary) -> Array[Dictionary]:
	var raw := Map.blank_dict(WIDTH, HEIGHT)
	raw.terrain_palette = {"g": "grass", "w": "water"}
	raw.terrain = []
	for y in HEIGHT:
		raw.terrain.append("g".repeat(WATER_START) + "w".repeat(WATER_END - WATER_START) + "g".repeat(WIDTH - WATER_END))
	if not water.is_empty():
		raw.terrain_overrides = {"water": water}
	var map := Map.new()
	map.setup(raw, data.terrains, data.rules, data.objects)
	var squads: Array[Dictionary] = []
	var defs := {}
	for i in MOVES.size():
		var move := String(MOVES[i])
		var def := {"move": move, "hp": 500, "atk": 0, "ranged": true, "range": 0, "radius": 0.22, "speed": 3.0}
		defs[move] = def
		squads.append({"leader": move, "team": 0, "x": START, "y": 1.5 + i * 2.0, "facing": [1, 0], "troops": []})
	defs["opponent"] = (defs.foot as Dictionary).merged({"speed": 0.0}, true)
	squads.append({"leader": "opponent", "team": 1, "x": GOAL, "y": 10.5, "facing": [-1, 0], "troops": []})
	var sim := Sim.new()
	sim.setup(map, {"squads": squads}, defs, data.rules, 427, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var measurements: Array[Dictionary] = []
	for i in MOVES.size():
		sim.order_move(sim.stage_squad_ids[i], Vector2(GOAL, squads[i].y))
		measurements.append({"speed": [0.0, 0.0, 0.0], "samples": [0, 0, 0], "last_x": START})
	for k in 950:
		var previous := sim.pos.duplicate()
		sim.step()
		for i in MOVES.size():
			var id: int = sim.squad_leader[sim.stage_squad_ids[i]]
			var x0: float = previous[id].x
			var position: Vector2 = sim.pos[id]
			measurements[i].last_x = position.x
			var band := _band(x0)
			if band < 0 or band != _band(position.x):
				continue
			measurements[i].speed[band] += previous[id].distance_to(position) / sim.dt
			measurements[i].samples[band] += 1
	return measurements


# 境目と到着間際は除き、一定速度で進む区間だけを比べる。
func _band(x: float) -> int:
	if x > 6 and x < 10:
		return 0
	if x > 15 and x < 25:
		return 1
	if x > 30 and x < 34:
		return 2
	return -1


func _speeds(samples: Dictionary, label: String) -> Vector3:
	var speeds := Vector3.ZERO
	for i in 3:
		if samples.samples[i] >= MIN_SAMPLES:
			speeds[i] = samples.speed[i] / float(samples.samples[i])
	print("%s: 平地 %.3f / 水 %.3f / 渡った後 %.3f マス/秒、最終x %.3f" %
		[label, speeds.x, speeds.y, speeds.z, samples.last_x])
	return speeds


func _check(ok: bool, description: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
