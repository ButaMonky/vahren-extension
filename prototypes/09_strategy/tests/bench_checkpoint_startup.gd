# 戦闘中セーブの準備、初回表示、保存と書き込みを同じ地図・編成で測る。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const Loader := preload("res://scripts/data_loader.gd")
const SEED := 453
const MAP_FILE := "user://checkpoint-startup-bench.json"

var _bridge: Node


# 通常のF5と同じBridgeへ渡し、記録作成だけをその中で計時する。
class TimedCheckpoint:
	var source
	var elapsed_ms := 0.0
	var tick: int:
		get: return source.tick
	var winner: int:
		get: return source.winner
	var checkpoint_problem: String:
		get: return source.checkpoint_problem

	func capture_checkpoint() -> PackedByteArray:
		var start := Time.get_ticks_usec()
		var bytes: PackedByteArray = source.capture_checkpoint()
		elapsed_ms = (Time.get_ticks_usec() - start) / 1000.0
		return bytes


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var headed := DisplayServer.get_name() != "headless"
	if headed:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var repeats := 5
	var sizes := [96, 512]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("453-repeats="):
			repeats = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("453-side="):
			sizes = [int(arg.get_slice("=", 1))]
	var timings: Array = []
	_bridge = root.get_node("Bridge")
	var save_path: String = _bridge.save_path(0)
	if FileAccess.file_exists(save_path):
		push_error("空の計測用プロフィールが必要です。")
		quit(1)
		return
	for side in sizes:
		_write_map(side)
		var warmups := 0 if headed else 1
		for i in range(repeats + warmups):
			var result := await _sample(side, headed)
			if result.is_empty():
				quit(1)
				return
			if i >= warmups:
				timings.append(result)
			DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(MAP_FILE)
	_bridge.core = null
	_bridge.battle_request.clear()
	print("CHECKPOINT_BENCH ", JSON.stringify({"headed": headed, "samples": timings}))
	quit(0)


func _write_map(side: int) -> void:
	var raw := Map.blank_dict(side, side)
	raw.name = "計測用の河原"
	raw.terrain_palette = {"g": "dirt", "w": "water"}
	raw.variation_seed = SEED
	raw.terrain[side / 2] = "g".repeat(side - 16) + "w".repeat(16)
	for i in 64:
		raw.objects.append({"id": "scenery_tree_round", "x": 6 + i % 8 * 3, "y": 6 + i / 8 * 3})
	var file := FileAccess.open(MAP_FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()


func _sample(side: int, headed: bool) -> Dictionary:
	var core = StrategyData.make_core()
	core.new_game(SEED)
	_bridge.core = core
	_bridge.battle_request = {"attack": {"from": "測定用1", "to": "測定用2"},
		"stage": {"map": ProjectSettings.globalize_path(MAP_FILE), "_seed": SEED, "squads": [
			{"team": 0, "leader": "soldier", "x": 6.0, "y": 6.5, "facing": [1, 0],
				"troops": [{"type": "soldier", "count": 15}], "hold": true},
			{"team": 1, "leader": "soldier", "x": side - 6.0, "y": side - 6.5, "facing": [-1, 0],
				"troops": [{"type": "soldier", "count": 15}], "hold": true},
		]}}
	var battle: Node
	var sim
	var started := Time.get_ticks_usec()
	var prepare_ms: float
	var ready_ms: float
	var presentation_ms: Variant = null
	if headed:
		battle = load("res://scenes/main.tscn").instantiate()
		root.add_child(battle)
		battle.paused = true
		sim = battle.sim
		prepare_ms = battle._save_prepare_ms
		ready_ms = (Time.get_ticks_usec() - started) / 1000.0
		await RenderingServer.frame_post_draw
		presentation_ms = (Time.get_ticks_usec() - started) / 1000.0
	else:
		sim = ActiveBattle.make_sim(Loader.load_all(_bridge.battle_request.stage), SEED)
		var preparing := Time.get_ticks_usec()
		if not sim.prepare_checkpoint():
			push_error(sim.checkpoint_problem)
			return {}
		prepare_ms = (Time.get_ticks_usec() - preparing) / 1000.0
		ready_ms = (Time.get_ticks_usec() - started) / 1000.0
	if sim.n != 32 or sim.map.width != side or sim.map.objects.size() < 64:
		if battle != null:
			battle.queue_free()
		return {}
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	for i in 3:
		sim.step()
	var checkpoint := TimedCheckpoint.new()
	checkpoint.source = sim
	var file_path: String = _bridge.save_path(0)
	var sample := {"side": side, "prepare_ms": prepare_ms, "ready_ms": ready_ms, "frame_ms": presentation_ms}
	for phase: String in ["first", "repeat"]:
		started = Time.get_ticks_usec()
		if not _bridge.save_active_battle(checkpoint, SEED, {"x": 10, "y": 10, "zoom": 0, "speed": 0}):
			push_error(_bridge.save_problem)
			if battle != null:
				battle.queue_free()
			return {}
		var total_ms := (Time.get_ticks_usec() - started) / 1000.0
		sample[phase] = {"capture_ms": checkpoint.elapsed_ms,
			"encode_write_ms": total_ms - checkpoint.elapsed_ms, "total_ms": total_ms}
	sample["bytes"] = FileAccess.get_file_as_bytes(file_path).size()
	if battle != null:
		battle.queue_free()
		await process_frame
	return sample
