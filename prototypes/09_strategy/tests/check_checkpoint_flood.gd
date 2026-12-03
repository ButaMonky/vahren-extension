# 同じ刻みから氾濫の順番と地図・戦闘が続くことを調べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const RIVER := Vector2i(2, 4)
const BANK := Vector2i(3, 4)
const UPLAND := Vector2i(11, 4)

var _data := {}
var _success := 0
var _failure := 0


func _initialize() -> void:
	_data = Loader.load_all()
	_run()
	print("氾濫の途中復元　成功 %d、失敗 %d" % [_success, _failure])
	quit(int(_failure != 0))


func _fixture(with_flood := true) -> Sim:
	var raw := Map.blank_dict(14, 10)
	raw.terrain_palette = {"g": "grass", "w": "water"}
	for y in 10:
		raw.height[y] = "28".repeat(14)
	for y in range(2, 8):
		raw.height[y] = "28".repeat(2) + "04".repeat(2) + "05".repeat(2) + "06".repeat(2) + "07".repeat(2) + "28".repeat(4)
	raw.terrain[RIVER.y] = "ggw" + "g".repeat(11)
	var terrains: Dictionary = _data.terrains.duplicate()
	terrains.checkpoint_deep = {"name": "試験の深瀬", "passable": false, "liquid": true, "move_cost": 25}
	var board := Map.new()
	board.setup(raw, terrains, _data.rules, _data.objects)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 12.5, "y": 8.5, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var gimmicks := [
		{"name": "川の増水", "tracks": [{"type": "flood", "t0": 1.0, "t1": 3.0, "rise": 3,
			"area": [[2, 2], [8, 7]], "terrain": "checkpoint_deep"}]},
		{"name": "新しく水とつながった奥", "trigger": {"lua": "return battle_tick() >= 65"},
			"tracks": [{"type": "flood", "t0": 0.0, "t1": 1.2, "rise": 3, "ease": "inout",
				"area": [[4, 4], [9, 7]], "terrain": "shallow"}]},
	] if with_flood else []
	var sim := Sim.new()
	sim.setup(board, stage, _data.units, _data.rules, 513, gimmicks, _data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _run() -> void:
	var a := _fixture()
	var b := _fixture()
	var ready := a.prepare_checkpoint() and b.prepare_checkpoint()
	for i in 20:
		a.step()
	_check(a.map.h_at(RIVER) == 4 and a.map.effective_terrain_at(BANK) == "grass"
		and a.gimmicks._floods[0].done.is_empty() and a.gimmicks._pending.size() == 1,
		"増水前の乾いた岸とLua条件の待機を再現")
	var dry := a.capture_checkpoint()
	_advance(a, 78)
	var flooded_regions: PackedInt32Array = a.native.get_regions(0)
	var wet := _extent(a)
	_check(wet > 1 and a.map.h_at(RIVER) > 4 and a.map.effective_terrain_at(BANK) == "checkpoint_deep"
		and flooded_regions[a.map.idx(BANK)] < 0 and a.map.effective_terrain_at(UPLAND) == "grass",
		"水面と岸の通行が変わり、範囲外は乾いたまま")
	_check(a.gimmicks._floods.size() == 2 and a.gimmicks._pending.is_empty()
		and not a.gimmicks._floods[1].surface.is_empty(), "初期地図では液体のない範囲で、後のLua氾濫が一度発火")
	var river_level: Array = a.gimmicks._floods[0].levels[2]
	var late_level: Array = a.gimmicks._floods[1].levels[0]
	_check(river_level.any(func(cell: int) -> bool: return late_level.has(cell)), "最初と後発の氾濫に重なるマスがある")
	if not _check(ready and not dry.is_empty(), "乾いた時点を含めて洪水の地図を保存できる"):
		return
	var active := a.capture_checkpoint()
	if not _check(not active.is_empty() and b.restore_checkpoint(active), "拡大中の二つの氾濫を別インスタンスへ復元"):
		return
	_check(_same_state(a, b) and b.native.get_regions(0) == flooded_regions
		and b.gimmicks.flooded_recent.is_empty() and b.gimmicks.changed.is_empty(),
		"水面・地形・通行・再開直後の状態が一致し、古いしぶきを通知しない")
	_check_invalid(b, active)
	a.gimmicks.flooded_recent.clear()
	a.gimmicks.changed.clear()
	a.step()
	b.step()
	_check(_same_state(a, b) and a.gimmicks.flooded_recent == b.gimmicks.flooded_recent,
		"次の刻みで浸水順と地面の更新が一致")
	var same := true
	var new_splashes := 0
	for i in range(79, 113):
		a.gimmicks.flooded_recent.clear()
		b.gimmicks.flooded_recent.clear()
		a.step()
		b.step()
		same = same and _same_state(a, b) and a.gimmicks.flooded_recent == b.gimmicks.flooded_recent
		new_splashes += b.gimmicks.flooded_recent.size()
	var final_extent := _extent(b)
	_check(same and final_extent > wet and new_splashes > 0 and b.gimmicks._floods.size() == 2,
		"最後まで元と同じ順で拡大し、条件を再発火しない")
	if not _check(b.restore_checkpoint(dry) and _extent(b) == 1 and b.map.h_at(RIVER) == 4
			and b.native.get_regions(0)[b.map.idx(BANK)] >= 0 and b.gimmicks._pending.size() == 1,
			"拡大後に早い記録を読み戻すと水面が小さくなり、岸と通行が元へ戻る"):
		return
	_advance(b, a.tick)
	_check(_same_state(a, b) and _extent(b) == final_extent and b.gimmicks._floods.size() == 2,
		"乾いた記録からもう一度、同じ水位・浸水範囲に到達")
	_check_old_record()


func _advance(sim: Sim, tick: int) -> void:
	while sim.tick < tick:
		sim.step()


func _extent(sim: Sim) -> int:
	return sim.map.terrain.count("checkpoint_deep") + sim.map.terrain.count("shallow") + sim.map.terrain.count("water")


func _same_state(a: Sim, b: Sim) -> bool:
	return a.map.terrain == b.map.terrain and a.map.heights == b.map.heights \
		and a.native.capture_checkpoint() == b.native.capture_checkpoint() \
		and a.capture_checkpoint() == b.capture_checkpoint()


func _check_invalid(sim: Sim, checkpoint: PackedByteArray) -> void:
	var state: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.floods[0].levels[0][0] = sim.map.width * sim.map.height
	state.height[0] += 1
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == checkpoint,
		"地図外へ浸水する壊れた順番を拒否し、現在の盤面を保持")
	state = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.floods[0].done[0] = state.floods[0].levels[0].size() + 1
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == checkpoint,
		"段の先を指す進捗を拒否し、現在の盤面を保持")
	state = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.floods.pop_back()
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == checkpoint,
		"開始済みの台本から消えた洪水を拒否し、現在の盤面を保持")


func _check_old_record() -> void:
	var a := _fixture(false)
	var b := _fixture(false)
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "旧版対象の地図を用意"):
		return
	a.step()
	var checkpoint := a.capture_checkpoint()
	var old: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	old.version = 2
	old.erase("floods")
	_check(b.restore_checkpoint(_pack(old)) and _same_state(a, b), "氾濫のない旧版記録を読み戻せる")


func _pack(state: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(state)
	bytes.append_array(Sim._checkpoint_hash(bytes))
	return bytes


func _check(condition: bool, label: String) -> bool:
	if condition:
		_success += 1
	else:
		_failure += 1
		print("NG: " + label)
	return condition
