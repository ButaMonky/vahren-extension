# 作者が作った連射の下見を、通常戦闘の方向・命中・途中再開と照合する。
extends "res://tests/projectile_pattern_battle_fixture.gd"

const CASES := ["fan", "spread", "legacy", "zero"]
const MAX_START_TICKS := 750
const TAIL_TICKS := 45
const TARGET_RADIUS := 0.25


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://projectile-pattern-" + Crypto.new().generate_random_bytes(12).hex_encode()
	var bridge := root.get_node("Bridge")
	var slot: String = bridge.save_path(0)
	if not _check(not FileAccess.file_exists(slot), "既存の保存枠がない試験環境を使う"):
		quit(1)
		return
	if _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "作品の保存先を作る"):
		var authored := await author_patterns(folder)
		if not authored.is_empty():
			await _compare_cases(authored, folder, slot)
		# この試験専用フォルダーに作ったファイルだけを片付ける。
		for filename in ["projectile-patterns.json", "projectile-pattern-field.json"]:
			DirAccess.remove_absolute(folder.path_join(filename))
		DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(slot)
	bridge.battle_request.clear()
	bridge.core = null
	await create_timer(0.25).timeout
	print("連射の制作・戦闘・再開：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _compare_cases(authored: Dictionary, folder: String, slot: String) -> void:
	var skills: Dictionary = authored.skills
	skills.legacy = skills.fan.duplicate(true)
	skills.legacy.projectile_volley.erase("fan_degrees")
	skills.legacy.projectile_volley.erase("fan_random")
	skills.zero = skills.legacy.duplicate(true)
	skills.zero.projectile_volley.fan_degrees = 0.0
	skills.zero.projectile_volley.fan_random = true
	var previous := {}
	for id: String in CASES:
		var request := prepare_stage(skills[id], folder)
		if not _check(not request.is_empty(), "作品の編成と配置から戦場を組み立てる " + id):
			continue
		var result := await _observe(request, skills[id], id, slot)
		if not _check(not result.is_empty(), "実戦の記録を取得する " + id):
			continue
		if authored.preview.has(id):
			var preview: Dictionary = authored.preview[id]
			var angles: PackedFloat64Array = result.angles
			_check(_same_angles(angles, preview.angles), "%s の下見 %s と実戦 %s の角度が一致する" % [
				id, preview.angles, angles])
			_check(result.center_hits == preview.hits, "%s の下見 %s とF8の中央命中コマ %s が一致する" % [
				id, preview.hits, result.center_hits])
		if id == "fan":
			_check(_same_angles(result.angles, PackedFloat64Array([-30, 0, 30])),
				"60度の扇は左30度、正面、右30度の順で発射する")
		elif id == "spread":
			var inside := true
			for angle: float in result.angles:
				inside = inside and absf(angle) <= 30.0
			_check(inside and not _same_angles(result.angles, PackedFloat64Array([-30, 0, 30]))
					and result.center_hits.is_empty() and result.rows.size() == 2,
				"60度の散布は範囲内でばらつき、この出撃では横の標的に2発が当たる")
		elif id == "legacy":
			previous = result
			_check(_same_angles(result.angles, PackedFloat64Array([0, 0, 0])), "指定なしでは3発とも正面")
		elif id == "zero":
			_check(result == previous, "方向の追加指定なしと、幅0の散布では発射と命中が一致する")
		print("%s: 発射角 %s、発射コマ %s、F8の中央命中コマ %s、命中 %s" % [
			id, result.angles, result.release_frames, result.center_hits, result.rows])


func _same_angles(actual: PackedFloat64Array, expected: PackedFloat64Array) -> bool:
	if actual.size() != 3 or expected.size() != actual.size():
		return false
	for index in actual.size():
		if absf(actual[index] - expected[index]) > 0.01:
			return false
	return true


func _observe(request: Dictionary, skill: Dictionary, id: String, slot: String) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = request
	var game := _open_battle()
	var sim = game.get("sim")
	if not _check(sim != null, "通常戦闘から発射を確認できる " + id):
		await _close_battle(game)
		return {}
	var positions: PackedVector2Array = sim.pos.duplicate()
	var caster := _unit_for_side(sim, 0, true)
	var target := _unit_for_side(sim, 1, false)
	if not _check(caster >= 0 and target >= 0 and is_equal_approx(positions[caster].distance_to(positions[target]), 5.0),
			"通常戦闘で中央の標的は射程5の位置 " + id):
		await _close_battle(game)
		return {}
	var angles := PackedFloat64Array()
	var releases: Array[int] = []
	var begin := -1
	var save_tick := -1
	var until := -1
	var tail: Array = []
	for step in MAX_START_TICKS + TAIL_TICKS:
		game._process(sim.dt)
		var volley: PackedInt32Array = sim.native.get_projectile_volleys()
		var shots: PackedFloat32Array = sim.native.get_piercing_shots()
		if begin < 0 and not volley.is_empty():
			begin = sim.tick
			until = begin + TAIL_TICKS
		var direction := _born_direction(shots, positions[caster])
		if direction != Vector2.ZERO:
			angles.append(rad_to_deg((positions[target] - positions[caster]).angle_to(direction)))
			releases.append(sim.tick - begin)
			if id == "spread" and save_tick < 0:
				_check(not volley.is_empty() and volley[4] > 0, "初弾が飛び、後続弾が残る刻みを保存する")
				_send_key(KEY_F5)
				if _check(FileAccess.file_exists(slot), "F5で通常の戦闘途中セーブを残す"):
					save_tick = sim.tick
		elif begin < 0 and step >= MAX_START_TICKS:
			break
		if save_tick >= 0 and sim.tick > save_tick:
			tail.append(_runtime_frame(sim))
		if begin >= 0 and sim.tick >= until:
			break
	var result := {}
	if _check(begin >= 0 and angles.size() == 3 and sim.pos == positions, "固定標的で一回の連射から3発を観察する " + id):
		var rows := _hit_rows(game, skill.name)
		var center_hits := _check_hits(rows, sim, skill, caster, target, angles, releases, begin, id)
		result = {"angles": angles, "release_frames": releases, "center_hits": center_hits, "rows": rows}
	await _close_battle(game)
	if save_tick >= 0:
		await _resume(bridge, skill.name, save_tick, tail, result.get("rows", []))
		DirAccess.remove_absolute(slot)
	return result


# 先頭の攻撃隊と、最も近い防衛隊を測定する。配置順そのものには依存しない。
func _unit_for_side(sim, side: int, first: bool) -> int:
	var closest := -1
	var best := INF
	for unit: int in sim.n:
		if sim.team[unit] != side:
			continue
		if first:
			return unit
		var distance: float = sim.pos[0].distance_squared_to(sim.pos[unit])
		if distance < best:
			best = distance
			closest = unit
	return closest


func _open_battle() -> Node:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	if game.get("sim") != null:
		game.paused = false
		game.speed_i = 0
		game.sim.set_auto(0, false)
		game.sim.set_auto(1, false)
		_send_key(KEY_F8)
		_check(game.find_child("BattleHitLog", true, false) != null, "F8で通常戦闘の命中表を開く")
	return game


func _close_battle(game: Node) -> void:
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	root.get_node("Bridge").battle_request.clear()


func _send_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _born_direction(shots: PackedFloat32Array, origin: Vector2) -> Vector2:
	for index in range(0, shots.size(), 4):
		if Vector2(shots[index], shots[index + 1]).is_equal_approx(origin):
			return Vector2(shots[index + 2], shots[index + 3]).normalized()
	return Vector2.ZERO


# 発生元・相手・体力変化は実際のF8表から読む。
func _hit_rows(game: Node, skill_name: String) -> Array:
	var panel := game.find_child("BattleHitLog", true, false)
	var rows: Array = []
	if panel == null:
		return rows
	var filter := panel.find_child("HitLogFilter", true, false) as LineEdit
	filter.text = skill_name
	filter.text_changed.emit(skill_name)
	var table := panel.find_child("HitLogRows", true, false) as Tree
	for row: TreeItem in table.get_root().get_children():
		rows.append([int(row.get_text(0)), row.get_text(1), row.get_text(2), row.get_text(3), row.get_text(4)])
	rows.sort_custom(_earlier_row)
	return rows


# 各弾が最初に触れる標的の円を求め、F8の対象と同じ刻みかを照合する。
func _check_hits(rows: Array, sim, skill: Dictionary, caster: int, target: int, angles: PackedFloat64Array,
		releases: Array[int], begin: int, id: String) -> Array[int]:
	var predicted: Array = []
	var recorded: Array = []
	var center_hits: Array[int] = []
	var source: Vector2 = sim.pos[caster]
	var facing: Vector2 = sim.pos[target] - source
	for index in angles.size():
		var direction := facing.normalized().rotated(deg_to_rad(angles[index]))
		var nearest := float(skill.distance)
		var hit := -1
		for unit: int in sim.n:
			if sim.team[unit] == sim.team[caster]:
				continue
			var relative: Vector2 = sim.pos[unit] - source
			var lateral := absf(relative.cross(direction))
			if lateral > TARGET_RADIUS:
				continue
			var contact := relative.dot(direction) - sqrt(TARGET_RADIUS * TARGET_RADIUS - lateral * lateral)
			if contact >= 0.0 and contact < nearest:
				nearest = contact
				hit = unit
		if hit >= 0:
			predicted.append([releases[index] + ceili(nearest / (float(skill.speed) * sim.dt)), hit])
	predicted.sort_custom(_earlier_row)
	var valid: bool = not rows.is_empty()
	for row: Array in rows:
		var hit: int = String(row[3]).get_slice("#", 1).to_int()
		var frame := int(row[0]) - begin
		recorded.append([frame, hit])
		if hit == target:
			center_hits.append(frame)
		valid = valid and hit >= 0 and hit < sim.n and sim.hp[hit] < 1000.0 \
				and String(row[1]).begins_with(skill.name) and String(row[2]).ends_with("#%d" % caster) \
				and float(row[4]) < 0.0
	recorded.sort_custom(_earlier_row)
	_check(valid and recorded == predicted, "%s の各弾の軌道から求めた命中 %s とF8表 %s を照合する" % [
		id, predicted, recorded])
	return center_hits


# 刻みが同じときは標的の番号でそろえて比較する。
func _earlier_row(left: Array, right: Array) -> bool:
	return left[0] < right[0] if left[0] != right[0] else left[1] < right[1]


func _runtime_frame(sim) -> Array:
	return [sim.tick, sim.native.get_piercing_shots(), sim.native.get_projectile_volleys(), sim.hp.duplicate()]


func _resume(bridge: Node, skill_name: String, save_tick: int, expected_tail: Array, rows_before_load: Array) -> void:
	bridge.core = null
	if not _check(bridge.load_game(0), "通常の読込で連射途中の保存枠を開く: " + bridge.load_problem):
		return
	var game := _open_battle()
	var sim = game.get("sim")
	if _check(sim != null and sim.tick == save_tick, "初弾を保存した刻みから始まる"):
		var tail: Array = []
		for frame in expected_tail:
			game._process(sim.dt)
			tail.append(_runtime_frame(sim))
		var later_rows := rows_before_load.filter(func(row: Array) -> bool: return int(row[0]) > save_tick)
		_check(not tail.is_empty() and tail == expected_tail, "再開後も全コマの弾・発射予約・体力が一致する")
		_check(_hit_rows(game, skill_name) == later_rows, "再開後のF8命中表が保存前からの続行と一致する")
	await _close_battle(game)
