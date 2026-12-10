# 技の連射を、小さな戦場で一度だけ発動して下見する。
# 弾の移動や命中は通常戦闘と同じ処理に任せ、画面用の位置だけを記録する。
extends RefCounted

const Skill := preload("res://scripts/combat_skill.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EVENT_HIT := 0
const EVENT_STRIDE := 5
const CASTER := Vector2(18.5, 22.5)
const TARGET_HP := 1000
const TARGET_RADIUS := 0.25

var origin := CASTER
var move_goal := CASTER
var aim: Vector2
var board: Vector2i
var _skill: Dictionary
var _followups: Dictionary
var chain_metadata: Array = []
var _field_tail := 0
var _last_flight_frame := -1
var _last_release := 0
var _change_at: int
var _defeated: bool
var _allowed_shots: int
var _starts_cast := false
var _has_fan := false
var _moves := false
var _movement_terrain: String
var _interrupt_release := -1
var _battle: Object
var _casters := PackedByteArray([1])
var _history: Array[Dictionary] = []
var _settled := false


# 発動開始を0刻みにそろえ、指定の変化を一度だけ起こす。
func _init(skill: Dictionary, change_at: int, defeated: bool, allowed_shots: int, followups := {}, hit_case := false, force_range_end := false, movement_terrain := "flat") -> void:
	_skill = skill.duplicate(true)
	_followups = Skill.expand_mixed_followups(followups.duplicate(true))
	var ground_duration := float(skill.get("duration", 0.0)) if skill.kind == "ground_field" else 0.0
	_field_tail = ceili((followup_tail(_followups) + ground_duration) * 30.0)
	_change_at = change_at
	_defeated = defeated
	_allowed_shots = allowed_shots
	if not _skill.has("projectile_volley"):
		_skill.projectile_volley = {"windup": 0.0, "shot_count": 1, "shot_interval": 0.1, "recovery": 0.1}
	var volley: Dictionary = _skill.projectile_volley
	_has_fan = Skill.volley_has_spread(volley)
	_moves = Skill.volley_can_move(volley)
	_movement_terrain = movement_terrain
	_starts_cast = allowed_shots > 0 or (_moves and change_at > 0)
	if (_has_fan or _moves) and change_at >= 0 and allowed_shots < int(volley.shot_count):
		_interrupt_release = ceili((float(volley.windup) + float(volley.shot_interval) * allowed_shots) * 30.0 - 1e-7)
	_last_release = ceili((float(volley.windup) + float(volley.shot_interval) * maxi(0, allowed_shots - 1)) * 30.0)
	var distance := float(skill.get("distance", skill.reach))
	var reach := minf(float(skill.reach), distance) if hit_case else float(skill.reach)
	var lateral := distance * sin(deg_to_rad(float(volley.get("fan_degrees", 0.0)) * 0.5)) if _has_fan else 0.0
	origin.y = maxf(CASTER.y, lateral + 4.0)
	aim = origin + Vector2(maxf(0.5, reach), 0)
	move_goal = origin + Vector2(2, 1) if _moves else origin
	var flight_end := ceili(origin.x + distance + maxf(float(volley.get("launch_step", 0.0)), 0.0)) + 2
	var width := ceili(aim.x) + 6 if skill.kind == "ricochet_shot" else maxi(ceili(aim.x) + 6, flight_end)
	var shift := float(skill.reach) + 2.0
	if force_range_end:
		shift = maxf(shift, distance + TARGET_RADIUS + 1.0)
	board = Vector2i(width, ceili(origin.y + maxf(shift, lateral)) + 6)
	_battle = _new_battle()
	if change_at >= 0:
		var native_tick := change_at + 1
		_battle.add_hazard({"shape": "circle", "center": aim, "radius": 0.1,
			"t0": native_tick, "t1": native_tick + 1,
			"push": Vector2.ZERO if _defeated else Vector2(0, shift * 30.0),
			"dps": float(TARGET_HP * 60) if _defeated else 0.0})


# 変化の場面で使う戦場。予備の敵は射程外に置き、標的が倒れても弾の処理が続くようにする。
func _new_battle() -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(board.x * board.y)
	walk.resize(heights.size())
	costs.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	if _movement_terrain != "flat":
		# 照準の手前に、移動と踏み込みが横切る低い段差または高い崖を置く。
		var lip := floori(origin.x) + 1
		var rise := 2 if _movement_terrain == "slope" else 24
		for y in board.y:
			for x in range(lip, board.x):
				heights[y * board.x + x] = rise
	var terrain_effects := PackedInt32Array()
	terrain_effects.resize(heights.size())
	battle.set_map(board.x, board.y, heights, walk, costs, terrain_effects)
	battle.set_rules({"tick_rate": 30, "time_limit_sec": 1800, "max_step": 6})
	var caster_def := Skill.apply({
		"hp": 100, "atk": 10, "radius": 0.25, "speed": 3.0 if _moves else 0.0, "cooldown": 0.0}, _skill)
	# 実戦はハザードより先に発射を判定する。変化の刻み以降の弾を用意しないことで、
	# 先に出た弾の飛び方を保ちつつ、その刻みの発射だけを止める。
	if caster_def.has("projectile_volley") and not (_has_fan or _moves):
		caster_def.projectile_volley.shot_count = maxi(1, _allowed_shots)
	Skill.apply_homing_followups(caster_def, _followups)
	chain_metadata = caster_def.get("homing_chain_metadata", [])
	var caster: int = battle.add_unit_type(caster_def)
	var idle: int = battle.add_unit_type({
		"hp": TARGET_HP, "radius": TARGET_RADIUS, "speed": 0.0, "range": 0.0})
	battle.begin(9017)
	battle.add_squad(0, caster, origin, Vector2.RIGHT)
	battle.add_squad(1, idle, aim, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(0.5, 0.5), Vector2.LEFT)
	# 発射と同じ刻みに中断する瞬間にも、弾が飛ぶ間の戦闘を保つ。
	if _has_fan or _moves:
		battle.add_squad(0, idle, Vector2(0.5, board.y - 0.5), Vector2.RIGHT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	if _moves and _starts_cast:
		battle.order_move(0, move_goal)
	return battle


# 下見では指定した最初の発動だけを通す。作者のLuaを実行しない。
func _first_cast(_type: int, tick: int, _hp: float, _max_hp: float, _target_hp: float, _target_max: float) -> bool:
	return tick == 1 and _starts_cast


# 未来へ進んだときだけ計算し、戻すときは同じ刻みを読み直す。
func sample(frame: int) -> Dictionary:
	while _history.size() <= frame and not _settled:
		# 同じ刻みの変化は発射より先という下見の約束に合わせる。
		var interrupt_now := _history.size() == _change_at and _change_at == _interrupt_release
		if interrupt_now:
			_battle.set_unit_flags(0, true, false)
		_battle.step_author_lua(PackedByteArray(), Callable(), _casters, _first_cast)
		if interrupt_now:
			_battle.set_unit_flags(0, false, false)
		var shown := _snapshot(_battle)
		# 弾の終了後に遅れて予約が出る場合は、その表示が終わるまで記録する。
		if not shown.shots.is_empty():
			_last_flight_frame = _history.size()
		var still_moving: bool = _moves and not _battle.get_projectile_volleys().is_empty()
		_settled = _history.size() >= maxi(_change_at, _last_release) and shown.shots.is_empty() and shown.fields.is_empty() \
			and _history.size() > _last_flight_frame + _field_tail and not still_moving
		_history.append(shown)
	if frame < _history.size():
		return _history[frame]
	# 最終コマの座標は保つが、そのコマの命中を繰り返さない。
	return _history.back().merged({"hit_center": null, "child_hit_center": null, "child_hit_slots": PackedInt32Array(), "child_hits": []}, true)


# 戦闘の弾配列から、刻みごとの座標を取り出す。
func _snapshot(battle: Object) -> Dictionary:
	var shots := PackedVector2Array()
	match _skill.kind:
		"homing_shot", "ground_field":
			shots = battle.get_homing_shots()
		"piercing_shot":
			shots = _positions(battle.get_piercing_shots(), 4, 0)
		"ricochet_shot":
			shots = _positions(battle.get_ricochet_shots(), 4, 0)
		"chain_shot":
			shots = _positions(battle.get_chain_shots(), 6, 2)
	var positions: PackedVector2Array = battle.get_positions()
	var target := positions[1]
	var hit_center: Variant = null
	var child_hit_center: Variant = null
	var child_hit_slots := PackedInt32Array()
	var child_hits: Array[Dictionary] = []
	if _skill.kind in ["homing_shot", "ground_field"] or _has_fan:
		var events: PackedFloat32Array = battle.get_events()
		for i in range(0, events.size(), EVENT_STRIDE):
			var flags := int(events[i + 3])
			var target_id := int(events[i + 2])
			if int(events[i]) != EVENT_HIT or int(events[i + 1]) != 0 \
					or flags & (Sim.HIT_SECONDARY | Sim.HIT_IMPACT_FIELD):
				continue
			if flags & Sim.HIT_HOMING_CHILD:
				child_hit_center = positions[target_id]
				var slot := Sim.homing_child_slot(flags)
				child_hits.append({"center": child_hit_center, "slot": slot, "chain_slot": Sim.homing_chain_slot(flags)})
				if slot not in child_hit_slots:
					child_hit_slots.append(slot)
			elif target_id == 1:
				hit_center = target
	var children := PackedByteArray()
	if (_followups.has("child") or _followups.has("child_ends") or not chain_metadata.is_empty()) and battle.has_method("get_homing_shot_children"):
		children = battle.get_homing_shot_children()
	var child_slots := PackedInt32Array()
	if (_followups.has("child") or _followups.has("child_ends") or not chain_metadata.is_empty()) and battle.has_method("get_homing_child_slots"):
		child_slots = battle.get_homing_child_slots()
	var fields := PackedFloat32Array()
	var field_slots := PackedInt32Array()
	var channels := PackedByteArray()
	if not _followups.is_empty() and battle.has_method("get_ground_fields"):
		fields = battle.get_ground_fields()
		if battle.has_method("get_ground_field_slots"):
			field_slots = battle.get_ground_field_slots()
		if battle.has_method("get_ground_field_channels"):
			channels = battle.get_ground_field_channels()
		elif battle.has_method("get_ground_field_range_ends"):
			channels = battle.get_ground_field_range_ends()
	var chain_shots := PackedInt32Array()
	var chain_fields := PackedInt32Array()
	if not chain_metadata.is_empty():
		chain_shots = battle.get_homing_chain_slots()
		chain_fields = battle.get_ground_field_chain_slots()
	return {"caster": positions[0], "target": target, "alive": battle.get_alive()[1] != 0,
		"target_changed": _change_at >= 0 and battle.get_tick() >= _change_at + 1,
		"shots": shots, "hit_center": hit_center,
		"child_hit_center": child_hit_center, "child_hit_slots": child_hit_slots, "child_hits": child_hits,
		"fields": fields, "field_channels": channels, "field_slots": field_slots, "children": children, "child_slots": child_slots,
		"chain_shots": chain_shots, "chain_fields": chain_fields}


static func followup_tail(followups: Dictionary) -> float:
	followups = Skill.expand_mixed_followups(followups)
	var tail := 0.0
	for branch: Dictionary in [followups, followups.get("range_end", {}), followups.get("flight", {})]:
		if branch.has("field"):
			tail = maxf(tail, float(branch.get("delay", 0.0)) + float(branch.field.duration))
	var groups: Dictionary = followups.get("field_choices", {})
	for key: String in groups:
		var group: Dictionary = groups[key]
		var delay := 0.0 if key == "flight" else float(group.time)
		for field: Dictionary in group.fields:
			tail = maxf(tail, delay + float(field.duration))
	var endings: Dictionary = followups.get("child_ends", {})
	var routes := [followups.get("child", {}), endings.get("impact", {}), endings.get("range_end", {})]
	for route: Dictionary in routes:
		var options: Array = route.get("projectiles", [route.get("projectile", {})])
		for child: Dictionary in options:
			if not child.is_empty():
				tail = maxf(tail, float(child.distance) / float(child.speed))
	var profile_tails: Array[float] = []
	for profile: Dictionary in followups.get("chain_profiles", []):
		var longest := 0.0
		for channel_groups: Array in profile.values():
			for group: Dictionary in channel_groups:
				for option: Dictionary in group.options:
					var skill: Dictionary = option.skill
					var span := float(skill.duration) + float(option.delay) if skill.kind == "ground_field" else float(skill.distance) / float(skill.speed)
					var next := int(skill.get("homing_chain_profile", -1))
					if next >= 0 and next < profile_tails.size():
						span += profile_tails[next]
					longest = maxf(longest, span)
		profile_tails.append(longest)
	if not profile_tails.is_empty():
		tail += float(profile_tails.max())
	return tail


# 弾の種類ごとに異なる位置の欄を、画面共通の座標配列に直す。
static func _positions(values: PackedFloat32Array, stride: int, offset: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(offset, values.size(), stride):
		points.append(Vector2(values[i], values[i + 1]))
	return points


# この試し場で最後の弾が消えるまでの上限。追う弾には標的の移動分も見込む。
static func flight_seconds(skill: Dictionary) -> float:
	var distance := float(skill.distance)
	if skill.kind == "homing_shot" or skill.kind == "chain_shot":
		var reach := float(skill.reach)
		distance = minf(distance, maxf(0.5, reach) + reach + 2.0)
	return distance / float(skill.speed) + 0.1
