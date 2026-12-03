# 戦場を移った後で保存し、次の移動と以前の戦場へ戻る操作を確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const RIVER_MAP := "maps/st_field.json"
const FIELD_MAP := "maps/town_workshop.json"

var _data := {}
var _good := 0
var _bad := 0


func _initialize() -> void:
	_data = Loader.load_all()
	_run()
	print("地図切替後の復元　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad != 0))


func _fixture(with_structure := false, different_river := false) -> Sim:
	var raw := Map.blank_dict(12, 8)
	raw.name = "開始地点"
	if with_structure:
		raw.objects = [{"id": "checkpoint_gate", "x": 6, "y": 5}]
	var definitions: Dictionary = _data.objects.duplicate()
	definitions.checkpoint_tree = {"hp": 25, "burnable": true, "scenery": true, "passable": true}
	definitions.checkpoint_gate = {"hp": 50, "passable": false, "siege_target": true}
	var board := Map.new()
	board.setup(raw, _data.terrains, _data.rules, definitions)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 9.5, "y": 6.5, "facing": [-1, 0], "troops": [], "hold": true},
	], "events": [
		{"when": {"type": "time", "t": 0.1}, "do": [{"type": "switch_map", "map": RIVER_MAP, "delay": 0.1}]},
		{"when": {"type": "time", "t": 0.2}, "do": [{"type": "switch_map", "map": FIELD_MAP, "delay": 0.9, "mode": "arrive"}]},
	]}
	var sim := Sim.new()
	sim.setup(board, stage, _data.units, _data.rules, 105, [], _data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var river := Map.blank_dict(14, 9)
	river.name = "渡った河原"
	river.variation_seed = 88
	river.terrain_palette = {"g": "grass", "w": "water"}
	for y in 9:
		river.height[y] = "04".repeat(14)
	river.terrain[4] = "ggw" + "g".repeat(11)
	river.objects = [{"id": "checkpoint_tree", "x": 7, "y": 5}]
	river.zones = [{"effect": "burn", "shape": "circle", "center": [7.5, 5.5], "radius": 0.1}]
	if different_river:
		river.height[1] = "05".repeat(14)
	var field := Map.blank_dict(10, 7)
	field.name = "到着した平原"
	field.deploy = [{"name": "青到着", "role": "arrive", "team": 0, "rect": [[4, 2], [6, 4]]}]
	sim.stage_events.maps = {RIVER_MAP: river, FIELD_MAP: field}
	sim.stage_events.gimmick_files = {RIVER_MAP: [
		{"name": "切替先の増水", "tracks": [{"type": "flood", "t0": 0.0, "t1": 0.5, "rise": 2,
			"area": [[2, 3], [7, 6]], "terrain": "poison"}]},
		{"name": "切替先の条件", "trigger": {"lua": "return battle_tick() >= 18"}, "tracks": []},
	], FIELD_MAP: []}
	return sim


func _run() -> void:
	var original := _fixture()
	var fresh := _fixture()
	var different := _fixture(false, true)
	if not _check(original.prepare_checkpoint() and fresh.prepare_checkpoint() and different.prepare_checkpoint(),
			"最初の戦場から復元準備ができる"):
		return
	_advance(original, 4)
	var first := original.capture_checkpoint()
	var old: Dictionary = bytes_to_var(first.slice(0, first.size() - 32))
	old.version = 3
	old.erase("route")
	old.erase("effect_names")
	old.erase("destinations")
	_check(fresh.restore_checkpoint(_pack(old)) and _same(original, fresh), "切替前の版3と予約を復元できる")
	_advance(original, 14)
	_check(original.map_switches == 1 and original.map.name == "渡った河原" and original.tick == 14
		and original.map.terrain.count("poison") > 0 and original.scenery.list[0].hp < 25.0
		and original.stage_events._scheduled[0][0] == 33 and original.gimmicks._pending.size() == 1,
		"通常の切替で河原へ移り、増水・燃焼・次の切替予約が動いている")
	var river := original.capture_checkpoint()
	if not _check(not river.is_empty(), "河原で戦闘を保存できる"):
		return
	var damaged: Dictionary = bytes_to_var(river.slice(0, river.size() - 32))
	damaged.native = PackedByteArray([1, 2, 3])
	_check(not fresh.restore_checkpoint(_pack(damaged)) and fresh.map.name == "開始地点"
		and fresh.capture_checkpoint() == first, "別の地図のC++記録が壊れても、開いている地図と予約はそのまま")
	if not _check(fresh.restore_checkpoint(river),
			"河原の記録を最初の地図から別戦闘へ復元"):
		return
	_check(_same(original, fresh) and fresh.view_events.is_empty() and fresh.gimmicks.flooded_recent.is_empty(),
		"時刻・増水・景観・次の予約を戻し、過去の切替としぶきを通知しない")
	var different_before := different.capture_checkpoint()
	_check(not different.restore_checkpoint(river) and different.capture_checkpoint() == different_before,
		"切替先の地図だけ変えた別戦闘は拒否し、その状態を守る")
	_check_invalid(fresh, river)
	var same := true
	var switches: Array[int] = []
	for tick in range(15, 36):
		original.view_events.clear()
		fresh.view_events.clear()
		original.step()
		fresh.step()
		same = same and _same(original, fresh)
		for notice: Dictionary in fresh.view_events:
			if notice.type == "switch_done":
				switches.append(tick)
	_check(same and switches == [33] and fresh.map.name == "到着した平原" and fresh.map_switches == 2
		and fresh.stage_events._scheduled.is_empty(), "18刻みの条件と33刻みの再切替が保存前の進行と一致")
	var field := original.capture_checkpoint()
	_check(not field.is_empty() and fresh.restore_checkpoint(first) and fresh.map_switches == 0
		and fresh.map.name == "開始地点" and fresh.tick == 4,
		"二度切り替えた戦闘から最初の地図へ戻れる")
	_check(fresh.restore_checkpoint(field) and _same(original, fresh),
		"最初の地図から二度先の地図を直接復元できる")
	_check(fresh.restore_checkpoint(river) and fresh.tick == 14 and fresh.map_switches == 1
		and fresh.map.name == "渡った河原" and fresh.view_events.is_empty(),
		"二度先の地図から途中の河原へも戻れる")
	_advance(fresh, original.tick)
	_check(_same(original, fresh), "同じ予約から同じ最終状態に戻る")
	var with_structure := _fixture(true)
	if _check(with_structure.prepare_checkpoint(), "耐久建物のある開始地点の保存は従来どおり準備できる"):
		_advance(with_structure, 14)
		_check(with_structure.capture_checkpoint().is_empty() and with_structure.checkpoint_problem.contains("耐久"),
			"初期の耐久建物を持ち越す切替は理由を示して拒否")


func _advance(sim: Sim, tick: int) -> void:
	while sim.tick < tick:
		sim.step()


func _same(a: Sim, b: Sim) -> bool:
	return a.tick == b.tick and a.map.name == b.map.name and a.map_switches == b.map_switches \
		and a.map.heights == b.map.heights and a.map.terrain == b.map.terrain and a.effect_names == b.effect_names \
		and a.capture_checkpoint() == b.capture_checkpoint() and a.native.capture_checkpoint() == b.native.capture_checkpoint()


func _check_invalid(sim: Sim, record: PackedByteArray) -> void:
	var state: Dictionary = bytes_to_var(record.slice(0, record.size() - 32))
	state.route[0][0] = "maps/unlisted.json"
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == record,
		"宣言していない地図に置き換えた記録を拒否")
	state = bytes_to_var(record.slice(0, record.size() - 32))
	state.route[0][0] = FIELD_MAP
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == record,
		"後から行くはずの別の地図に置き換えた記録を拒否")
	state = bytes_to_var(record.slice(0, record.size() - 32))
	state.destinations = PackedByteArray()
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == record,
		"切替先の地形定義の照合値が違う記録を拒否")
	state = bytes_to_var(record.slice(0, record.size() - 32))
	state.native = PackedByteArray([1, 2, 3])
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == record,
		"C++記録が壊れていても実行中の戦場を保つ")


func _pack(state: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(state)
	bytes.append_array(Sim._checkpoint_hash(bytes))
	return bytes


func _check(condition: bool, label: String) -> bool:
	if condition:
		_good += 1
	else:
		_bad += 1
		print("NG: " + label)
	return condition
