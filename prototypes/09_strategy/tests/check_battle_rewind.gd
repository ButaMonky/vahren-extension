# 戦闘の巻き戻し（#1447、docs/codex/tasks/BATTLE-REWIND.md §6 ①）を、画面なしで確かめる。
#   技で保存 → 使い手が倒れる → その刻みの最後に1回だけ保存の時へ戻る、を小さな戦場で調べる。
#   Lua を通さず、戦闘側の request_rewind_save(使い手[, 持ち主]) で保存する（Lua からの呼び出しは check_battle_rewind_lua.gd）。
#   #1468 段階C（BATTLE-REWIND-PARTS.md §8 C の 1・2・3・9）：持ち主と使い手を分けた保存、1戦闘1回を使い手で数える、
#   保存できない持ち主、区切りの後の取り直し。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Rewind := preload("res://scripts/battle_rewind.gd")
const NEXT_MAP := "maps/st_field.json"
const SEED := 4127
const POST := Vector2i(10, 2)
const TOWER := Vector2i(13, 6)
const PIT := Vector2i(8, 10)

var _ok := 0
var _ng := 0
var _data := {}


func _initialize() -> void:
	_data = Loader.load_all()
	_check_save_fall_rewind()
	_check_growth()
	_check_future_saves()
	_check_same_tick()
	_check_cuts()
	_check_not_recording()
	_check_limits()
	_check_memory()
	_check_settings()
	_check_file_save()
	_check_broken_save()
	_check_structure_names()
	_check_twice_deadline()
	_check_withdrawn_holder()
	_check_winner_first()
	_check_holder_and_caster()
	_check_caster_falls_first()
	_check_holder_withdrawn()
	_check_holder_limits()
	_check_holder_cuts()
	print("戦闘の巻き戻し　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("失敗：", label)
	return condition


# 小さな戦場。0 動く者（人材 hero）、1 弓、2 弱い的、3 硬い的、4 動かない見張り（当たり判定用）。
#   pit：5・6 に同じ体力の味方を2人、毒の穴（PIT）の上に置く（同じ刻みに倒れる）。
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
		"tank": mover.merged({"speed": 0.0, "hp": 100000}, true), "post": mover.merged({"speed": 0.0, "hp": 100000}, true),
		"victim": mover.merged({"speed": 0.0, "hp": 300}, true)}
	var squads := [
		{"team": 0, "leader": "mover", "troops": [], "x": 2.5, "y": 2.5, "facing": [1, 0]},
		{"team": 0, "leader": "archer", "troops": [], "x": 3.5, "y": 7.5, "facing": [1, 0]},
		{"team": 1, "leader": "weak", "troops": [], "x": 6.5, "y": 7.5, "facing": [-1, 0]},
		{"team": 1, "leader": "tank", "troops": [], "x": 14.5, "y": 10.5, "facing": [-1, 0]},
		{"team": 0, "leader": "post", "troops": [], "x": POST.x + 0.5, "y": POST.y + 0.5, "facing": [1, 0]}]
	# spare：陣営1 の見張りを遠くに1人足す（陣営1 の2人が倒れても勝敗が決まらないように）。
	if options.get("spare", false):
		squads.append({"team": 1, "leader": "post", "troops": [], "x": 14.5, "y": 1.5, "facing": [-1, 0]})
	var gimmicks: Array = options.get("gimmicks", []).duplicate()
	if options.get("pit", false):
		squads.append({"team": 0, "leader": "victim", "troops": [], "x": PIT.x + 0.5, "y": PIT.y + 0.5, "facing": [1, 0]})
		squads.append({"team": 0, "leader": "victim", "troops": [], "x": PIT.x + 1.5, "y": PIT.y + 0.5, "facing": [1, 0]})
		gimmicks.append({"name": "毒の穴", "start": {"t": 0.0}, "tracks": [{"type": "hazard", "t0": 4.0, "t1": 60.0,
			"shape": "rect", "rect": [[PIT.x, PIT.y], [PIT.x + 1, PIT.y]], "dps": 200.0}]})
	var stage := {"map": "maps/st_field.json", "_owners": ["hero", "", "", "", ""], "squads": squads,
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
	sim.setup(map, stage, defs, rules, SEED, gimmicks, _data.effects, _data.move_types)
	sim.order_move(0, Vector2(12.5, 4.5))
	if options.get("start", true):
		sim._start_rewind()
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


func _leader(sim: Sim, squad: int) -> int:
	return sim.squad_leader[squad]


func _advance_to(sim: Sim, native_tick: int, limit := 4000) -> void:
	var guard := 0
	while sim.native_tick < native_tick and sim.winner == -1 and guard < limit:
		sim.step()
		guard += 1


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 1刻み進め、その刻みの巻き戻しの知らせを返す。
func _step_notes(sim: Sim) -> Array:
	sim.view_events.clear()
	sim.step()
	return sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")


# 巻き戻しの知らせが出るまで進める（出なければ空）。
func _until_rewind(sim: Sim, limit := 3000) -> Array:
	var notes: Array = []
	var guard := 0
	while notes.is_empty() and sim.winner == -1 and guard < limit:
		notes = _step_notes(sim)
		guard += 1
	return notes


# 保存して倒れて戻る：位置・体力・刻み、物語の時計、イベント、時間制限、1人1回。
func _check_save_fall_rewind() -> void:
	var sim := _fixture({"events": [{"when": {"type": "time", "t": 2.0}, "do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 100.0}]}]})
	var weak := _leader(sim, 2)
	_advance_to(sim, 30)
	_check(sim.rewind_capture_calls == 0, "保存の要求が無いうちは一度も写さない")
	_check(sim.request_rewind_save(weak) and sim.rewind_saved(weak) and not sim._rewind.saves.has(weak),
		"保存を受け付け、写すのは刻みの最後")
	sim.step()
	_check(sim._rewind.saves.has(weak) and int(sim._rewind.saves[weak].native_tick) == 31 and sim.rewind_capture_calls == 1,
		"刻みの最後に1回だけ写す")
	var saved_pos: PackedVector2Array = sim.native.get_positions()
	var saved_hp: PackedFloat32Array = sim.native.get_hp()
	sim.record_battle_signal("rw_signal")
	var left_before := 0
	var notes: Array = []
	var guard := 0
	while notes.is_empty() and sim.winner == -1 and guard < 3000:
		left_before = sim.time_limit_ticks() - (sim.native_tick + 1)
		notes = _step_notes(sim)
		guard += 1
	var story := sim.tick
	_check(notes.size() == 1 and notes[0].source == weak and notes[0].seconds >= 1, "使い手が倒れた刻みに1回戻る（%s）" % [notes])
	_check(sim.native_tick == 31 and sim.alive[weak] == 1 and sim.native.get_positions() == saved_pos
		and sim.native.get_hp() == saved_hp and sim.pos == saved_pos, "保存の時の位置・体力・刻みに戻り、倒れた人が生き返る")
	_check(story > 31 and sim._rewound_ticks == story - 31 and sim.tick == sim.native_tick + sim._rewound_ticks,
		"物語の時計は戻らない（物語 %d、C++ %d）" % [story, sim.native_tick])
	var left_after := sim.time_limit_ticks() - sim.native_tick
	_check(left_after > left_before - 30 and left_after <= left_before,
		"時間制限の残りは戻す前と同じか1秒未満だけ短い（前 %d、後 %d）" % [left_before, left_after])
	_check(sim.rewind_capture_calls == 1, "1秒ごとの記録はしない（写したのは保存の1回だけ）")
	_check(not sim._rewind.saves.has(weak) and sim._rewind.used.has(weak) and not sim.rewind_saved(weak)
		and not sim.rewind_can_save(weak) and not sim.request_rewind_save(weak), "戻ったら保存は使い切り、もう保存できない（1人1回）")
	_check(sim.stage_events._fired.size() == 1 and sim.battle_signals().has("rw_signal"), "イベントの印と合図は戻らない")
	_steps(sim, 60)
	_check(sim.stage_events._fired.size() == 1, "戻った後にイベントが二度起きない")
	var again := _until_rewind(sim, 2000)
	_check(again.is_empty() and sim.alive[weak] == 0, "二度目に倒れたときは戻らない")


# 経験値・レベル・C++ の最大体力も保存の時へ戻る。
func _check_growth() -> void:
	var sim := _fixture({"growth": true, "weak_hp": 300})
	if not _check(sim.growth != null, "成長のある戦闘を作る"):
		return
	var weak := _leader(sim, 2)
	_advance_to(sim, 20)
	sim.request_rewind_save(weak)
	sim.step()
	var saved: Dictionary = sim._rewind.saves[weak]
	var max_hp: PackedFloat32Array = sim.native.get_max_hp()
	var notes := _until_rewind(sim)
	_check(notes.size() == 1 and sim.native_tick == int(saved.native_tick) and sim.alive[weak] == 1, "倒れて保存の時へ戻る")
	_check(sim.growth.checkpoint_state() == saved.growth, "経験値・レベルが保存の時の値に戻る")
	_check(sim.native.get_max_hp() == max_hp, "C++ の最大体力が保存の時の値と同じ")


# 何人もいるとき：戻った時より後に取ったほかの人の保存は消え、前に取った保存は残る。
func _check_future_saves() -> void:
	var sim := _fixture()
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	var post := _leader(sim, 4)
	_advance_to(sim, 10)
	sim.request_rewind_save(post)
	sim.step()
	_advance_to(sim, 30)
	sim.request_rewind_save(weak)
	sim.step()
	_advance_to(sim, 60)
	sim.request_rewind_save(tank)
	_check(sim.request_rewind_save(post), "保存し直し（上書き）を受け付ける")
	sim.step()
	_check(sim._rewind.saves[tank].core == sim._rewind.saves[post].core and int(sim._rewind.saves[tank].native_tick) == 61
		and int(sim._rewind.saves[post].native_tick) == 61
		and sim._rewind.total_bytes() == int(sim._rewind.saves[weak].bytes) + int(sim._rewind.saves[tank].bytes),
		"同じ刻みの保存は1件を共有し、上書きで古い保存は残らない")
	var notes := _until_rewind(sim)
	_check(notes.size() == 1 and notes[0].source == weak and sim.native_tick == 31, "弱い的が倒れて自分の保存の時へ戻る")
	_check(not sim._rewind.saves.has(tank) and not sim._rewind.saves.has(post) and not sim._rewind.saves.has(weak),
		"戻った時より後に取った保存（硬い的・見張り）は消える")
	var early := _fixture()
	var e_weak := _leader(early, 2)
	var e_post := _leader(early, 4)
	_advance_to(early, 10)
	early.request_rewind_save(e_post)
	early.step()
	_advance_to(early, 30)
	early.request_rewind_save(e_weak)
	early.step()
	_until_rewind(early)
	_check(early._rewind.saves.has(e_post) and int(early._rewind.saves[e_post].native_tick) == 11,
		"戻った時より前に取った保存は残る")


# 同じ刻みに2人倒れたら、いちばん古い保存へ1回だけ戻り、その人の保存を使い切る。
func _check_same_tick() -> void:
	var probe := _fixture({"pit": true, "start": false})
	var a := _leader(probe, 5)
	var b := _leader(probe, 6)
	var died := [-1, -1]
	while (died[0] < 0 or died[1] < 0) and probe.native_tick < 1200:
		probe.step()
		for k in 2:
			if died[k] < 0 and probe.alive[[a, b][k]] == 0:
				died[k] = probe.native_tick
	if not _check(died[0] > 120 and died[0] == died[1], "毒の穴の2人は同じ刻みに倒れる（%s）" % [died]):
		return
	var sim := _fixture({"pit": true})
	_advance_to(sim, 30)
	sim.request_rewind_save(b)
	sim.step()
	_advance_to(sim, 60)
	sim.request_rewind_save(a)
	sim.step()
	var notes := _until_rewind(sim)
	_check(notes.size() == 1 and notes[0].source == b and sim.native_tick == 31 and sim.tick == died[0],
		"同じ刻みに倒れた2人のうち、いちばん古い保存（31）へ1回だけ戻る（%s、C++ %d、物語 %d）" % [notes, sim.native_tick, sim.tick])
	_check(sim.alive[a] == 1 and sim.alive[b] == 1 and sim._rewind.used.has(b) and not sim._rewind.used.has(a)
		and sim._rewind.saves.is_empty(), "2人とも生き返り、古い保存の人だけ使い切り、新しい保存は消える")


# 区切り：保存の後に区切りが起きたら、区切りの刻みの最後に保存し直す（BattleRewind.RESAVE_AFTER_CUT）。
func _check_cuts() -> void:
	var programs := [
		{"name": "地形", "start": {"t": 2.0}, "tracks": [{"type": "terrain", "t0": 0.0, "duration": 0.1, "cells": [[8, 1, 6, ""]]}]},
		{"name": "毒沼", "start": {"t": 0.0}, "trigger": {"lua": "return battle_tick() >= 120"},
			"tracks": [{"type": "hazard", "t0": 0.0, "t1": 1.0, "shape": "rect", "rect": [[1, 10], [1, 10]], "dps": 1.0}]},
		{"name": "待機", "start": {"t": 0.0}, "tracks": [{"type": "person_hold", "at": 6.0, "person": "hero", "hold": true}]},
		{"name": "技の予約", "start": {"t": 0.0}, "tracks": [{"type": "person_skill", "at": 8.0, "person": "hero", "target": "nobody"}]},
	]
	var sim := _fixture({"gimmicks": programs,
		"events": [{"when": {"type": "time", "t": 12.0}, "do": [{"type": "switch_map", "map": NEXT_MAP}]}]})
	var tank := _leader(sim, 3)
	_check(Rewind.RESAVE_AFTER_CUT, "区切りの決まりは「保存し直す」（相談中のおすすめ案）")
	_advance_to(sim, 20)
	sim.request_rewind_save(tank)
	sim.step()
	for row: Array in [[40, 150, "地形の変化"], [100, 160, "当たり判定のギミック"], [150, 220, "台本の指示"],
			[200, 280, "台本の指示"], [300, 420, "地図の切り替え"]]:
		_advance_to(sim, int(row[0]))
		sim._rewind.last_cut = ""
		var guard := 0
		while not sim._rewind.last_cut.contains(row[2]) and sim.native_tick < int(row[1]) and guard < 200:
			sim.step()
			guard += 1
		var cut_tick := sim.native_tick
		_check(sim._rewind.last_cut.contains(row[2]) and sim._rewind.saves.has(tank)
			and int(sim._rewind.saves[tank].native_tick) == cut_tick,
			"%s で区切り、区切りの刻みの最後に保存し直す（%s、刻み %d）" % [row[2], sim._rewind.last_cut, cut_tick])
	# ユニット・部隊が増えた（召喚・予備隊・耐久物の登録）ときの判定：前の刻みの数を1減らして同じ状態を作る。
	var grown := _fixture()
	var g_tank := _leader(grown, 3)
	_steps(grown, 20)
	grown.request_rewind_save(g_tank)
	_steps(grown, 20)
	grown._rewind_units -= 1
	grown.step()
	_check(grown._rewind.last_cut.contains("ユニット・部隊が増えた") and int(grown._rewind.saves[g_tank].native_tick) == 41,
		"ユニット数が増えたら区切り、保存し直す")
	# 区切りの刻みに倒れた使い手は戻らない（区切りより前の保存は使えない）。
	var fall := _fixture()
	var f_weak := _leader(fall, 2)
	_advance_to(fall, 20)
	fall.request_rewind_save(f_weak)
	fall.step()
	var probe := _fixture({"start": false})
	while probe.alive[_leader(probe, 2)] == 1 and probe.native_tick < 3000:
		probe.step()
	_advance_to(fall, probe.native_tick - 1)
	fall._rewind_units -= 1
	var notes := _step_notes(fall)
	_check(notes.is_empty() and fall.alive[f_weak] == 0 and not fall._rewind.saves.has(f_weak),
		"区切りと同じ刻みに倒れた使い手は戻らず、保存も残らない")


# 巻き戻しの技が無い戦闘では保存の係を作らず、一度も写さず、時計は1つのまま。
func _check_not_recording() -> void:
	var sim := _fixture({"start": false, "rewind": {"memory_mb": 64}})
	_steps(sim, 120)
	_check(sim._rewind == null and sim.rewind_capture_calls == 0 and sim.tick == sim.native_tick and sim.tick == 120
		and not sim.request_rewind_save(_leader(sim, 2)) and not sim.rewind_saved(_leader(sim, 2)),
		"技が無い戦闘は capture_checkpoint を呼ばず tick == native_tick（rules に battle_rewind があっても）")


# 保存できない場合：倒れた人・番号の範囲外・勝敗が決まった後。勝敗が決まった刻みでは戻らない。
func _check_limits() -> void:
	var sim := _fixture()
	_check(not sim.request_rewind_save(-1) and not sim.request_rewind_save(sim.n), "番号の範囲外は保存できない")
	var weak := _leader(sim, 2)
	while sim.alive[weak] == 1 and sim.native_tick < 3000:
		sim.step()
	_check(not sim.request_rewind_save(weak), "倒れた人は保存できない")
	var finished := _fixture()
	var tank := _leader(finished, 3)
	_steps(finished, 30)
	finished.request_rewind_save(tank)
	finished.step()
	finished.queue_battle_result("attack")
	finished.step()
	_check(finished.winner != -1 and not finished.request_rewind_save(tank) and not finished.rewind_can_save(tank),
		"勝敗が決まった後は保存できない")


# 保存の大きさの上限。
func _check_memory() -> void:
	var tiny := _fixture()
	tiny._rewind.memory_limit = 16
	tiny.request_rewind_save(_leader(tiny, 3))
	tiny.step()
	_check(tiny._rewind.stopped and tiny._rewind._warned and tiny._rewind.saves.is_empty()
		and not tiny.request_rewind_save(_leader(tiny, 3)), "1件で上限を超えると保存をやめる（警告は1回だけの印）")
	var two := _fixture()
	two.request_rewind_save(_leader(two, 3))
	two.step()
	var one := int(two._rewind.saves[_leader(two, 3)].bytes)
	two._rewind.memory_limit = one + one / 2
	two.request_rewind_save(_leader(two, 4))
	two.step()
	_check(two._rewind.saves.size() == 1 and two._rewind.saves.has(_leader(two, 3)) and two._rewind.total_bytes() <= two._rewind.memory_limit,
		"合計が上限を超える新しい保存はしない")
	two.request_rewind_save(_leader(two, 3))
	two.step()
	_check(two._rewind.saves.size() == 1 and int(two._rewind.saves[_leader(two, 3)].native_tick) == 3,
		"同じ人の上書きは合計に入る（古い分は数えない）")


# rules の battle_rewind：memory_mb だけ。使わなくなった欄は無視する。
func _check_settings() -> void:
	var box := Rewind.new()
	box.setup({})
	_check(box.memory_limit == 64 * 1048576 and box.saves.is_empty() and box.used.is_empty(), "既定値")
	var odd := Rewind.new()
	odd.setup({"battle_rewind": {"memory_mb": "x", "interval_sec": 1, "max_per_battle": 5, "always_record": true}})
	_check(odd.memory_limit == 64 * 1048576 and not "always_record" in odd, "型違いは既定値、使わなくなった欄は無視")
	var small := Rewind.new()
	small.setup({"battle_rewind": {"memory_mb": 8}})
	_check(small.memory_limit == 8 * 1048576, "memory_mb を読む")
	box.cut("a")
	box.cut("b")
	_check(box.last_cut == "a、b", "同じ刻みの区切りの理由をつなぐ")
	box.end_step()
	box.cut("c")
	_check(box.last_cut == "c", "次の刻みの区切りは理由を書き直す")


# 途中保存の版6（巻き戻した後）と版5（巻き戻していない）。読み込むと巻き戻しの保存は消える。
func _check_file_save() -> void:
	var programs := [{"name": "待機", "start": {"t": 0.0}, "tracks": [
		{"type": "person_hold", "at": 14.0, "person": "hero", "hold": true},
		{"type": "person_hold", "at": 20.0, "person": "hero", "hold": false}]},
		{"name": "合図", "start": {"t": 18.0}, "result_signal": "rw_done", "tracks": []}]
	var sim := _fixture({"gimmicks": programs})
	var plain := _fixture({"gimmicks": programs})
	if not _check(sim.prepare_checkpoint() and plain.prepare_checkpoint(), "保存の準備"):
		return
	_steps(plain, 30)
	plain.request_rewind_save(_leader(plain, 3))
	plain.step()
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(plain_state.version == 5 and not plain_state.has("rewound_ticks") and not plain_state.has("rewind"),
		"巻き戻していない戦闘は今と同じ版5（巻き戻しの保存は入れない）")
	var reader := _fixture({"gimmicks": programs})
	_check(reader.prepare_checkpoint() and reader.restore_checkpoint(plain_bytes) and reader.tick == 31
		and reader.native_tick == 31, "版5の保存を読める")
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	_advance_to(sim, 20)
	sim.request_rewind_save(weak)
	sim.request_rewind_save(tank)
	sim.step()
	_until_rewind(sim)
	var rewound := sim._rewound_ticks
	_check(rewound > 0 and sim.tick < 420, "物語の 420 より前に戻る（物語 %d）" % sim.tick)
	while sim.tick < 450:
		sim.step()
	_check(sim.scripted_squad_holds.has(0) and sim.tick - sim.native_tick == rewound, "巻き戻しの後に台本の待機が出た")
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 6 and state.rewound_ticks == rewound and state.rewind_used == 1, "巻き戻しの後の保存は版6")
	var loaded := _fixture({"gimmicks": programs})
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.tick == sim.tick
		and loaded.native_tick == sim.native_tick and loaded._rewind.rewinds == 1,
		"読み込むと物語の時計と C++ の刻みが保存時と同じ")
	_check(sim._rewind.saves.has(tank) and loaded._rewind.saves.is_empty() and loaded._rewind.pending.is_empty()
		and loaded._rewind.last_cut == "途中保存の読み込み" and not loaded.rewind_saved(tank),
		"読み込むと巻き戻しの保存は消える（取り直さない）")
	var hold_tick := -1
	var signal_tick := -1
	var cuts := 0
	while loaded.tick < 660:
		loaded._rewind.last_cut = ""
		loaded.step()
		if loaded._rewind.last_cut.contains("台本の指示"):
			cuts += 1
			hold_tick = loaded.tick
		if signal_tick < 0 and loaded.battle_signals().has("rw_done"):
			signal_tick = loaded.tick
	_check(cuts == 1 and hold_tick == 600 and not loaded.scripted_squad_holds.has(0),
		"実行済みの指示は再度出ず、まだの指示は予定の物語の時刻に1回だけ出る（%d 回、%d）" % [cuts, hold_tick])
	_check(signal_tick == 540, "結果の合図は予定の物語の時刻に出る（%d）" % signal_tick)
	var damaged := state.duplicate()
	damaged.rewound_ticks = -3
	var bad := var_to_bytes(damaged)
	bad.append_array(Sim._checkpoint_hash(bad))
	var other := _fixture({"gimmicks": programs})
	other.prepare_checkpoint()
	_check(not other.restore_checkpoint(bad) and other.checkpoint_problem.contains("版") and other.tick == 0,
		"負の rewound_ticks は拒否")


# 壊れたバイト列の保存へ戻そうとしても 0 を返し、戦闘は変わらない。
func _check_broken_save() -> void:
	var sim := _fixture()
	var twin := _fixture()
	var tank := _leader(sim, 3)
	_advance_to(sim, 100)
	sim.request_rewind_save(tank)
	_advance_to(sim, 200)
	_advance_to(twin, 200)
	sim._rewind.saves[tank].core = PackedByteArray([1, 2, 3])
	var result := sim._rewind_restore(tank)
	_check(result == 0 and sim.native_tick == 200 and sim._rewound_ticks == 0 and sim._rewind.rewinds == 0,
		"壊れた保存では 0 を返す")
	sim.step()
	twin.step()
	_check(sim.native.get_positions() == twin.native.get_positions() and sim.native.get_hp() == twin.native.get_hp()
		and sim.native_tick == twin.native_tick, "戦闘の状態（位置・体力・刻み）は変わらない")


# 耐久物の状態の名前（マスが変わらない「傷んだ」「燃えている」）は保存の値へ戻す。
func _check_structure_names() -> void:
	var burn := {"name": "火の粉", "start": {"t": 0.0}, "tracks": [
		{"type": "hazard", "t0": 1.0, "t1": 60.0, "shape": "rect", "rect": [[TOWER.x, TOWER.y], [TOWER.x, TOWER.y]], "dps": 40.0}]}
	var sim := _fixture({"tower": true, "gimmicks": [burn]})
	if not _check(sim.structures.list.size() == 1, "耐久物を置く"):
		return
	var tank := _leader(sim, 3)
	_steps(sim, 10)
	sim.request_rewind_save(tank)
	sim.step()
	var tower: Dictionary = sim.structures.list[0]
	while tower.state != "burning" and sim.native_tick < 1800 and sim.winner == -1:
		sim.step()
	var expected: String = sim._rewind.saves[tank].structures[0]
	_check(int(sim._rewind.saves[tank].native_tick) == 11, "燃えるまでの間に区切りは無い")
	_check(tower.state == "burning" and expected != "burning", "保存の後に耐久物が燃える（保存の時 %s）" % expected)
	sim.view_events.clear()
	sim._rewind_restore(tank)
	var notes := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "object_state")
	_check(tower.state == expected and String(tower.ob.get("state", "normal")) == expected and notes.size() == 1
		and notes[0].state == expected and notes[0].index == 0, "状態の名前が保存の値に戻り、通知が出る")
	sim.view_events.clear()
	sim.step()
	_check(tower.state == expected and sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "object_state").is_empty(),
		"次の刻みで状態を変えない（体力と食い違わない）")


# 2回続けて戻しても時間制限の残りは延びない。
func _check_twice_deadline() -> void:
	var sim := _fixture()
	var tank := _leader(sim, 3)
	var post := _leader(sim, 4)
	_advance_to(sim, 60)
	sim.request_rewind_save(tank)
	_advance_to(sim, 240)
	var story_start := sim.tick
	var left_start := sim.time_limit_ticks() - sim.native_tick
	_check(sim._rewind_restore(tank) > 0, "1回目を戻す")
	var left_first := sim.time_limit_ticks() - sim.native_tick
	_steps(sim, 30)
	sim.request_rewind_save(post)
	_steps(sim, 90)
	_check(sim._rewind_restore(post) > 0, "2回目（ほかの人）を戻す")
	var left_second := sim.time_limit_ticks() - sim.native_tick
	var elapsed := sim.tick - story_start
	_check(sim._rewind.rewinds == 2 and left_first <= left_start and left_second <= left_start - elapsed,
		"2回続けて戻しても、残りは物語の時計で進んだ分だけ減る（始め %d、1回目 %d、2回目 %d、経過 %d）"
			% [left_start, left_first, left_second, elapsed])


# 撤退した使い手（体力が残ったまま戦場を出た）は戻さず、その人の保存を捨てる。
func _check_withdrawn_holder() -> void:
	var sim := _fixture()
	var archer := _leader(sim, 1)
	_advance_to(sim, 30)
	sim.request_rewind_save(archer)
	sim.step()
	_check(sim._rewind.saves.has(archer), "撤退の試験：撤退する使い手の保存がある")
	_check(sim.native.withdraw_squad(1), "撤退の試験：部隊を撤退させられる")
	var notes := _step_notes(sim)
	_check(sim.alive[archer] == 0 and sim.hp[archer] > 0.0, "撤退した使い手は体力が残ったまま戦場を出ている（体力 %s）" % [sim.hp[archer]])
	_check(notes.is_empty() and sim._rewound_ticks == 0 and sim.native_tick == 32, "撤退では巻き戻さない（知らせ %s、戻した刻み %d）" % [notes, sim._rewound_ticks])
	_check(not sim._rewind.saves.has(archer) and not sim._rewind.used.has(archer), "撤退した使い手の保存は捨てられ、使い切りにもならない")
	_steps(sim, 60)
	_check(sim._rewound_ticks == 0 and sim.alive[archer] == 0 and sim._rewind.saves.is_empty(), "その後も戻らない")


# 勝敗が決まった刻みに使い手が倒れても戻らない（勝敗が先）。味方の最後の2人が毒の穴で同じ刻みに倒れ、負けが決まる。
func _check_winner_first() -> void:
	var sim := _fixture({"pit": true})
	var a := _leader(sim, 5)
	var b := _leader(sim, 6)
	for squad in [0, 1, 4]:
		_check(sim.native.withdraw_squad(squad), "勝敗の試験：味方の部隊 %d を撤退させる" % squad)
	_advance_to(sim, 30)
	_check(sim.winner == -1 and sim.alive[a] == 1 and sim.alive[b] == 1, "勝敗の試験：穴の2人が残っているうちは勝敗が決まらない")
	sim.request_rewind_save(a)
	sim.step()
	_check(sim._rewind.saves.has(a), "勝敗の試験：使い手の保存がある")
	var guard := 0
	while sim.winner == -1 and guard < 3000:
		sim.step()
		guard += 1
	_check(sim.winner == 1 and sim.alive[a] == 0 and sim.alive[b] == 0, "最後の味方が倒れて負けが決まる（勝者 %d）" % sim.winner)
	_check(sim._rewound_ticks == 0 and sim.hp[a] <= 0.0, "勝敗が決まった刻みに倒れても戻らない（戻した刻み %d）" % sim._rewound_ticks)
	_check(not sim._rewind.used.has(a) and sim.rewind_capture_calls == 1, "戻らなかったので使い切りにならず、新しく保存もしない")
	_steps(sim, 30)
	_check(sim.winner == 1 and sim._rewound_ticks == 0 and sim.alive[a] == 0, "その後も勝敗は動かず、戻らない")


# ---------- #1468 段階C：持ち主と使い手（BATTLE-REWIND-PARTS.md §1.1・§1.7・§8 C） ----------

# 持ち主（弱い的）と使い手（硬い的）を分けた保存：持ち主が倒れたら1回戻り、もう戻った印は使い手に付く。
#   同じ使い手が別の人に保存し直すと、前の保存は消える（使い手ごとに1件）。
func _check_holder_and_caster() -> void:
	var sim := _fixture()
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	_advance_to(sim, 30)
	_check(sim.request_rewind_save(tank, weak) and sim.rewind_holder(tank) == weak and sim.rewind_saved(tank)
		and not sim.rewind_saved(weak), "持ち主と使い手を分けて保存を受け付け、保存は使い手のもの")
	sim.step()
	var saved: Dictionary = sim._rewind.saves.get(tank, {})
	_check(sim._rewind.saves.size() == 1 and int(saved.get("holder", -1)) == weak and int(saved.get("caster", -1)) == tank
		and int(saved.get("skill_type", 0)) == -1 and int(saved.get("native_tick", 0)) == 31,
		"保存の1件に持ち主・使い手・技の型が入る（%s）" % [[saved.get("holder"), saved.get("caster"), saved.get("skill_type")]])
	var notes := _until_rewind(sim)
	_check(notes.size() == 1 and notes[0].source == tank and notes[0].get("holder") == weak and sim.native_tick == 31
		and sim.alive[weak] == 1 and sim.alive[tank] == 1, "持ち主が倒れたら使い手の保存の時へ1回戻る（%s）" % [notes])
	_check(sim._rewind.used.has(tank) and not sim._rewind.used.has(weak) and sim._rewind.saves.is_empty(),
		"もう戻った印は使い手に付く（%s）" % [sim._rewind.used.keys()])
	_check(not sim.request_rewind_save(tank, weak) and not sim.request_rewind_save(tank) and not sim.rewind_can_save(tank, weak),
		"戻った使い手は、だれを持ち主にしてももう保存できない")
	_check(sim.request_rewind_save(weak), "持ち主だった人は自分の保存ができる（使い手で数える）")
	var swap := _fixture()
	var s_mover := _leader(swap, 0)
	var s_archer := _leader(swap, 1)
	var s_post := _leader(swap, 4)
	_advance_to(swap, 10)
	swap.request_rewind_save(s_post, s_archer)
	swap.step()
	_check(swap.request_rewind_save(s_post, s_mover), "同じ使い手が別の持ち主で保存し直す")
	swap.step()
	_check(swap._rewind.saves.size() == 1 and int(swap._rewind.saves[s_post].holder) == s_mover
		and int(swap._rewind.saves[s_post].native_tick) == 12 and swap.rewind_holder(s_post) == s_mover,
		"前の保存（持ち主が弓）は消え、新しい持ち主の1件だけ")


# 使い手が倒れても戻らず保存は残る。その後に持ち主が倒れたら戻り、使い手も保存の時の状態で生き返る。
func _check_caster_falls_first() -> void:
	var sim := _fixture({"spare": true})
	if not _check(sim.native.has_method("adjust_unit_hp"), "戦闘コアに体力の変更（段階A）がある"):
		return
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	_advance_to(sim, 20)
	_check(sim.request_rewind_save(weak, tank), "使い手＝弱い的、持ち主＝硬い的で保存を受け付ける")
	sim.step()
	var quiet := true
	while sim.alive[weak] == 1 and sim.native_tick < 3000 and sim.winner == -1:
		quiet = _step_notes(sim).is_empty() and quiet
	_check(quiet and sim.alive[weak] == 0 and sim._rewind.saves.has(weak) and sim.rewind_saved(weak),
		"使い手が倒れても戻らず、保存は残る（刻み %d）" % sim.native_tick)
	sim.native.adjust_unit_hp(tank, -10000000.0)
	var notes := _step_notes(sim)
	_check(notes.size() == 1 and notes[0].source == weak and sim.native_tick == 21 and sim.alive[weak] == 1
		and sim.alive[tank] == 1 and sim.winner == -1, "持ち主が倒れたら戻り、使い手も生き返る（%s、刻み %d）" % [notes, sim.native_tick])


# 持ち主が撤退したら保存を捨てる（戻らず、使い切りにもならない）。
func _check_holder_withdrawn() -> void:
	var sim := _fixture()
	var archer := _leader(sim, 1)
	var post := _leader(sim, 4)
	_advance_to(sim, 30)
	sim.request_rewind_save(post, archer)
	sim.step()
	_check(sim._rewind.saves.has(post) and sim.native.withdraw_squad(1), "持ち主（弓）の部隊を撤退させる")
	var notes := _step_notes(sim)
	_check(notes.is_empty() and sim._rewound_ticks == 0 and not sim._rewind.saves.has(post) and not sim._rewind.used.has(post),
		"持ち主が撤退したら保存を捨て、使い手は使い切りにならない")


# 保存できない持ち主：別の陣営・建物・倒れた人・範囲外は false。
func _check_holder_limits() -> void:
	var sim := _fixture({"tower": true})
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	var post := _leader(sim, 4)
	_check(not sim.request_rewind_save(post, weak) and not sim.rewind_can_save(post, weak), "別の陣営の持ち主は保存できない")
	_check(not sim.request_rewind_save(post, sim.n) and not sim.request_rewind_save(post, 100000), "範囲外の持ち主は保存できない")
	var fixed: PackedByteArray = sim.native.get_fixed_units()
	var tower := -1
	for i in sim.n:
		if i < fixed.size() and fixed[i] != 0:
			tower = i
	_check(tower >= 0 and sim.team[tower] == sim.team[tank] and not sim.request_rewind_save(tank, tower),
		"建物の持ち主は保存できない（建物 %d）" % tower)
	while sim.alive[weak] == 1 and sim.native_tick < 3000 and sim.winner == -1:
		sim.step()
	_check(sim.alive[weak] == 0 and not sim.request_rewind_save(tank, weak), "倒れた持ち主は保存できない")
	_check(sim._rewind.saves.is_empty() and sim._rewind.pending.is_empty(), "どれも要求に残らない")


# 区切りの後の取り直しは同じ持ち主で行い、持ち主が倒れていれば取り直さない。
func _check_holder_cuts() -> void:
	var sim := _fixture()
	var weak := _leader(sim, 2)
	var tank := _leader(sim, 3)
	_steps(sim, 20)
	sim.request_rewind_save(tank, weak)
	_steps(sim, 20)
	sim._rewind_units -= 1
	sim.step()
	_check(sim._rewind.last_cut.contains("ユニット・部隊が増えた") and int(sim._rewind.saves[tank].native_tick) == 41
		and int(sim._rewind.saves[tank].holder) == weak, "区切りの後、同じ持ち主で取り直す")
	var probe := _fixture({"start": false})
	while probe.alive[_leader(probe, 2)] == 1 and probe.native_tick < 3000:
		probe.step()
	_advance_to(sim, probe.native_tick - 1)
	sim._rewind_units -= 1
	var notes := _step_notes(sim)
	_check(notes.is_empty() and sim.alive[weak] == 0 and sim.alive[tank] == 1 and not sim._rewind.saves.has(tank)
		and sim._rewind.pending.is_empty() and not sim._rewind.used.has(tank),
		"区切りと同じ刻みに持ち主が倒れたら戻らず、取り直しもしない（使い手は生きている）")
