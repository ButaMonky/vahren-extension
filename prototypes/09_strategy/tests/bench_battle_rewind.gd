# 戦闘の巻き戻し（#1427 段階①）の重さを測る。合否は付けず、記録1回・復元1回の時間と1件の大きさを表示する。
#   bench_coalition_battle.gd と同じ作品（128×108 の平地、両軍120部隊×8体）を always_record で動かす。
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

const SQUADS_PER_SIDE := 120
const TROOPS := 7
const SEED := 621
const WARMUP := 300
const ROUNDS := 20


func _initialize() -> void:
	var data := DataLoader.load_all()
	var version := Engine.get_version_info()
	print("Godot %s / %s / %s" % [version.string, OS.get_name(), OS.get_processor_name()])
	var rules: Dictionary = data.rules.duplicate(true)
	rules["battle_rewind"] = {"always_record": true}
	var sim := _new_battle(data, rules)
	var plain := _new_battle(data, data.rules)
	var started := Time.get_ticks_usec()
	for i in WARMUP:
		plain.step()
	var plain_us := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	for i in WARMUP:
		sim.step()
	var recorded_us := Time.get_ticks_usec() - started
	print("ユニット %d、部隊 %d、%d 刻み：記録なし %.1f ms、記録あり（毎秒） %.1f ms" % [sim.n, sim.squad_n, WARMUP,
		plain_us / 1000.0, recorded_us / 1000.0])
	var capture_us := 0
	var size := 0
	for i in ROUNDS:
		var t0 := Time.get_ticks_usec()
		var core: PackedByteArray = sim.native.capture_checkpoint()
		capture_us += Time.get_ticks_usec() - t0
		size = core.size()
	var restore_us := 0
	for i in ROUNDS:
		for k in 31:
			sim.step()
		var t0 := Time.get_ticks_usec()
		var seconds := 0
		if sim.request_rewind(1):
			seconds = sim._apply_rewind_request()
		restore_us += Time.get_ticks_usec() - t0
		sim._rewind.used = 0
		sim._rewind_block_until = 0
		if seconds == 0:
			print("巻き戻せなかった回があります（%s）" % sim._rewind.last_cut)
	print("1件の大きさ %d バイト（%.2f MB）、記録 %d 件で %.2f MB" % [size, size / 1048576.0, sim._rewind.records.size(),
		sim._rewind.total_bytes / 1048576.0])
	print("記録1回 %.2f ms、巻き戻し1回（復元と取り直し） %.2f ms（各 %d 回の平均）" % [capture_us / 1000.0 / ROUNDS,
		restore_us / 1000.0 / ROUNDS, ROUNDS])
	quit(0)


func _new_battle(data: Dictionary, rules: Dictionary) -> BattleSim:
	var map_data := BattleMap.blank_dict(128, 108)
	map_data.deploy = [
		{"role": "attack", "dir": "west", "team": 0, "rect": [[4, 4], [53, 103]]},
		{"role": "defend", "team": 1, "rect": [[74, 4], [123, 103]]},
	]
	var squads: Array[Dictionary] = []
	for team in 2:
		for slot in SQUADS_PER_SIDE:
			squads.append({"team": team, "leader": "knight", "troops": [{"type": "soldier", "count": TROOPS}]})
	var stage := {"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}}, "squads": squads}
	var map := BattleMap.new()
	map.setup(map_data, data.terrains, data.rules, data.objects)
	var sim := BattleSim.new()
	sim.setup(map, stage, data.units, rules, SEED, [], data.effects, data.move_types)
	return sim
