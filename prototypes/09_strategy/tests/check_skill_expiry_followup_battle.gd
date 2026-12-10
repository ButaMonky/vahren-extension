# 追尾弾が射程を使い切った地点での派生と、標的消失との違いを確かめる。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const VolleyFlight := preload("res://scripts/strategy/projectile_volley_preview.gd")
const ORIGIN := Vector2(3.5, 5.5)
const TARGET := Vector2(7.5, 5.5)
const EXPIRY := Vector2(4.5, 5.5)
var failed := 0
var passed := 0


func _initialize() -> void:
	if not ClassDB.class_exists("BattleNative"):
		push_error("BattleNative を読み込めない")
		quit(1)
		return
	_check_termination(false, true)
	_check_termination(false, false)
	_check_termination(true, true)
	_check_termination(false, true, true)
	_check_independent(false)
	_check_independent(true)
	_check_flight_interval(0.1)
	_check_flight_interval(0.15)
	_check_child_shot()
	_check_child_selection()
	_check_child_limit()
	_check_field_options()
	_check_terminal_children()
	_check_mixed_followups()
	_check_multi_stage_followup()
	_check_ground_expiration()
	print("射程切れの派生　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _fixture(on_expiry: bool, hit: bool, independent := false, flight_interval := 0.0, child := false, selection := "", seed := 83, field_groups := {}, tick_rate := 30) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var height_map := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	height_map.resize(144)
	walk.resize(144)
	cost.resize(144)
	walk.fill(1)
	cost.fill(10)
	battle.set_map(12, 12, height_map, walk, cost, height_map)
	battle.set_rules({"tick_rate": tick_rate, "damage_random": 0.0})
	var shooter := {
		"hp": 100, "atk": 20, "range": 8.0, "radius": 0.35, "speed": 0.0,
		"ranged": true, "cooldown": 2.0, "homing_shot": {"speed": 15.0, "distance": 2.0 if child else (8.0 if hit else 1.0)},
		"impact_field": {"radius": 1.25, "duration": 0.4, "interval": 0.2, "atk_factor": 0.5},
		"impact_field_delay": 0.4,
		"impact_field_trigger": "range_end" if on_expiry else "hit",
	}
	if independent:
		shooter.range_end_field = {"radius": 2.25, "duration": 0.4, "interval": 0.2, "atk_factor": 0.75}
		shooter.range_end_field_delay = 0.2
	if flight_interval > 0.0:
		shooter.flight_field = {"radius": 0.5, "duration": 0.1, "interval": 0.1, "atk_factor": 0.5}
		shooter.flight_field_interval = flight_interval
	if child:
		shooter.homing_child = {"speed": 30.0, "distance": 5.0, "interval": 0.1, "power": 0.5}
	if not selection.is_empty():
		shooter.homing_children = {"mode": selection, "interval": 0.1, "power": 0.5,
			"projectiles": [{"speed": 30.0, "distance": 0.8}, {"speed": 45.0, "distance": 0.8}]}
	shooter.merge(field_groups, true)
	battle.add_unit_type(shooter)
	battle.add_unit_type({"hp": 100, "atk": 0, "range": 0.0, "radius": 0.35,
		"speed": 0.0, "ranged": true})
	battle.begin(seed)
	battle.add_squad(0, 0, ORIGIN, Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET + (Vector2(2.0, 0.0) if flight_interval > 0.0 else Vector2.ZERO), Vector2.LEFT)
	battle.add_squad(1, 1, TARGET + Vector2(2.0 if flight_interval > 0.0 else 0.0, 3.0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _check_termination(lose_target: bool, on_expiry: bool, hit := false) -> void:
	var battle := _fixture(on_expiry, hit)
	for step in 45:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			break
	var fired: int = battle.get_tick()
	_check(not battle.get_homing_shots().is_empty(), "弾が出た")
	if lose_target:
		battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4,
			"t0": fired + 1, "t1": fired + 2, "dps": 9000.0})
	var bytes: PackedByteArray = battle.capture_checkpoint()
	_check(bytes.size() >= 8 and bytes.decode_u32(4) == (3 if on_expiry else 2),
		"新設定を使う戦闘だけ保存の版を上げる")
	var restored: Object = ClassDB.instantiate("BattleNative")
	var restored_ok: bool = not bytes.is_empty() and restored.restore_checkpoint(bytes)
	_check(restored_ok, "弾が飛んでいる途中から再開できる")
	if not restored_ok:
		return
	var start := -1
	var placement := Vector2.INF
	var equal := true
	var pulses := PackedInt32Array()
	for offset in range(1, 31):
		battle.step()
		restored.step()
		var field: PackedFloat32Array = battle.get_ground_fields()
		equal = equal and field == restored.get_ground_fields() and battle.checksum() == restored.checksum()
		if not battle.get_area_impacts().is_empty():
			pulses.append(battle.get_tick())
		if start < 0 and field.size() == 7:
			start = battle.get_tick()
			placement = Vector2(field[1], field[2])
	_check(equal, "再開しても同じ時刻と位置で動く")
	if lose_target:
		_check(battle.get_hp()[1] == 0.0 and start < 0, "標的消失を射程切れとして扱わない")
	elif hit:
		_check(battle.get_hp()[1] < 100.0 and start < 0, "射程切れ設定では命中しても派生しない")
	elif on_expiry:
		_check(start == fired + 2 + 12 and placement.is_equal_approx(EXPIRY),
			"射程を使い切った地点から0.4秒後に発生する")
		_check(pulses == PackedInt32Array([start, start + 6]), "予約は一度だけで、設置技が二度作用する")
	else:
		_check(start < 0, "命中設定では射程切れで発生しない")


func _check_independent(hit: bool) -> void:
	var battle := _fixture(false, hit, true)
	for tick in 45:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			break
	var fired: int = battle.get_tick()
	var expected_tick := fired + (20 if hit else 8)
	var expected_center := TARGET if hit else EXPIRY
	var expected_radius := 1.25 if hit else 2.25
	var data: PackedByteArray = battle.capture_checkpoint()
	var restored: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = data.size() >= 8 and data.decode_u32(4) == 4 and restored.restore_checkpoint(data)
	_check(loaded, "2種類の派生を持つ弾を版4の保存から再開できる")
	if not loaded:
		return
	var observed := false
	var replay_same := true
	for offset in range(1, 32):
		battle.step()
		restored.step()
		var fields: PackedFloat32Array = battle.get_ground_fields()
		replay_same = replay_same and fields == restored.get_ground_fields() and battle.checksum() == restored.checksum()
		if not observed and not fields.is_empty():
			var channels: PackedByteArray = battle.get_ground_field_range_ends()
			_check(channels == PackedByteArray([int(not hit)]) and channels == restored.get_ground_field_range_ends(),
				"発動条件を区別したまま描画へ渡す")
			observed = fields.size() == 7 and battle.get_tick() == expected_tick \
				and Vector2(fields[1], fields[2]).is_equal_approx(expected_center) and fields[3] == expected_radius
	_check(observed, "命中なら命中用、飛距離切れなら別に指定した設置技が所定の地点と刻みで出る")
	_check(replay_same, "保存して開き直しても選ばれる設置技が同じ")


func _check_flight_interval(period: float) -> void:
	var battle := _fixture(false, true, true, period)
	for step in 45:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			break
	var fired: int = battle.get_tick()
	var starts := PackedInt32Array()
	var positions := PackedVector2Array()
	var restored: Object = ClassDB.instantiate("BattleNative")
	var replaying := false
	var equal := true
	for elapsed in range(1, 26):
		battle.step()
		var fields: PackedFloat32Array = battle.get_ground_fields()
		for index in range(0, fields.size(), 7):
			if fields[index + 3] == 0.5 and fields[index + 4] == 0.0:
				starts.append(battle.get_tick() - fired)
				positions.append(Vector2(fields[index + 1], fields[index + 2]))
		if elapsed == 5:
			var data: PackedByteArray = battle.capture_checkpoint()
			replaying = restored.restore_checkpoint(data)
			_check(replaying, "複数のきっかけを設定した弾の飛行中に保存して再開できる")
		elif replaying:
			restored.step()
			equal = equal and restored.get_ground_fields() == fields and restored.checksum() == battle.checksum()
	var expected := PackedInt32Array([3, 6, 9]) if period == 0.1 else PackedInt32Array([5, 9])
	var expected_positions := PackedVector2Array()
	for offset in expected:
		expected_positions.append(ORIGIN + Vector2(0.5 * offset, 0))
	_check(starts == expected, "端数を含む時間間隔でも飛行中だけ設置する（%s秒）" % period)
	_check(positions == expected_positions, "毎回その刻みに通った地点へ設置する")
	_check(replaying and equal, "再開後も周期の位相、設置位置、戦闘結果が同じ")


func _check_child_shot() -> void:
	var battle := _fixture(false, false, false, 0.0, true)
	for step in 45:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			break
	for step in 3:
		battle.step()
	var shots: PackedVector2Array = battle.get_homing_shots()
	_check(shots.size() == 2 and shots[1].is_equal_approx(ORIGIN + Vector2(1.5, 0)),
		"発射から3刻み後、親弾が飛んでいる地点に子弾が出る")
	var data: PackedByteArray = battle.capture_checkpoint()
	var restored: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = data.size() >= 8 and data.decode_u32(4) == 6 and restored.restore_checkpoint(data)
	_check(loaded, "親弾と子弾が飛行中に版6の途中保存を再開できる")
	if loaded:
		_check(restored.get_homing_shot_children() == PackedByteArray([0, 1]),
			"保存から再開しても親弾と子弾を識別できる")
	if not loaded:
		return
	var equal := true
	var flagged := false
	for step in 9:
		battle.step()
		restored.step()
		var events: PackedFloat32Array = battle.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and (int(events[row + 3]) & 128) != 0:
				flagged = true
		equal = equal and events == restored.get_events() and battle.checksum() == restored.checksum()
	_check(flagged and battle.get_hp()[1] == 90.0 and battle.get_homing_shots().is_empty(),
		"親弾が消えた後、子弾だけが届き半分の威力で命中する")
	_check(equal, "保存から再開しても子弾の命中時刻・結果が変わらない")


func _check_child_selection() -> void:
	var probe := _fixture(false, true, false, 0.1, false, "ordered")
	_check(probe.has_method("get_homing_child_slots"), "発射した子弾を候補番号で確認できる")
	if not probe.has_method("get_homing_child_slots"):
		return
	_check(_child_selection("ordered", 83, true) == PackedInt32Array([0, 1, 0]),
		"飛行中に候補を順に使い、末尾の次は先頭に戻る")
	_check(_child_selection("together", 83) == PackedInt32Array([0, 1, 0, 1, 0, 1]),
		"同時発射は各周期で候補全部を登録順に出す")
	var sampled := {}
	for seed in range(80, 88):
		var result := _child_selection("random", seed, seed == 83)
		_check(result.size() == 3 and not result.has(-1), "抽選では各周期に候補を1つ出す")
		for slot in result:
			sampled[slot] = true
	_check(sampled.size() == 2, "複数の戦闘の種で、どちらの候補も選ばれる")


func _child_selection(mode: String, seed: int, save_during := false) -> PackedInt32Array:
	var battle := _fixture(false, true, false, 0.1, false, mode, seed)
	for step in 90:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			break
	var sequence := PackedInt32Array()
	var resumed: Object = ClassDB.instantiate("BattleNative")
	var equal := true
	for age in range(1, 13):
		battle.step()
		if age in [3, 6, 9]:
			var slots: PackedInt32Array = battle.get_homing_child_slots()
			for slot in slots:
				if slot >= 0:
					sequence.append(slot)
		if save_during and age == 3:
			var snapshot: PackedByteArray = battle.capture_checkpoint()
			var loaded: bool = snapshot.size() >= 8 and snapshot.decode_u32(4) == 7 and resumed.restore_checkpoint(snapshot)
			_check(loaded, "候補を指定した戦闘を発射途中の版7から再開する")
			if not loaded:
				return sequence
		elif save_during and age > 3:
			resumed.step()
			equal = equal and battle.get_homing_child_slots() == resumed.get_homing_child_slots() \
				and battle.get_homing_shots() == resumed.get_homing_shots() and battle.checksum() == resumed.checksum()
	if save_during:
		_check(equal, "保存から再開しても候補と座標が同じ")
	return sequence


func _check_child_limit() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_homing_child_slots"):
		return
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(400)
	walk.resize(400)
	costs.resize(400)
	walk.fill(1)
	costs.fill(10)
	battle.set_map(20, 20, heights, walk, costs, heights)
	battle.set_rules({"tick_rate": 30})
	var child := {"speed": 0.1, "distance": 8.0}
	battle.add_unit_type({"hp": 100, "atk": 1, "range": 24.0, "speed": 0.0, "ranged": true,
		"cooldown": 0.0, "homing_shot": {"speed": 0.5, "distance": 8.0},
		"homing_children": {"mode": "together", "interval": 0.1, "power": 0.5, "projectiles": [child, child, child]}})
	battle.add_unit_type({"hp": 10000, "atk": 0, "range": 0.0, "speed": 0.0})
	battle.begin(83)
	for index in 86:
		battle.add_squad(0, 0, Vector2(1.5 + index % 10, 1.5 + floorf(index / 10.0)), Vector2.RIGHT)
	battle.add_squad(1, 1, Vector2(14.5, 6.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	for step in 12:
		battle.step()
	var counts := PackedInt32Array([0, 0, 0])
	for slot: int in battle.get_homing_child_slots():
		if slot >= 0:
			counts[slot] += 1
	_check(counts == PackedInt32Array([85, 85, 85]),
		"空きが候補数に足りない最後の周期は、同時発射の全候補を見送る")


func _check_field_options() -> void:
	var fields := [{"radius": 1.25, "duration": 0.4, "interval": 0.2, "atk_factor": 0.1},
		{"radius": 2.25, "duration": 0.4, "interval": 0.2, "atk_factor": 0.1}]
	var options := {"fields": fields, "mode": "together", "time": 0.2}
	for hit: bool in [false, true]:
		var battle := _fixture(false, hit, false, 0.0, false, "", 83,
			{"field_options": {"impact" if hit else "range_end": options}, "impact_field": {}})
		if not battle.has_method("get_ground_field_slots"):
			_check(false, "設置技の候補を実戦で読み出せる")
			return
		for step in 75:
			battle.step()
			if not battle.get_ground_field_slots().is_empty():
				break
		var visible: PackedFloat32Array = battle.get_ground_fields()
		var center := TARGET if hit else EXPIRY
		_check(battle.get_ground_field_slots() == PackedInt32Array([0, 1])
			and visible.size() == 14 and visible[3] == 1.25 and visible[10] == 2.25
			and Vector2(visible[1], visible[2]).is_equal_approx(center)
			and Vector2(visible[8], visible[9]).is_equal_approx(center),
			"命中・射程切れの地点に候補ごとの半径で設置する")
		var saved: PackedByteArray = battle.capture_checkpoint()
		_check(saved.decode_u32(4) == 8 and battle.restore_checkpoint(saved),
			"設置技の候補つき戦闘を保存して再開する")
		_check(battle.get_ground_field_slots() == PackedInt32Array([0, 1]),
			"再開しても候補の番号が同じ")
	var ordered := options.duplicate()
	ordered.mode = "ordered"
	var battle := _fixture(false, true, false, 0.0, false, "", 83,
		{"field_options": {"impact": ordered}, "impact_field": {}})
	var sequence: Array[int] = []
	var sequential_save: Object = ClassDB.instantiate("BattleNative")
	var sequential_loaded := false
	var sequential_same := true
	for step in 225:
		battle.step()
		var slots: PackedInt32Array = battle.get_ground_field_slots()
		if sequential_loaded:
			sequential_save.step()
			sequential_same = sequential_same and sequential_save.get_ground_field_slots() == slots
		if not slots.is_empty() and (sequence.is_empty() or sequence.back() != slots[0]):
			sequence.append(slots[0])
			if sequence.size() == 1:
				sequential_loaded = sequential_save.restore_checkpoint(battle.capture_checkpoint())
	_check(sequential_loaded and sequential_same, "順番の途中から再開しても、次に選ぶ候補を保つ")
	_check(sequence == [0, 1, 0], "同じ術者が命中を繰り返すと候補を順に選ぶ")


	var wind := options.duplicate()
	wind.time = 0.1
	wind.mode = "ordered"
	var distant := {"field_options": {"flight": wind}, "impact_field": {},
		"homing_shot": {"speed": 4.0, "distance": 8.0}}
	battle = _fixture(false, true, false, 0.0, false, "", 83, distant)
	for step in 100:
		battle.step()
		if battle.get_ground_field_slots().size() >= 3:
			break
	_check(battle.get_ground_field_slots() == PackedInt32Array([0, 1, 0])
		and battle.get_ground_field_channels() == PackedByteArray([2, 2, 2]),
		"飛行中の候補は弾ごとに順番を繰り返し、命中用と区別できる")
	battle = _fixture(false, true, false, 0.0, false, "", 83, distant, 5)
	var slow_slots: Array[int] = []
	for step in 80:
		battle.step()
		var slots: PackedInt32Array = battle.get_ground_field_slots()
		if not slots.is_empty() and (slow_slots.is_empty() or slow_slots.back() != slots[-1]):
			slow_slots.append(slots[-1])
		if slow_slots.size() == 3:
			break
	_check(slow_slots == [0, 1, 0], "設置間隔が1刻み未満でも候補を飛ばさず1刻みごとに選ぶ")
	var random := options.duplicate()
	random.mode = "random"
	var chosen := {}
	var exactly_one := true
	var resumed_same := true
	for seed in range(80, 88):
		battle = _fixture(false, true, false, 0.0, false, "", seed,
			{"field_options": {"impact": random}, "impact_field": {}})
		for step in 55:
			battle.step()
			if not battle.get_homing_shots().is_empty():
				break
		var resumed: Object = ClassDB.instantiate("BattleNative")
		if not resumed.restore_checkpoint(battle.capture_checkpoint()):
			resumed_same = false
			continue
		for step in 40:
			battle.step()
			resumed.step()
			var slots: PackedInt32Array = battle.get_ground_field_slots()
			resumed_same = resumed_same and slots == resumed.get_ground_field_slots()
			if not slots.is_empty():
				exactly_one = exactly_one and slots.size() == 1
				chosen[slots[0]] = true
				break
	_check(exactly_one and chosen.has(0) and chosen.has(1), "抽選は1回につき候補を1種類だけ選ぶ")
	_check(resumed_same, "飛行中に保存しても再開後の抽選結果は同じ")


func _check_terminal_children() -> void:
	var options := {"power": 0.5, "mode": "together", "projectiles": [
		{"speed": 12.0, "distance": 8.0}, {"speed": 18.0, "distance": 8.0}]}
	for hit: bool in [true, false]:
		var key := "impact" if hit else "range_end"
		var battle := _fixture(false, hit, false, 0.0, false, "", 83,
			{"homing_terminal_children": {key: options}, "impact_field": {}})
		var child_ready := false
		var expected_slots := PackedInt32Array([8, 9] if hit else [16, 17])
		var origin := TARGET if hit else EXPIRY
		for step in 75:
			battle.step()
			if battle.get_homing_child_slots() == expected_slots:
				child_ready = true
				var shots: PackedVector2Array = battle.get_homing_shots()
				_check(shots[0].is_equal_approx(origin) and shots[1].is_equal_approx(origin),
					"命中・射程切れの地点から全候補が出る")
				break
		_check(child_ready, "終点で指定した追尾子弾を放つ")
		if not child_ready:
			continue
		var saved: PackedByteArray = battle.capture_checkpoint()
		var restored: Object = ClassDB.instantiate("BattleNative")
		var loaded: bool = saved.decode_u32(4) == 9 and restored.restore_checkpoint(saved)
		_check(loaded, "終点から出た子弾を飛行中の版9から再開できる")
		if not loaded:
			continue
		var same := true
		var hits := {}
		for step in 25:
			battle.step()
			restored.step()
			var events: PackedFloat32Array = battle.get_events()
			for row in range(0, events.size(), 5):
				var flags := int(events[row + 3])
				if int(events[row]) == 0 and flags & 128:
					hits[((flags >> 8) & 31) - 1] = true
			same = same and events == restored.get_events() and battle.checksum() == restored.checksum()
		_check(same and hits.has(expected_slots[0]) and hits.has(expected_slots[1]),
			"再開後も各終点の候補が正しく実命中する")


	var ordered := options.duplicate()
	ordered.mode = "ordered"
	ordered.power = 0.05
	var cycling := _fixture(false, true, false, 0.0, false, "", 83,
		{"homing_terminal_children": {"impact": ordered}, "impact_field": {}, "atk": 5.0})
	var sequence := PackedInt32Array()
	var continuation: Object = ClassDB.instantiate("BattleNative")
	var replaying := false
	var same_order := true
	for step in 230:
		cycling.step()
		var slots: PackedInt32Array = cycling.get_homing_child_slots()
		if replaying:
			continuation.step()
			same_order = same_order and slots == continuation.get_homing_child_slots()
		if not slots.is_empty() and slots[0] >= 8:
			sequence.append(slots[0])
			if sequence.size() == 1:
				replaying = continuation.restore_checkpoint(cycling.capture_checkpoint())
			if sequence.size() == 3:
				break
	_check(sequence == PackedInt32Array([8, 9, 8]) and replaying and same_order,
		"命中を繰り返すと候補が順番に出て、途中保存からも同じ順で続く")

	var lottery := options.duplicate()
	lottery.mode = "random"
	var picks := {}
	var single := true
	for seed in range(80, 88):
		var attempt := _fixture(false, false, false, 0.0, false, "", seed,
			{"homing_terminal_children": {"range_end": lottery}, "impact_field": {}})
		var chosen := false
		for step in 80:
			attempt.step()
			var slots: PackedInt32Array = attempt.get_homing_child_slots()
			if 16 in slots or 17 in slots:
				chosen = true
				single = single and slots.size() == 1
				picks[slots[0]] = true
				break
		single = single and chosen
	_check(single and picks.has(16) and picks.has(17), "射程切れの抽選は毎回候補を1種類だけ選ぶ")

	var fallback := options.duplicate()
	fallback.mode = "ordered"
	fallback.power = 0.05
	var setup := {"homing_terminal_children": {"impact": fallback, "range_end": fallback}, "impact_field": {}, "atk": 150.0}
	var battle := _fixture(false, true, false, 0.0, false, "", 83, setup)
	var other_hit := false
	for step in 90:
		battle.step()
		var events: PackedFloat32Array = battle.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and int(events[row + 2]) == 2 and int(events[row + 3]) & 128:
				other_hit = true
		if other_hit:
			break
	_check(battle.get_alive()[1] == 0 and other_hit, "元の標的を倒した場合は近くの生きた敵を追う")
	var preview := VolleyFlight.new(Skill.homing_shot("予備の敵に当たる子弾"), -1, false, 1)
	var sample := preview._snapshot(battle)
	var hits: Array = sample.child_hits
	_check(hits.size() == 1 and hits[0].slot == 8
		and hits[0].center == battle.get_positions()[2], "下見は予備の敵の座標に命中ガイドを描く")
	battle = _fixture(false, true, false, 0.0, false, "", 83, setup)
	while battle.get_homing_shots().is_empty() and battle.get_tick() < 60:
		battle.step()
	var launched: int = battle.get_tick()
	battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4, "t0": launched + 1, "t1": launched + 2, "dps": 9000.0})
	var no_child := true
	for step in 20:
		battle.step()
		for slot: int in battle.get_homing_child_slots():
			no_child = no_child and slot < 0
	_check(battle.get_alive()[1] == 0 and no_child, "飛行中の標的消失では終点の子弾を出さない")


func _check_mixed_followups() -> void:
	var field := {"radius": 1.25, "duration": 0.2, "interval": 0.15, "atk_factor": 0.1}
	var child := {"speed": 5.0, "distance": 8.0}
	var settings := {"impact_field": {}, "homing_shot": {"speed": 5.0, "distance": 8.0},
		"field_options": {"flight": {"fields": [field], "time": 0.1, "mode": "ordered"}},
		"homing_children": {"projectiles": [child], "mode": "ordered", "interval": 0.1, "power": 0.1},
		"homing_mixed": {"flight": {"order": [1, -1], "mode": "ordered", "interval": 0.1}}}
	var battle := _fixture(false, true, false, 0.0, false, "", 83, settings)
	while battle.get_homing_shots().is_empty() and battle.get_tick() < 60:
		battle.step()
	var saved: PackedByteArray = battle.capture_checkpoint()
	var continued: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = saved.decode_u32(4) == 10 and continued.restore_checkpoint(saved)
	_check(loaded, "混在する候補つきの戦闘を版10から再開")
	for frame in 3:
		battle.step()
		if loaded:
			continued.step()
	_check(battle.get_ground_field_slots() == PackedInt32Array([0])
		and battle.get_homing_child_slots() == PackedInt32Array([-1]), "混在の順番で最初は設置技だけが出る")
	for frame in 3:
		battle.step()
		if loaded:
			continued.step()
	_check(battle.get_ground_field_slots() == PackedInt32Array([0])
		and battle.get_homing_child_slots() == PackedInt32Array([-1, 0]), "次の周期は既存の設置技を残して子弾だけを出す")
	_check(loaded and continued.checksum() == battle.checksum()
		and continued.get_homing_child_slots() == battle.get_homing_child_slots(), "混在する順番は保存再開しても同じ")


	settings.field_options.impact = {"fields": [field], "mode": "ordered", "time": 0.0}
	settings.homing_terminal_children = {"impact": {"projectiles": [child], "mode": "ordered", "power": 0.1}}
	settings.homing_mixed = {"impact": {"order": [1, -1], "mode": "together"}}
	settings.erase("homing_children")
	settings.field_options.erase("flight")
	battle = _fixture(false, true, false, 0.0, false, "", 83, settings)
	var together := false
	for frame in 75:
		battle.step()
		if not battle.get_ground_field_slots().is_empty() or 8 in battle.get_homing_child_slots():
			together = battle.get_ground_field_slots() == PackedInt32Array([0]) and battle.get_homing_child_slots() == PackedInt32Array([8])
			break
	_check(together, "同時の条件では設置技と子弾が同じ刻みに出る")
	settings.homing_mixed.impact.mode = "random"
	var observed := {}
	var exactly_one := true
	for seed in range(80, 88):
		battle = _fixture(false, true, false, 0.0, false, "", seed, settings)
		var found := false
		for frame in 75:
			battle.step()
			var has_field: bool = 0 in battle.get_ground_field_slots()
			var has_child: bool = 8 in battle.get_homing_child_slots()
			if has_field or has_child:
				exactly_one = exactly_one and has_field != has_child
				observed[has_field] = true
				found = true
				break
		exactly_one = exactly_one and found
	_check(exactly_one and observed.size() == 2, "抽選は種類を混ぜたまま1回につき1候補だけ出す")


func _check_multi_stage_followup() -> void:
	var field := {"radius": 1.25, "duration": 0.2, "interval": 0.1, "atk_factor": 0.1}
	var child := {"speed": 5.0, "distance": 8.0, "next_profile": 1}
	var grandchild := {"speed": 9.0, "distance": 8.0, "next_profile": 0}
	var profiles := [
		{"impact": [{"mode": "ordered", "options": [{"field": field, "delay": 0.15}]}]},
		{"impact": [{"mode": "ordered", "options": [{"projectile": grandchild, "power": 0.5}]}]},
	]
	var settings := {"impact_field": {},
		"homing_terminal_children": {"range_end": {"projectiles": [child], "mode": "ordered", "power": 0.5}},
		"homing_chain_profiles": profiles}
	var battle := _fixture(false, false, false, 0.0, false, "", 83, settings)
	for frame in 75:
		battle.step()
		if 16 in battle.get_homing_child_slots():
			break
	var saved: PackedByteArray = battle.capture_checkpoint()
	var continued: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = saved.decode_u32(4) == 11 and continued.restore_checkpoint(saved)
	_check(loaded, "連鎖する子弾が飛行中の版11から再開")
	var first_hit := false
	var second_hit := false
	var third_field := false
	var same := true
	var pending: Object = ClassDB.instantiate("BattleNative")
	var pending_open := false
	var pending_same := true
	for frame in 45:
		battle.step()
		if loaded:
			continued.step()
			same = same and continued.get_events() == battle.get_events() and continued.checksum() == battle.checksum()
		var events: PackedFloat32Array = battle.get_events()
		for offset in range(0, events.size(), 5):
			var flags := int(events[offset + 3])
			if int(events[offset]) == 0 and flags & 128:
				first_hit = first_hit or ((flags >> 8) & 31) == 17
				second_hit = second_hit or (flags >> 13) == 2
		third_field = third_field or not battle.get_ground_fields().is_empty()
		if pending_open:
			pending.step()
			pending_same = pending_same and pending.get_ground_fields() == battle.get_ground_fields()
		elif second_hit and not third_field:
			pending_open = pending.restore_checkpoint(battle.capture_checkpoint())
	_check(pending_open and pending_same, "孫弾が予約した遅れ付きの設置技も途中保存で保持する")
	_check(first_hit and second_hit and third_field, "射程切れの子弾から孫弾を出し、孫弾の命中地点に設置技を置く")
	_check(loaded and same, "保存から再開しても、連鎖の発生順と結果が一致")


	var periodic := {"impact_field": {}, "homing_shot": {"speed": 5.0, "distance": 8.0},
		"homing_children": {"projectiles": [{"speed": 5.0, "distance": 0.5, "next_profile": 0}],
			"mode": "ordered", "power": 0.5, "interval": 0.1}}
	for channel: int in [1, 2]:
		var settings_for_channel := periodic.duplicate(true)
		var tag := "range_end" if channel == 1 else "flight"
		var group := {"mode": "ordered", "options": [{"field": field}]}
		if channel == 2:
			group.interval = 0.1
			settings_for_channel.homing_children.projectiles[0].distance = 3.0
		settings_for_channel.homing_chain_profiles = [{tag: [group]}]
		battle = _fixture(false, true, false, 0.0, false, "", 83, settings_for_channel)
		var found := false
		for frame in 75:
			battle.step()
			if 0 in battle.get_ground_field_chain_slots():
				found = channel in battle.get_ground_field_channels()
				break
		_check(found, "子弾の射程切れ・飛行中でもそれぞれの派生先を出す")


func _check_ground_expiration() -> void:
	var first_field := {"radius": 1.0, "duration": 0.2, "interval": 0.1, "atk_factor": 0.1, "next_profile": 1}
	var second_field := {"radius": 2.0, "duration": 0.2, "interval": 0.1, "atk_factor": 0.1, "next_profile": 0}
	var profiles := [
		{"range_end": [{"mode": "ordered", "options": [{"projectile": {"speed": 10.0, "distance": 5.0}, "power": 0.1}]}]},
		{"range_end": [{"mode": "ordered", "options": [{"field": second_field}]}]},
	]
	var battle := _fixture(false, false, false, 0.0, false, "", 83, {
		"homing_shot": {}, "impact_field": {}, "ground_field": first_field, "homing_chain_profiles": profiles})
	for frame in 75:
		battle.step()
		if not battle.get_ground_fields().is_empty():
			break
	var placed: int = battle.get_tick()
	var original: PackedFloat32Array = battle.get_ground_fields()
	var placed_center := Vector2(original[1], original[2]) if original.size() == 7 else Vector2.INF
	var saved: PackedByteArray = battle.capture_checkpoint()
	var continuation: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = saved.decode_u32(4) == 12 and continuation.restore_checkpoint(saved)
	_check(loaded, "設置技の終了前から版12で再開する")
	var followup_tick := -1
	var followup_center := Vector2.ZERO
	var shot_count := 0
	var same := true
	for frame in 23:
		battle.step()
		if loaded:
			continuation.step()
			same = same and continuation.get_events() == battle.get_events() and continuation.checksum() == battle.checksum()
		if battle.has_method("get_ground_field_chain_slots") and 1 in battle.get_ground_field_chain_slots() and followup_tick < 0:
			var next: PackedFloat32Array = battle.get_ground_fields()
			followup_tick = battle.get_tick()
			followup_center = Vector2(next[1], next[2])
		if 0 in battle.get_homing_chain_slots():
			shot_count += 1
	_check(followup_tick == placed + 7 and placed_center.is_equal_approx(followup_center),
		"持続終了まで待ち、元の中心に次の設置技を出す")
	_check(shot_count == 1 and loaded and same, "次の設置技からも子弾が一度だけ出て、保存再開でも同じ")


	# 設置だけは、元の敵がいなくなっても固定された地点で発生する。
	var abandoned := _fixture(false, false, false, 0.0, false, "", 83, {
		"homing_shot": {}, "impact_field": {}, "ground_field": first_field, "homing_chain_profiles": profiles})
	for frame in 75:
		abandoned.step()
		if not abandoned.get_ground_fields().is_empty():
			break
	var cast_tick: int = abandoned.get_tick()
	abandoned.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4,
		"t0": cast_tick + 1, "t1": cast_tick + 2, "dps": 9000.0})
	var spawned := false
	for frame in 13:
		abandoned.step()
		spawned = spawned or 1 in abandoned.get_ground_field_chain_slots()
	_check(abandoned.get_alive()[1] == 0 and spawned, "元の対象が消えても次の設置技は終了地点に出る")

	var removed := _fixture(false, false, false, 0.0, false, "", 83, {
		"homing_shot": {}, "impact_field": {}, "ground_field": first_field, "homing_chain_profiles": profiles})
	for frame in 75:
		removed.step()
		if not removed.get_ground_fields().is_empty():
			break
	var transformed: bool = removed.transform_unit(0, 1)
	var unwanted := false
	for frame in 15:
		removed.step()
		unwanted = unwanted or not removed.get_ground_fields().is_empty() or not removed.get_homing_shots().is_empty()
	_check(transformed and not unwanted, "変身で消えた設置技は自然終了の派生を出さない")


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
