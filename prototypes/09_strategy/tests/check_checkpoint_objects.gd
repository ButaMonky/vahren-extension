# 耐久物の足場と、景観の独立した着火・破壊が保存した刻みから続くことを調べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const GATE := Vector2i(7, 5)
const SEED := 444

var _data := {}
var _success := 0
var _failure := 0


func _initialize() -> void:
	_data = Loader.load_all()
	_run()
	print("耐久物の途中復元　成功 %d、失敗 %d" % [_success, _failure])
	quit(int(_failure != 0))


func _fixture(with_objects := true) -> Sim:
	var raw := Map.blank_dict(16, 12)
	raw.terrain_palette = {"g": "grass", "m": "magma"}
	raw.terrain_overrides = {"magma": {"passable": true}}
	raw.terrain[GATE.y] = "g".repeat(GATE.x) + "m" + "g".repeat(15 - GATE.x)
	raw.variation_seed = 782
	if with_objects:
		raw.objects = [
			{"id": "test_gate", "x": GATE.x, "y": GATE.y, "team": 0, "event_name": "gate"},
			{"id": "test_wood", "x": 10, "y": 3, "event_name": "first_tree"},
			{"id": "test_wood", "x": GATE.x, "y": GATE.y, "dx": 0.3, "event_name": "next_tree"},
		]
		raw.zones = [{"effect": "burn", "shape": "circle", "center": [10.5, 3.5], "radius": 0.1}]
	var defs: Dictionary = _data.objects.duplicate()
	defs.test_gate = {"hp": 45, "passable": true, "walkable": true, "height": 3, "gate": "own",
		"siege_target": true, "transitions": {"broken": "test_rubble"}}
	defs.test_rubble = {"passable": true}
	defs.test_wood = {"hp": 25, "passable": false, "scenery": true, "burnable": true,
		"transitions": {"burning": "test_wood_burning", "broken": "test_stump"}}
	defs.test_wood_burning = {"hp": 70, "passable": false, "scenery": true, "burnable": true,
		"transitions": {"broken": "test_stump"}}
	defs.test_stump = {"passable": true}
	var board := Map.new()
	board.setup(raw, _data.terrains, _data.rules, defs)
	var unit := {"hp": 1000, "atk": 0, "move": "foot", "range": 0.0, "ranged": true, "speed": 0.0, "radius": 0.25}
	var stage := {"squads": [
		{"team": 0, "leader": "fixture", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "fixture", "x": 14.5, "y": 10.5, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var gimmicks := [
		{"tracks": [{"type": "hazard", "shape": "circle", "center": [7.5, 5.5], "radius": 0.1,
			"t0": 0.1, "t1": 1.4, "dps": 150.0}]},
		{"trigger": {"lua": "return battle_tick() >= 3"}, "tracks": [{"type": "hazard", "shape": "circle",
			"center": [10.5, 3.5], "radius": 0.1, "t0": 0.0, "t1": 1.4, "dps": 1.0}]},
	]
	var sim := Sim.new()
	sim.setup(board, stage, {"fixture": unit}, _data.rules, SEED, gimmicks, _data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _run() -> void:
	var original := _fixture()
	var restarted := _fixture()
	var damaged_gate := _fixture()
	var ready := original.prepare_checkpoint() and restarted.prepare_checkpoint() and damaged_gate.prepare_checkpoint()
	_check(original.structures.list.size() == 1 and original.scenery.list.size() == 2
		and original.map.gate_mode(original.structures.list[0].ob) == "own",
		"陣営専用の耐久門と、別の体力を持つ同種の木2本を用意")
	var gate: Dictionary = original.structures.list[0]
	var first: Dictionary = original.scenery.list[0]
	var second: Dictionary = original.scenery.list[1]
	var cell := original.map.idx(GATE)
	while gate.state == "normal" and original.tick < 35:
		original.step()
	_check(gate.state == "damaged" and original.map.obj_walk[cell] == 1 and first.ob.id == "test_wood_burning"
		and second.hp == second.max_hp, "門の傷と燃える木があり、足場が次の木を守る")
	var damaged_checkpoint := original.capture_checkpoint() if ready else PackedByteArray()
	if ready and _check(damaged_gate.restore_checkpoint(damaged_checkpoint), "損傷している門を復元"):
		_check(_same_state(original, damaged_gate) and damaged_gate.view_events.is_empty(),
			"門の所属・通行・部隊と燃焼中の木を通知なしで復元")
	while gate.state != "broken" and original.tick < 45:
		original.step()
	if not _check(gate.state == "broken" and gate.ob.id == "test_rubble"
			and original.map.obj_walk[cell] == 0 and original.scenery._ignite.has(1)
			and original.scenery._burning.has(0) and not original.scenery._hazards.is_empty(),
			"崩落と歩行面の消失、燃焼と次の着火予約、景観用の範囲判定を同じ刻みで確認"):
		return
	if not _check(ready, "耐久建物・景観のある地図を途中保存の対象にする"):
		return
	var checkpoint := original.capture_checkpoint()
	if not _check(not checkpoint.is_empty() and restarted.restore_checkpoint(checkpoint), "別の戦闘へ復元"):
		return
	_check(_same_state(original, restarted) and restarted.view_events.is_empty()
		and restarted.object_cells_changed.is_empty(), "初期の物・部隊番号と保存時の物・地面が同じで、過去の通知を送らない")
	_check_damaged_record(restarted, checkpoint, damaged_checkpoint)
	original.view_events.clear()
	restarted.view_events.clear()
	original.step()
	restarted.step()
	_check(_same_state(original, restarted) and second.get("life_state") == "burning"
		and restarted.view_events.size() == 1 and restarted.view_events[0].state == "burning",
		"次の刻みで予約された別の木が一度だけ同じ燃焼速度で着火")
	var stable := true
	var new_breaks: Array[String] = []
	for i in 400:
		original.view_events.clear()
		restarted.view_events.clear()
		original.step()
		restarted.step()
		stable = stable and _same_state(original, restarted)
		for notice: Dictionary in restarted.view_events:
			if notice.state == "broken" and notice.type == "scenery_state":
				new_breaks.append(String(notice.ob.event_name))
	_check(stable and first.hp == 0.0 and second.hp == 0.0 and first.ob.id == "test_stump"
		and second.ob.id == "test_stump", "燃料の残量から燃え尽き、両方が同じ足場と通行の切り株になる")
	_check(new_breaks.size() == 2 and new_breaks.has("first_tree") and new_breaks.has("next_tree"),
		"燃え尽きの通知は木ごとに一度だけ出る")
	_check_old_record()


func _same_state(a: Sim, b: Sim) -> bool:
	return a.native.capture_checkpoint() == b.native.capture_checkpoint() \
		and a.capture_checkpoint() == b.capture_checkpoint() and a.map.obj_walk == b.map.obj_walk \
		and a.map.blocked == b.map.blocked and a.map.obj_add == b.map.obj_add


func _check_damaged_record(sim: Sim, checkpoint: PackedByteArray, damaged_checkpoint: PackedByteArray) -> void:
	var state: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.objects[0][1] = "test_wood"
	state.height[0] += 1
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == checkpoint,
		"初期の耐久物番号と矛盾する記録を拒否し、開いている戦闘を保持")
	state = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.scenery.hp[0] = -1.0
	_check(not sim.restore_checkpoint(_pack(state)) and sim.capture_checkpoint() == checkpoint,
		"不正な景観の体力を拒否し、開いている戦闘を保持")
	var earlier: Dictionary = bytes_to_var(damaged_checkpoint.slice(0, damaged_checkpoint.size() - 32))
	state = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	state.native = earlier.native
	state.height[0] += 1
	_check(not sim.restore_checkpoint(_pack(state)) and sim.checkpoint_problem.contains("部隊と耐久物")
		and sim.capture_checkpoint() == checkpoint,
		"C++側だけ門が崩落前の記録を拒否し、開いている戦闘を保持")


func _check_old_record() -> void:
	var a := _fixture(false)
	var b := _fixture(false)
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "旧版対象の盤面を用意"):
		return
	a.step()
	var checkpoint := a.capture_checkpoint()
	var old: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	old.version = 1
	old.erase("scenery")
	old.erase("structures")
	_check(b.restore_checkpoint(_pack(old)) and _same_state(a, b), "物のない戦闘は旧版の記録も読み戻せる")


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
