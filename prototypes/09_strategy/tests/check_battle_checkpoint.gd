# 完了刻みを別の戦闘へ引き継ぎ、同じ次の一刻みに進める。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BRIDGE := Vector2i(13, 10)
const SEED := 175
const NEXT_MAP := "maps/st_field.json"

var _ok := 0
var _ng := 0
var _data := {}


func _initialize() -> void:
	if _check(Sim.new().has_method("capture_checkpoint") and Sim.new().has_method("restore_checkpoint")
			and ClassDB.class_has_method("BattleNative", "capture_checkpoint"), "戦闘状態を保存して読み戻す入口"):
		_data = Loader.load_all()
		_check_recovery()
	print("戦闘の途中復元　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _fixture(seed := SEED, changed := "") -> Sim:
	var map_doc := Map.blank_dict(16, 12)
	for y in 12:
		map_doc.height[y] = "40".repeat(16)
	map_doc.objects = [{"id": "bridge_wood", "x": BRIDGE.x, "y": BRIDGE.y, "event_name": "audit_bridge"}]
	var mover := {"hp": 1000, "atk": 0, "move": "foot", "range": 0, "ranged": true, "radius": 0.25, "speed": 2.0}
	var archer := {"hp": 100, "atk": 20, "move": "foot", "range": 5, "radius": 0.25, "speed": 0.0,
		"ranged": true, "cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 8.0}}
	var stage := {"map": "maps/st_field.json", "squads": [
		{"team": 0, "leader": "mover", "troops": [], "x": 2.5, "y": 2.5, "facing": [1, 0]},
		{"team": 0, "leader": "archer", "troops": [], "x": 3.5, "y": 7.5, "facing": [1, 0]},
		{"team": 1, "leader": "dummy", "troops": [], "x": 7.5, "y": 7.5, "facing": [-1, 0]}],
		"events": [{"when": {"type": "time", "t": 0.3}, "do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 4.0}]}]}
	var defs := {"mover": mover, "archer": archer, "dummy": mover.merged({"speed": 0.0}, true)}
	var tracks := [{"name": "橋が崩れる", "start": {"t": 0.0}, "tracks": [
		{"type":"object_change", "at":0.5, "object":"audit_bridge", "to":"bridge_debris"},
		{"type":"terrain", "t0":0.2, "duration":1.6, "cells":[[13, 10, 8, ""]]},
		{"type":"hazard", "t0":0.6, "t1":2.2, "shape":"rect", "rect":[[7, 7], [7, 7]], "dps":9.0}]},
		{"name": "遅れて始まる", "start": {"t": 0.0},
			"trigger": {"lua": "return battle_tick() >= 40"}, "tracks": []}]
	var objects: Dictionary = _data.objects
	if changed == "bridge":
		objects = objects.duplicate()
		objects.bridge_debris = objects.bridge_debris.merged({"walkable": true, "height": 3}, true)
	var map := Map.new()
	map.setup(map_doc, _data.terrains, _data.rules, objects)
	var sim := Sim.new()
	sim.setup(map, stage, defs, _data.rules, seed, tracks, _data.effects, _data.move_types)
	match changed:
		"siege_config":
			sim.siege.cfg = sim.siege.cfg.merged({"interval_ticks": 1}, true)
		"siege_role":
			sim.siege.roles[0] = "attack"
		"switch_gimmick":
			# 地図や予約のパスを変えず、読み込んでおいた外部台本の中身だけを差し替える。
			sim.stage_events.gimmick_files[NEXT_MAP] = [{"name": "切替先の台本", "start": {"t": 1.0},
				"tracks": [{"type": "terrain", "t0": 0.0, "duration": 1.0, "cells": [[13, 10, 8, ""]]}]}]
	return sim


func _check_recovery() -> void:
	var original = _fixture()
	var restored = _fixture()
	var wrong = _fixture(SEED + 1)
	if not _check(original.prepare_checkpoint() and restored.prepare_checkpoint() and wrong.prepare_checkpoint(),
			"同じ地図・編成・種で保存準備をする"):
		return
	var initial_native: PackedByteArray = original.native.capture_checkpoint()
	original.set_auto(0, false)
	original.set_auto(1, false)
	original.order_move(0, Vector2(9.5, 2.5))
	for i in 24:
		original.step()
	if not _check(original.tick == 24 and original.pos[0].x > 3.5 and original.map.h_at(BRIDGE) == 67
			and original.map.object_by_event_name("audit_bridge").id == "bridge_debris"
			and original.map.obj_walk[original.map.idx(BRIDGE)] == 0
			and not original.native.get_homing_shots().is_empty() and original.stage_events._scheduled[0][0] == 129
			and original.gimmicks._pending.size() == 1,
			"移動中、追尾中、橋崩落・地形変化・予約が同じ刻みにある"):
		return
	var checkpoint: PackedByteArray = original.capture_checkpoint()
	var path := "user://battle-checkpoint-%d.bin" % Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(not checkpoint.is_empty() and file != null, "保存したバイト列をファイルに書く"):
		return
	file.store_buffer(checkpoint)
	file.close()
	var reopened := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	if not _check(reopened == checkpoint and restored.restore_checkpoint(reopened),
			"保存ファイルを別インスタンスへ読み戻す"):
		return
	var before_wrong: PackedByteArray = wrong.capture_checkpoint()
	_check(not wrong.restore_checkpoint(reopened) and wrong.checkpoint_problem.contains("別の戦場")
		and wrong.capture_checkpoint() == before_wrong, "別の種を使う戦闘では読み込まず状態を維持")
	for changed: String in ["siege_config", "siege_role", "bridge", "switch_gimmick"]:
		_check_changed_setup(changed, initial_native, reopened)
	_check(_same_state(original, restored) and restored.auto_teams == [false, false]
		and restored.map.object_by_event_name("audit_bridge").id == "bridge_debris"
		and restored.map.obj_walk[restored.map.idx(BRIDGE)] == 0 and restored.map.h_at(BRIDGE) == 67,
		"復元直後の移動、飛翔弾、体力、足場と予約が一致")
	_check(restored.native.get_events().is_empty() and restored.view_events.is_empty(),
		"保存以前の見せ方の通知を再送しない")
	var bad: PackedByteArray = checkpoint.slice(0, checkpoint.size() - 2)
	_check(not restored.restore_checkpoint(bad) and _same_state(original, restored),
		"壊れた記録を拒否し、動いている戦闘を保持")
	var unknown: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	unknown.version += 1
	bad = var_to_bytes(unknown)
	bad.append_array(Sim._checkpoint_hash(bad))
	_check(not restored.restore_checkpoint(bad) and restored.checkpoint_problem.contains("版")
		and _same_state(original, restored), "未知の版を案内して状態を保持")
	var damaged: Dictionary = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	damaged.scheduled[0][1] = {"type": "switch_map", "map": "unknown-map"}
	bad = var_to_bytes(damaged)
	bad.append_array(Sim._checkpoint_hash(bad))
	_check(not restored.restore_checkpoint(bad) and _same_state(original, restored),
		"正しい照合値でも戦闘にない予約を拒否")
	damaged = bytes_to_var(checkpoint.slice(0, checkpoint.size() - 32))
	damaged.native = PackedByteArray([1, 2, 3])
	damaged.height[0] += 1
	damaged.auto[0] = true
	bad = var_to_bytes(damaged)
	bad.append_array(Sim._checkpoint_hash(bad))
	var before_native_error: PackedByteArray = restored.capture_checkpoint()
	_check(not restored.restore_checkpoint(bad) and restored.checkpoint_problem.contains("部隊・移動・技")
		and restored.capture_checkpoint() == before_native_error and _same_state(original, restored),
		"内側のC++記録が無効でも、地図や予約を含む実行中の状態を維持")
	_check(restored.native.capture_checkpoint() == original.native.capture_checkpoint(),
		"C++ の乱数や進行中の経路を含む状態もすべて一致")
	original.step()
	restored.step()
	_check(_same_state(original, restored), "次の一刻みで歩兵・弾・範囲による体力差分が一致")
	var every := true
	var hit := false
	var events := 0
	var condition_started := false
	for i in range(26, 135):
		original.step()
		restored.step()
		every = every and _same_state(original, restored)
		if i == 40:
			condition_started = restored.gimmicks._pending.is_empty() and restored.gimmicks.gimmicks.size() == 2 \
				and restored.gimmicks.gimmicks[1].start == 40
		if i < 129:
			hit = hit or original.hp[2] < 950.0
		for event: Dictionary in restored.view_events:
			if event.type == "switch_done":
				events += 1
		original.view_events.clear()
		restored.view_events.clear()
	_check(every and hit, "追尾弾の着弾と地形変化が進み、各刻みが一致")
	_check(condition_started, "待機中に保存したLua条件を40刻み目で一度発火")
	_check(events == 1 and restored.map_switches == 1 and restored.stage_events._scheduled.is_empty(),
		"保存時の変更予約で別地図が一度だけ開く")
	_check(not restored.capture_checkpoint().is_empty(), "台本が指定する地図へ切り替えた後も保存できる")


func _check_changed_setup(changed: String, initial_native: PackedByteArray, checkpoint: PackedByteArray) -> void:
	var sim := _fixture(SEED, changed)
	var labels := {
		"siege_config": "攻城AIの設定", "siege_role": "攻城AIの陣営の役割",
		"bridge": "橋の差し替え先の定義", "switch_gimmick": "切替先の外部台本",
	}
	if not _check(sim.native.capture_checkpoint() == initial_native and sim.prepare_checkpoint(),
			"初期のC++状態を保って%sだけ変更した戦闘を準備" % labels[changed]):
		return
	var before := sim.capture_checkpoint()
	_check(not sim.restore_checkpoint(checkpoint) and sim.checkpoint_problem.contains("別の戦場")
		and not before.is_empty() and sim.capture_checkpoint() == before,
		"%sが異なる戦闘を拒否して状態を維持" % labels[changed])


func _same_state(a, b) -> bool:
	return a.tick == b.tick and a.winner == b.winner and a.checksum() == b.checksum() \
		and a.pos == b.pos and a.hp == b.hp and a.squad_order == b.squad_order and a.squad_goal == b.squad_goal \
		and a.native.get_homing_shots() == b.native.get_homing_shots() and a.map.heights == b.map.heights \
		and a.map.terrain == b.map.terrain and a.map.obj_walk == b.map.obj_walk \
		and a.stage_events._fired == b.stage_events._fired and a.stage_events._scheduled == b.stage_events._scheduled


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return condition
