# 戦闘の巻き戻しの土台（#1427 段階①、docs/codex/tasks/BATTLE-REWIND.md §6 ①）を、画面なしで確かめる。
#   always_record の規則で小さな戦場を作り、記録・巻き戻し・時計の分け方・区切り・制限・途中保存の版6を調べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Rewind := preload("res://scripts/battle_rewind.gd")
const NEXT_MAP := "maps/st_field.json"
const SEED := 4127
const POST := Vector2i(10, 2)
const TOWER := Vector2i(13, 6)

var _ok := 0
var _ng := 0
var _data := {}


func _initialize() -> void:
	_data = Loader.load_all()
	_check_record_and_rewind()
	_check_revive_and_growth()
	_check_cuts()
	_check_limits()
	_check_memory()
	_check_ring_rules()
	_check_not_recording()
	_check_file_save()
	_check_broken_record()
	_check_structure_names()
	_check_twice_deadline()
	_check_cut_same_tick()
	print("戦闘の巻き戻しの土台　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("失敗：", label)
	return condition


# 小さな戦場。0 動く者（人材 hero）、1 弓、2 弱い的、3 硬い的、4 動かない見張り（当たり判定用）。
func _fixture(options := {}) -> Sim:
	var map_doc := Map.blank_dict(16, 12)
	for y in 12:
		map_doc.height[y] = "40".repeat(16)
	var objects: Dictionary = _data.objects
	if options.get("tower", false):
		objects = objects.duplicate()
		objects["rw_tower"] = _tower_def()
		map_doc.objects = [{"id": "rw_tower", "x": TOWER.x, "y": TOWER.y, "team": 1}]
	var mover := {"hp": 1000, "atk": 0, "move": "foot", "range": 0, "ranged": true, "radius": 0.25, "speed": 2.0}
	var archer := {"hp": 100, "atk": 20, "move": "foot", "range": 5, "radius": 0.25, "speed": 0.0,
		"ranged": true, "cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 8.0}}
	var defs := {"mover": mover, "archer": archer, "weak": mover.merged({"speed": 0.0, "hp": float(options.get("weak_hp", 400))}, true),
		"tank": mover.merged({"speed": 0.0, "hp": 100000}, true), "post": mover.merged({"speed": 0.0, "hp": 100000}, true)}
	var stage := {"map": "maps/st_field.json", "_owners": ["hero", "", "", "", ""], "squads": [
		{"team": 0, "leader": "mover", "troops": [], "x": 2.5, "y": 2.5, "facing": [1, 0]},
		{"team": 0, "leader": "archer", "troops": [], "x": 3.5, "y": 7.5, "facing": [1, 0]},
		{"team": 1, "leader": "weak", "troops": [], "x": 6.5, "y": 7.5, "facing": [-1, 0]},
		{"team": 1, "leader": "tank", "troops": [], "x": 14.5, "y": 10.5, "facing": [-1, 0]},
		{"team": 0, "leader": "post", "troops": [], "x": POST.x + 0.5, "y": POST.y + 0.5, "facing": [1, 0]}],
		"events": options.get("events", [])}
	if options.get("growth", false):
		stage["_growth_on"] = true
	var rules: Dictionary = _data.rules.duplicate(true)
	rules["time_limit_sec"] = 120
	if options.has("rewind"):
		rules["battle_rewind"] = options.rewind
	var map := Map.new()
	map.setup(map_doc, _data.terrains, _data.rules, objects)
	var sim := Sim.new()
	sim.setup(map, stage, defs, rules, SEED, options.get("gimmicks", []), _data.effects, _data.move_types)
	sim.order_move(0, Vector2(12.5, 4.5))
	return sim


# 耐久物（傷む・燃えるで絵が変わらない設定）。既存の体力のある物の定義を写して差し替え先を外す。
func _tower_def() -> Dictionary:
	for id: String in _data.objects:
		var def: Dictionary = _data.objects[id]
		if def.has("hp") and not def.get("scenery", false) and def.get("cells", [[0, 0]]).size() == 1:
			var copy := def.duplicate(true)
			copy.erase("transitions")
			copy.erase("broken")
			copy.hp = 1000
			copy.armor = 0
			copy.burnable = true
			copy.passable = false
			return copy
	return {}


func _always() -> Dictionary:
	return {"always_record": true}


func _advance_to(sim: Sim, native_tick: int, limit := 4000) -> void:
	var guard := 0
	while sim.native_tick < native_tick and sim.winner == -1 and guard < limit:
		sim.step()
		guard += 1


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# ①1・2・2-2・4・5・15：記録の件数、3秒戻す、物語の時計、イベント、時間制限、ギミックの当たり判定。
func _check_record_and_rewind() -> void:
	var hazard := {"name": "巻き戻しの後の毒沼", "start": {"t": 0.0}, "trigger": {"lua": "return battle_tick() >= 420"},
		"tracks": [{"type": "hazard", "t0": 1.0, "t1": 3.0, "shape": "rect", "rect": [[POST.x, POST.y], [POST.x, POST.y]], "dps": 30.0}]}
	var sim := _fixture({"rewind": _always(), "gimmicks": [hazard],
		"events": [{"when": {"type": "time", "t": 11.0}, "do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 100.0}]}]})
	if not _check(sim._rewind != null and sim._rewind_initial, "always_record の戦闘は記録を作る"):
		return
	_advance_to(sim, 270)
	var pos_270: PackedVector2Array = sim.native.get_positions()
	var hp_270: PackedFloat32Array = sim.native.get_hp()
	_advance_to(sim, 360)
	var records: Array = sim._rewind.records
	var total := 0
	for row: Dictionary in records:
		total += int(row.bytes)
	_check(records.size() == 11 and int(records[0].native_tick) == 60 and int(records[-1].native_tick) == 360,
		"12秒進めると記録は11件、一番古いのは10秒前（件数 %d）" % records.size())
	_check(sim._rewind.total_bytes == total and total > 0, "total_bytes が各記録の合計と同じ")
	_check(sim.rewind_available_seconds() == 10 and sim.rewind_left() == 3, "戻れる秒数と残りの回数")
	_check(sim.stage_events._fired.size() == 1 and sim.stage_events._scheduled.size() == 1, "記録の後にイベントが1回起きた")
	sim.record_battle_signal("rw_signal")
	var limit_before := sim.time_limit_ticks()
	var left_before := limit_before - (sim.native_tick + 1)
	_check(sim.request_rewind(3, 1), "3秒の巻き戻しを受け付ける")
	sim.view_events.clear()
	sim.step()
	_check(sim.native_tick == 270 and sim.tick == 361 and sim._rewound_ticks == 91,
		"C++ の刻みは記録の時点へ戻り、物語の時計は戻らない（native %d、story %d）" % [sim.native_tick, sim.tick])
	_check(sim.native.get_positions() == pos_270 and sim.native.get_hp() == hp_270 and sim.pos == pos_270 and sim.hp == hp_270,
		"3秒前の位置と体力に完全に戻る")
	_check(sim.remaining_seconds() == ceili(float(sim.time_limit_ticks() - sim.native_tick) / sim.rate()),
		"残り時間は C++ の刻みで数える")
	var left_after := sim.time_limit_ticks() - sim.native_tick
	_check(left_after > left_before - 30 and left_after <= left_before,
		"時間制限の残りは戻す前と同じか1秒未満だけ短い（前 %d、後 %d）" % [left_before, left_after])
	var notes := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	_check(notes.size() == 1 and notes[0].seconds == 3 and notes[0].source == 1, "表示へ巻き戻しの知らせ")
	_check(sim._rewind.records.size() == 8 and int(sim._rewind.latest().native_tick) == 270 and sim._rewind.used == 1,
		"戻した先より新しい記録を捨て、戻した先は残す")
	_steps(sim, 60)
	_check(sim.stage_events._fired.size() == 1 and sim.stage_events._scheduled.size() == 1
		and sim.battle_signals().has("rw_signal"), "戻した後にイベントが二度起きず、合図も消えない")
	# 2-2：巻き戻しの後に始まる当たり判定（物語 420 に開始、1〜3秒）。
	var post: int = sim.squad_leader[4]
	var first := -1
	var last := -1
	var previous: float = sim.hp[post]
	while sim.tick < 600 and sim.winner == -1:
		sim.step()
		if sim.hp[post] < previous:
			if first < 0:
				first = sim.tick
			last = sim.tick
		previous = sim.hp[post]
	_check(first >= 450 and first <= 452 and last >= 508 and last <= 511,
		"巻き戻し後の当たり判定は物語の時計で1〜3秒後に効く（%d〜%d）" % [first, last])
	_check(sim._rewind.last_cut.contains("当たり判定のギミック"), "当たり判定のギミックで区切る")


# ①3：倒れたユニットが生き返り、経験値・レベル・C++ の最大体力も記録時に戻る。
func _check_revive_and_growth() -> void:
	var sim := _fixture({"rewind": _always(), "growth": true, "weak_hp": 300})
	if not _check(sim.growth != null and sim._rewind != null, "成長のある戦闘を作る"):
		return
	var weak: int = sim.squad_leader[2]
	var max_hp_by_tick := {}
	while sim.alive[weak] == 1 and sim.native_tick < 3000 and sim.winner == -1:
		sim.step()
		max_hp_by_tick[sim.native_tick] = sim.native.get_max_hp()
	var death := sim.native_tick
	_check(sim.alive[weak] == 0, "弱い的が倒れる（%d 刻み）" % death)
	_steps(sim, 45)
	var target: Dictionary = sim._rewind.pick(sim.native_tick + 1, 3)
	_check(sim.request_rewind(3), "倒れた後に3秒戻す要求")
	sim.step()
	_check(sim.native_tick == int(target.native_tick) and sim.native_tick < death and sim.alive[weak] == 1,
		"記録の後に倒れたユニットが生き返る")
	_check(sim.growth.checkpoint_state() == target.growth, "経験値・レベルが記録時の値に戻る")
	_check(sim.native.get_max_hp() == max_hp_by_tick.get(sim.native_tick), "C++ の最大体力が記録時の値と同じ")


# ①6：区切り（地形・ユニット数・地図の切り替え・当たり判定・台本の指示・台本の技の予約）。
func _check_cuts() -> void:
	var programs := [
		{"name": "地形", "start": {"t": 2.0}, "tracks": [{"type": "terrain", "t0": 0.0, "duration": 0.1, "cells": [[8, 1, 6, ""]]}]},
		{"name": "毒沼", "start": {"t": 0.0}, "trigger": {"lua": "return battle_tick() >= 120"},
			"tracks": [{"type": "hazard", "t0": 0.0, "t1": 1.0, "shape": "rect", "rect": [[1, 10], [1, 10]], "dps": 1.0}]},
		{"name": "待機", "start": {"t": 0.0}, "tracks": [{"type": "person_hold", "at": 6.0, "person": "hero", "hold": true}]},
		{"name": "技の予約", "start": {"t": 0.0}, "tracks": [{"type": "person_skill", "at": 8.0, "person": "hero", "target": "nobody"}]},
	]
	var sim := _fixture({"rewind": _always(), "gimmicks": programs,
		"events": [{"when": {"type": "time", "t": 12.0}, "do": [{"type": "switch_map", "map": NEXT_MAP}]}]})
	# [ここまで進める（C++ の刻み）, 探す上限, 理由]。地形 60、当たり判定 120、待機 180、技の予約 240、地図 360（物語の刻み）。
	for row: Array in [[40, 150, "地形の変化"], [100, 160, "当たり判定のギミック"], [150, 220, "台本の指示"],
			[200, 280, "台本の指示"], [300, 420, "地図の切り替え"]]:
		_advance_to(sim, int(row[0]))
		sim._rewind.last_cut = ""
		var guard := 0
		while not sim._rewind.last_cut.contains(row[2]) and sim.native_tick < int(row[1]) and guard < 200:
			sim.step()
			guard += 1
		var cut_tick := sim.native_tick
		_check(sim._rewind.last_cut.contains(row[2]) and sim._rewind.records.size() == 1
			and int(sim._rewind.records[0].native_tick) == cut_tick,
			"%s で区切り、区切りの後の記録だけ残る（%s、%d 件）" % [row[2], sim._rewind.last_cut, sim._rewind.records.size()])
		sim.request_rewind(5)
		sim.step()
		_check(sim.native_tick >= cut_tick, "%s の区切りより前へは戻らない" % row[2])
		sim._rewind.used = 0
		sim._rewind_block_until = 0
	# ユニット・部隊が増えた（召喚・予備隊・耐久物の登録）ときの判定：最後の記録の数を1減らして同じ状態を作る。
	var grown := _fixture({"rewind": _always()})
	_steps(grown, 40)
	grown._rewind.records[-1].units = int(grown._rewind.records[-1].units) - 1
	grown.step()
	_check(grown._rewind.last_cut.contains("ユニット・部隊が増えた") and grown._rewind.records.size() == 1,
		"ユニット数が記録より増えたら区切る")
	# 覚醒（transform_unit）の区切りは呼び出し口だけを確かめる（成功した変身の後に rewind_cut を呼ぶ）。


# ①7：回数・待ち時間・秒数の範囲・勝敗の後・同じ刻みの2つ目。
func _check_limits() -> void:
	var sim := _fixture({"rewind": _always()})
	_advance_to(sim, 240)
	_check(not sim.request_rewind(0) and not sim.request_rewind(11) and not sim.request_rewind(-1), "0・11・-1 秒は拒否")
	_check(sim.request_rewind(2) and not sim.request_rewind(1), "同じ刻みの2つ目の要求は無視")
	sim.step()
	_check(sim._rewound_ticks == 61 and sim._rewind.used == 1, "最初の1つだけ使って2秒戻る")
	var cooldown_end := sim.tick + 90
	_steps(sim, 89)
	_check(not sim.request_rewind(1), "戻した直後は待ち時間（3秒）の間は拒否")
	sim.step()
	_check(sim.tick == cooldown_end and sim.request_rewind(5), "待ち時間が過ぎたら受け付ける")
	sim.step()
	var long_end := sim.tick + 150
	while sim.tick < long_end - 1:
		sim.step()
	_check(not sim.request_rewind(1), "5秒戻した後は max(待ち時間, 5秒) の間は拒否")
	sim.step()
	_check(sim.request_rewind(1), "3回目を受け付ける")
	sim.step()
	_steps(sim, 200)
	_check(sim._rewind.used == 3 and sim.rewind_left() == 0 and not sim.request_rewind(1)
		and sim.rewind_available_seconds() == 0, "4回目は max_per_battle 3 で拒否")
	var finished := _fixture({"rewind": _always()})
	_steps(finished, 60)
	finished.queue_battle_result("attack")
	finished.step()
	_check(finished.winner != -1 and not finished.request_rewind(1) and finished.rewind_available_seconds() == 0,
		"勝敗が決まった後は拒否")


# ①8：記録の上限。
func _check_memory() -> void:
	var sim := _fixture({"rewind": _always()})
	sim.step()
	var one := int(sim._rewind.latest().bytes)
	sim._rewind.memory_limit = one * 3 + one / 2
	_advance_to(sim, 300)
	_check(sim._rewind.records.size() == 3 and sim._rewind.total_bytes <= sim._rewind.memory_limit,
		"メモリの上限を小さくすると件数が減る（%d 件）" % sim._rewind.records.size())
	var tiny := _fixture({"rewind": _always()})
	tiny._rewind.memory_limit = 16
	_steps(tiny, 70)
	_check(tiny._rewind.stopped and tiny._rewind._warned and tiny._rewind.records.is_empty()
		and not tiny.request_rewind(1), "1件で上限を超えると記録をやめる（警告は1回だけの印）")


# ①9・14：記録が空の刻みは飛ばして次の刻みで試す。keep より前へは戻らない。
func _check_ring_rules() -> void:
	var ring := Rewind.new()
	ring.setup({}, 30)
	_check(ring.interval_ticks == 30 and ring.keep_ticks == 300 and ring.memory_limit == 64 * 1048576
		and ring.max_per_battle == 3 and ring.cooldown_sec == 3 and not ring.always_record, "既定値")
	var odd := Rewind.new()
	odd.setup({"battle_rewind": {"interval_sec": 9, "keep_sec": 2.5, "memory_mb": "x", "always_record": 1}}, 30)
	_check(odd.interval_ticks == 30 and odd.keep_sec == 10 and odd.memory_limit == 64 * 1048576 and not odd.always_record,
		"範囲外・型違いは既定値")
	for t in range(0, 301, 30):
		ring.push({"native_tick": t, "bytes": 10})
	_check(not ring.want_record(329) and ring.want_record(330), "間隔1秒で記録する")
	# 330 で記録が空だった（飛ばした）とき、次の刻みでまた試す。
	_check(ring.want_record(331), "記録が空で飛ばした次の刻みでまた試す")
	var picked: Dictionary = ring.pick(400, 10)
	_check(int(picked.native_tick) == 120, "keep_sec より古い記録は選ばない（%d）" % int(picked.native_tick))
	ring.push({"native_tick": 700, "bytes": 10})
	_check(ring.records.size() == 1 and ring.available_seconds(701) == 0 and int(ring.pick(701, 5).native_tick) == 700,
		"記録が空の状態が keep_sec より長く続いた後は戻れる秒数 0")
	ring.cut("a")
	ring.cut("b")
	_check(ring.last_cut == "a、b" and ring.records.is_empty() and ring.want_record(701), "同じ刻みの区切りの理由をつなぐ")


# ①10：巻き戻しの技も always_record も無い戦闘では一度も写さず、時計は1つのまま。
func _check_not_recording() -> void:
	var sim := _fixture()
	_steps(sim, 120)
	_check(sim._rewind == null and sim.rewind_capture_calls == 0 and sim.tick == sim.native_tick and sim.tick == 120
		and not sim.request_rewind(1) and sim.rewind_available_seconds() == 0 and sim.rewind_left() == 0,
		"記録しない戦闘は capture_checkpoint を呼ばず tick == native_tick")


# ①11：途中保存の版6（巻き戻しを使った後）と版5（使っていない・古い保存）。
func _check_file_save() -> void:
	var programs := [{"name": "待機", "start": {"t": 0.0}, "tracks": [
		{"type": "person_hold", "at": 14.0, "person": "hero", "hold": true},
		{"type": "person_hold", "at": 20.0, "person": "hero", "hold": false}]},
		{"name": "合図", "start": {"t": 18.0}, "result_signal": "rw_done", "tracks": []}]
	var sim := _fixture({"rewind": _always(), "gimmicks": programs})
	var plain := _fixture({"rewind": _always(), "gimmicks": programs})
	if not _check(sim.prepare_checkpoint() and plain.prepare_checkpoint(), "保存の準備"):
		return
	_steps(plain, 30)
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(plain_state.version == 5 and not plain_state.has("rewound_ticks"), "巻き戻していない戦闘は今と同じ版5")
	var reader := _fixture({"rewind": _always(), "gimmicks": programs})
	_check(reader.prepare_checkpoint() and reader.restore_checkpoint(plain_bytes) and reader.tick == 30
		and reader.native_tick == 30, "版5の保存を読める")
	_advance_to(sim, 300)
	_check(sim.request_rewind(10), "10秒の巻き戻し")
	sim.step()
	var rewound := sim._rewound_ticks
	while sim.tick < 450:
		sim.step()
	_check(sim.scripted_squad_holds.has(0) and sim.tick - sim.native_tick == rewound, "巻き戻しの後に台本の待機が出た")
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 6 and state.rewound_ticks == rewound and state.rewind_used == 1, "巻き戻しの後の保存は版6")
	var loaded := _fixture({"rewind": _always(), "gimmicks": programs})
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.tick == sim.tick
		and loaded.native_tick == sim.native_tick and loaded._rewind.used == 1 and loaded.rewind_left() == 2,
		"読み込むと物語の時計と C++ の刻みが保存時と同じ")
	_check(loaded._rewind.records.is_empty() and loaded._rewind.last_cut == "途中保存の読み込み", "読み込み直後は巻き戻せない")
	var hold_tick := -1
	var signal_tick := -1
	var cuts := 0
	var cut_reason := ""
	while loaded.tick < 660:
		loaded.step()
		if loaded._rewind.last_cut.contains("台本の指示") and cut_reason != loaded._rewind.last_cut + str(loaded._rewind.records.size()):
			if loaded._rewind.records.size() == 1 and int(loaded._rewind.records[0].native_tick) == loaded.native_tick:
				cuts += 1
				hold_tick = loaded.tick
			cut_reason = loaded._rewind.last_cut + str(loaded._rewind.records.size())
		if signal_tick < 0 and loaded.battle_signals().has("rw_done"):
			signal_tick = loaded.tick
	_check(cuts == 1 and hold_tick == 600 and not loaded.scripted_squad_holds.has(0),
		"実行済みの指示は再度出ず、まだの指示は予定の物語の時刻に1回だけ出る（%d 回、%d）" % [cuts, hold_tick])
	_check(signal_tick == 540, "結果の合図は予定の物語の時刻に出る（%d）" % signal_tick)
	var damaged := state.duplicate()
	damaged.rewound_ticks = -3
	var bad := var_to_bytes(damaged)
	bad.append_array(Sim._checkpoint_hash(bad))
	var other := _fixture({"rewind": _always(), "gimmicks": programs})
	other.prepare_checkpoint()
	_check(not other.restore_checkpoint(bad) and other.checkpoint_problem.contains("版") and other.tick == 0,
		"負の rewound_ticks は拒否")


# ①12：壊れたバイト列の記録へ戻そうとしても 0 を返し、戦闘は変わらない。
func _check_broken_record() -> void:
	var sim := _fixture({"rewind": _always()})
	var twin := _fixture({"rewind": _always()})
	_advance_to(sim, 200)
	_advance_to(twin, 200)
	for row: Dictionary in sim._rewind.records:
		row.core = PackedByteArray([1, 2, 3])
	_check(sim.request_rewind(3), "壊れた記録へ戻す要求")
	sim._rewind_request = 0
	sim.request_rewind(3)
	var result := sim._apply_rewind_request()
	_check(result == 0 and sim.native_tick == 200 and sim._rewound_ticks == 0 and sim._rewind.used == 0,
		"壊れた記録では 0 を返す")
	sim.step()
	twin.step()
	_check(sim.native.get_positions() == twin.native.get_positions() and sim.native.get_hp() == twin.native.get_hp()
		and sim.native_tick == twin.native_tick, "戦闘の状態（位置・体力・刻み）は変わらない")


# ①13：耐久物の状態の名前（マスが変わらない「傷んだ」「燃えている」）は記録の値へ戻す。
func _check_structure_names() -> void:
	var burn := {"name": "火の粉", "start": {"t": 0.0}, "tracks": [
		{"type": "hazard", "t0": 1.0, "t1": 60.0, "shape": "rect", "rect": [[TOWER.x, TOWER.y], [TOWER.x, TOWER.y]], "dps": 40.0}]}
	var sim := _fixture({"rewind": _always(), "tower": true, "gimmicks": [burn]})
	if not _check(sim.structures.list.size() == 1, "耐久物を置く"):
		return
	var tower: Dictionary = sim.structures.list[0]
	var damaged_at := -1
	while tower.state != "burning" and sim.native_tick < 1800 and sim.winner == -1:
		sim.step()
		if damaged_at < 0 and tower.state == "damaged":
			damaged_at = sim.native_tick
	_check(tower.state == "burning" and damaged_at > 0, "耐久物が傷み、燃える（%d 刻みで傷）" % damaged_at)
	_steps(sim, 20)
	var target: Dictionary = sim._rewind.pick(sim.native_tick + 1, 3)
	var expected: String = target.structures[0]
	_check(expected != "burning", "戻す先では燃えていない（%s）" % expected)
	sim.view_events.clear()
	sim.request_rewind(3)
	sim.step()
	var notes := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "object_state")
	_check(tower.state == expected and String(tower.ob.get("state", "normal")) == expected and notes.size() == 1
		and notes[0].state == expected and notes[0].index == 0, "状態の名前が記録時の値に戻り、通知が出る")
	var structures_before: String = tower.state
	sim.view_events.clear()
	sim.step()
	_check(tower.state == structures_before and sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "object_state").is_empty(),
		"次の刻みで状態を変えない（体力と食い違わない）")


# レビューの指摘（段階②で追加）：2回続けて戻しても時間制限の残りは延びない。
func _check_twice_deadline() -> void:
	var sim := _fixture({"rewind": _always()})
	_advance_to(sim, 240)
	var story_start := sim.tick
	var left_start := sim.time_limit_ticks() - sim.native_tick
	_check(sim.request_rewind(2), "1回目（2秒）を受け付ける")
	sim.step()
	var left_first := sim.time_limit_ticks() - sim.native_tick
	_steps(sim, 90)
	_check(sim.request_rewind(3), "待ち時間の後に2回目（3秒）を受け付ける")
	sim.step()
	var left_second := sim.time_limit_ticks() - sim.native_tick
	var elapsed := sim.tick - story_start
	_check(sim._rewind.used == 2 and left_first <= left_start - 1 and left_second <= left_start - elapsed,
		"2回続けて戻しても、残りは物語の時計で進んだ分だけ減る（始め %d、1回目 %d、2回目 %d、経過 %d）"
			% [left_start, left_first, left_second, elapsed])


# レビューの指摘（段階②で追加）：区切りと同じ刻みの要求は戻らず、used も増えない。
func _check_cut_same_tick() -> void:
	var grown := _fixture({"rewind": _always()})
	_steps(grown, 40)
	grown._rewind.records[-1].units = int(grown._rewind.records[-1].units) - 1
	_check(grown.request_rewind(5), "区切りの前に要求を受け付ける")
	grown.view_events.clear()
	grown.step()
	var notes := grown.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	_check(grown._rewind.last_cut.contains("ユニット・部隊が増えた") and grown._rewind.used == 0
		and grown._rewound_ticks == 0 and grown.native_tick == 41 and notes.is_empty(),
		"ユニット数の区切りと同じ刻みの要求は戻らず、used が増えない")
	# 地形を変えるギミックの区切り：区切りの刻みを先に調べ、その刻みに要求を出す。
	var terrain := [{"name": "地形", "start": {"t": 2.0}, "tracks": [{"type": "terrain", "t0": 0.0, "duration": 0.1, "cells": [[8, 1, 6, ""]]}]}]
	var probe := _fixture({"rewind": _always(), "gimmicks": terrain})
	while not probe._rewind.last_cut.contains("地形の変化") and probe.native_tick < 150:
		probe.step()
	var cut_tick := probe.native_tick
	var sim := _fixture({"rewind": _always(), "gimmicks": terrain})
	_advance_to(sim, cut_tick - 1)
	_check(sim._rewind.last_cut.is_empty() and sim.request_rewind(1), "区切りの1刻み前に要求を出す（区切り %d）" % cut_tick)
	sim.step()
	_check(sim._rewind.last_cut.contains("地形の変化") and sim._rewind.used == 0 and sim._rewound_ticks == 0
		and sim.native_tick == cut_tick and sim._rewind.records.size() == 1,
		"地形の区切りと同じ刻みの要求は戻らず、used が増えない")
