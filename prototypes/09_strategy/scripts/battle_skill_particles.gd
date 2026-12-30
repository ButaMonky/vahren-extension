# 技の確定した発射・設置・発動・命中・詠唱・出現だけを読む。粒子は戦闘の状態と乱数に触れない。
extends Node2D

const Skill := preload("res://scripts/combat_skill.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const ParticlePaint := preload("res://scripts/strategy/cutscene_canvas.gd")
enum Mode { BEAM, PROJECTILE, GROUND, SUMMON, STRIKE, AREA }

const SETTINGS := ["beam_particles", "projectile_particles", "ground_particles", "summon_particles", "fixed_strike_particles",
	"area_burst_particles"]
const START_PROFILES := [&"get_instant_beam_cast_profiles", &"get_projectile_launch_cast_profiles",
	&"get_ground_field_cast_profiles", &"get_summon_cast_profiles", &"get_fixed_strike_cast_profiles",
	&"get_area_burst_pulse_cast_profiles"]
const LAUNCH_STRIDE := 6
const GROUND_STRIDE := 7
const CAST_STRIDE := 4
const STRIKE_STRIDE := 4
const AREA_STRIDE := 4
const EVENT_STRIDE := 5
const HIT_EVENT := 0
const RANGED_HIT := 1
const IMPACT_ONLY := 4
const SECONDARY_HIT := 8
const IMPACT_FIELD_HIT := 16
const RANGE_END_FIELD_HIT := 32
const FLIGHT_FIELD_HIT := 64
const HOMING_CHILD_HIT := 128

var plays: Array[Dictionary] = []
var _view
var _project_launch: Callable
var _shots := {}
var _range_end_shots := {}
var _flight_shots := {}
var _ground_options := {}
var _chain_fields := {}
var _mode := Mode.BEAM
var _start_phase := "launch"
var _has_start := false
var _has_hit := false
var _known_units := 0
var _summon_map_switches := -1
var _last_tick := -1
var _display_time := 0.0
var _texture: GradientTexture2D
var _sprite_bank := ParticlePaint.ParticleSpriteBank.new()


func configure(view, project_launch: Callable, mode := Mode.BEAM) -> void:
	_view = view
	_project_launch = project_launch
	_mode = mode
	var field: String = SETTINGS[mode]
	var phases_for_mode := Skill.PARTICLE_PHASES
	match mode:
		Mode.GROUND:
			phases_for_mode = Skill.GROUND_PARTICLE_PHASES
			_start_phase = "place"
		Mode.SUMMON:
			phases_for_mode = Skill.SUMMON_PARTICLE_PHASES
			_start_phase = "cast"
			# 途中で表示を作り直しても、現在の刻みや既存の兵を再生しない。
			_last_tick = view.sim.tick
			_known_units = view.sim.n
			_summon_map_switches = view.sim.map_switches
		Mode.STRIKE:
			phases_for_mode = Skill.STRIKE_PARTICLE_PHASES
			_start_phase = "prepare"
		Mode.AREA:
			phases_for_mode = Skill.AREA_PARTICLE_PHASES
			_start_phase = "activate"
	for type_index in view.sim.types.size():
		var type: Dictionary = view.sim.types[type_index]
		if (mode == Mode.GROUND and not type.has("ground_field") and not type.has("impact_field") and not type.has("range_end_field") and not type.has("flight_field") and not type.has("field_options") and not type.has("homing_chain_metadata")) \
				or (mode == Mode.SUMMON and not type.has("summon_wave")) \
				or (mode == Mode.STRIKE and not type.has("fixed_strike")) \
				or (mode == Mode.AREA and not type.has("area_burst")):
			continue
		_configure_phases(type_index, _shots, type.get(field), phases_for_mode)
		if mode == Mode.GROUND and type.has("range_end_field"):
			_configure_phases(type_index, _range_end_shots, type.get("range_end_particles"), phases_for_mode)
		if mode == Mode.GROUND and type.has("flight_field"):
			_configure_phases(type_index, _flight_shots, type.get("flight_particles"), phases_for_mode)
		if mode == Mode.GROUND:
			var groups: Dictionary = type.get("field_options", {})
			for channel in Skill.FIELD_OPTION_BRANCHES.size():
				var group: Dictionary = groups.get(Skill.FIELD_OPTION_BRANCHES[channel], {})
				var candidates: Array = group.get("particles", [])
				for slot in candidates.size():
					_configure_phases(Vector3i(type_index, channel, slot), _ground_options, candidates[slot], phases_for_mode)
			var metadata: Array = type.get("homing_chain_metadata", [])
			for slot in metadata.size():
				_configure_phases(Vector2i(type_index, slot), _chain_fields, metadata[slot].particles, phases_for_mode)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_texture = _particle_texture()


func _configure_phases(type_index: Variant, bank: Dictionary, settings: Variant, phases_for_mode: Dictionary) -> void:
	if not settings is Dictionary:
		return
	var phases := {}
	for phase: String in phases_for_mode:
		if not settings.has(phase) or not Skill.particle_problem(settings[phase]).is_empty():
			continue
		var preset: Dictionary = settings[phase]
		var properties: Dictionary = preset.properties.duplicate()
		properties["x"] = 0.0
		properties["y"] = 0.0
		var track := {"id": phase, "kind": Cuts.PARTICLE, "start": 0.0, "end": preset.span,
			"emitter": preset.emitter, "properties": properties, "keys": preset.keys}
		phases[phase] = {"duration": preset.span, "tracks": [track]}
		if preset.emitter.has("sprite"):
			phases[phase]["sprite_key"] = Cuts.ParticleSprites.image_key(preset.emitter.sprite)
	if not phases.is_empty():
		bank[type_index] = phases
		_has_start = _has_start or phases.has(_start_phase)
		_has_hit = _has_hit or phases.has("hit")


# 有効な開始の粒子があるときだけ、発射・設置・詠唱・構えの通知を読む。
func wants_start_notifications() -> bool:
	return _has_start


func has_derived_starts() -> bool:
	return not _range_end_shots.is_empty() or not _flight_shots.is_empty() or not _ground_options.is_empty()


func has_chain_presets() -> bool:
	return not _chain_fields.is_empty()


# 指定技が登場する戦闘だけ、通知と同じ行順の技番号を取得する。
static func cast_profiles(sim, getter: StringName, needed: bool) -> PackedInt32Array:
	if needed and not sim._scripted_skill_types.is_empty() and sim.native.has_method(getter):
		return sim.native.call(getter)
	return PackedInt32Array()


static func cast_type(profiles: PackedInt32Array, row: int, equipped: int) -> int:
	return profiles[row] if row < profiles.size() and profiles[row] >= 0 else equipped


# 光線は同じ刻みで照合し、ほかの攻撃技は開始と独立して命中を受け取る。
func on_step(starts: PackedFloat32Array, channels := PackedByteArray(), slots := PackedInt32Array(), chain_slots := PackedInt32Array()) -> void:
	var tick: int = _view.sim.tick
	if tick == _last_tick:
		return
	_last_tick = tick
	var profiles := cast_profiles(_view.sim, START_PROFILES[_mode], not starts.is_empty())
	if _mode == Mode.SUMMON:
		_read_summons(starts, profiles)
		return
	var separate_hit := _mode != Mode.BEAM and _has_hit
	if starts.is_empty() and not separate_hit:
		return
	var ground := _mode == Mode.GROUND
	var strike := _mode == Mode.STRIKE
	var stride := STRIKE_STRIDE if strike else (GROUND_STRIDE if ground else LAUNCH_STRIDE)
	if _mode == Mode.AREA:
		stride = AREA_STRIDE
	var hit_sources := {}
	for index in range(0, starts.size(), stride):
		# 経過がゼロになるのは、地面の技が戦闘側で成立した刻みだけ。
		if (ground and starts[index + 4] != 0.0) or (strike and starts[index + 3] != 0.0):
			continue
		var source := int(starts[index])
		if source < 0 or source >= _view.sim.n:
			continue
		var type := cast_type(profiles, index / stride, _view.sim.utype[source])
		var channel := channels[index / GROUND_STRIDE] if ground and not channels.is_empty() else 0
		var slot := slots[index / GROUND_STRIDE] if ground and not slots.is_empty() else -1
		var chain_slot := chain_slots[index / GROUND_STRIDE] if ground and not chain_slots.is_empty() else -1
		var shots := _phases(type, channel, slot, chain_slot)
		if shots.has(_start_phase) and strike:
			# スナップショットの座標は固定された狙い。構えの粒子は術者の足元に置く。
			_play(_start_phase, shots[_start_phase], source, -1, _project_launch.call(source))
		elif shots.has(_start_phase):
			var projectile := _mode == Mode.PROJECTILE
			var coordinate := index + (2 if projectile else 1)
			var origin := Vector2(starts[coordinate], starts[coordinate + 1])
			var anchor: Vector2 = _project_launch.call(origin, source) if projectile else _project_launch.call(origin)
			_play(_start_phase, shots[_start_phase], source, -1, anchor)
		if _mode == Mode.BEAM and shots.has("hit"):
			hit_sources[Vector2i(source, type)] = shots.hit
	if not hit_sources.is_empty() or separate_hit:
		var events: PackedFloat32Array = _view.sim.native.get_events()
		var hit_profiles := cast_profiles(_view.sim, &"get_event_cast_profiles", not events.is_empty())
		for index in range(0, events.size(), EVENT_STRIDE):
			if int(events[index]) != HIT_EVENT:
				continue
			var flags := int(events[index + 3])
			var matching_hit := (flags & (IMPACT_ONLY | RANGED_HIT)) == 0 if strike else (flags & IMPACT_ONLY) != 0
			if not matching_hit or (flags & (SECONDARY_HIT | HOMING_CHILD_HIT)) != 0:
				continue
			var source := int(events[index + 1])
			var target := int(events[index + 2])
			if source < 0 or source >= _view.sim.n or target < 0 or target >= _view.sim.n:
				continue
			var type := cast_type(hit_profiles, index / EVENT_STRIDE, _view.sim.utype[source])
			var field_hit := (flags & IMPACT_FIELD_HIT) != 0
			if field_hit and not ground:
				continue
			var definition: Dictionary = _view.sim.types[type]
			if ground and (definition.has("impact_field") or definition.has("range_end_field") or definition.has("flight_field") or definition.has("field_options") or definition.has("homing_chain_metadata")) and not field_hit:
				continue
			var shot: Dictionary = hit_sources.get(Vector2i(source, type), {})
			if separate_hit:
				var channel := 2 if (flags & FLIGHT_FIELD_HIT) != 0 else int((flags & RANGE_END_FIELD_HIT) != 0)
				var slot := ((flags >> 8) & 15) - 1 if ground and field_hit else -1
				var chain_slot := (flags >> 13) - 1 if ground and field_hit else -1
				shot = _phases(type, channel, slot, chain_slot).get("hit", {})
			if not shot.is_empty():
				_play("hit", shot, source, target, _view.foot_of(target))
	if not plays.is_empty():
		queue_redraw()


func _phases(type: int, channel: int, slot: int, chain_slot: int) -> Dictionary:
	if chain_slot >= 0:
		return _chain_fields.get(Vector2i(type, chain_slot), {})
	if slot >= 0:
		return _ground_options.get(Vector3i(type, channel, slot), {})
	return _bank(channel).get(type, {})


func _bank(channel: int) -> Dictionary:
	if channel == 2:
		return _flight_shots
	return _range_end_shots if channel == 1 else _shots


# 詠唱は開始の刻みだけ、出現は同期済みの名簿に加わった番号の範囲だけを読む。
func _read_summons(casts: PackedFloat32Array, profiles: PackedInt32Array) -> void:
	if _summon_map_switches != _view.sim.map_switches:
		_summon_map_switches = _view.sim.map_switches
		plays.clear()
		queue_redraw()
	for index in range(0, casts.size(), CAST_STRIDE):
		if casts[index + 3] != 0.0:
			continue
		var source := int(casts[index])
		var shot := _summon_shot(source, "cast", profiles, index / CAST_STRIDE)
		if not shot.is_empty():
			var tile := Vector2(casts[index + 1], casts[index + 2])
			_play_summon("cast", shot, source, -1, tile)
	var count: int = _view.sim.n
	var sources: PackedInt32Array = _view.sim.summon_sources
	var spawned := cast_profiles(_view.sim, &"get_summon_source_cast_profiles", count > _known_units)
	for target in range(_known_units, mini(count, sources.size())):
		var source: int = sources[target]
		var shot := _summon_shot(source, "appear", spawned, target)
		if not shot.is_empty():
			_play_summon("appear", shot, source, target, _view.sim.pos[target])
	_known_units = count
	if not plays.is_empty():
		queue_redraw()


# 描画が再設定されたときに再投影できるよう、成立した刻みのマス座標も残す。
func _play_summon(phase: String, shot: Dictionary, source: int, target: int, tile: Vector2) -> void:
	var anchor := Vector2.ZERO
	if _view._summon_render_map == _summon_map_switches:
		var actor := target if target >= 0 else source
		anchor = _project_launch.call(tile, actor)
	_play(phase, shot, source, target, anchor)
	var play := plays.back() as Dictionary
	play["tile"] = tile


# 地図切替の同じ描画フレームで進んだ刻みのうち、新しい地図の粒子だけを引き継ぐ。
func restore_summons_after_map_switch(previous) -> void:
	if previous._summon_map_switches != _summon_map_switches:
		return
	for original: Dictionary in previous.plays:
		var play := original.duplicate()
		var actor: int = play.target if play.target >= 0 else play.source
		play.anchor = _project_launch.call(play.tile, actor)
		play.shown_at = _display_time
		if _age(play) < float(play.shot.duration):
			plays.append(play)
	if not plays.is_empty():
		queue_redraw()


# 新しく加わった兵自身の設定ではなく、召喚者が選んだ粒子を読む。
func _summon_shot(source: int, phase: String, profiles: PackedInt32Array, row: int) -> Dictionary:
	if source < 0 or source >= _view.sim.n:
		return {}
	var type := cast_type(profiles, row, _view.sim.utype[source])
	return _shots.get(type, {}).get(phase, {})


func _play(phase: String, shot: Dictionary, source: int, target: int, anchor: Vector2) -> void:
	var play := {"phase": phase, "shot": shot, "source": source, "target": target, "anchor": anchor,
		"tick": _last_tick, "shown_at": _display_time}
	if shot.has("sprite_key"):
		play["art"] = _sprite_bank.fetch(shot.tracks[0].emitter.sprite, shot.sprite_key)
	plays.append(play)


func _age(play: Dictionary) -> float:
	return maxf(_display_time - float(play.shown_at), float(_last_tick - int(play.tick)) * _view.sim.dt)


func advance(delta: float) -> void:
	if plays.is_empty():
		return
	# 決着で戦闘の刻みが止まっても、表示済みの粒子は消える。
	_display_time += minf(delta, 0.05)
	for index in range(plays.size() - 1, -1, -1):
		var play := plays[index]
		if _age(play) >= float(play.shot.duration):
			plays.remove_at(index)
	queue_redraw()


func _draw() -> void:
	if _mode == Mode.SUMMON and _view._summon_render_map != _summon_map_switches:
		return
	# 同じ描画中の同一プリセット・同一経過時刻だけを共有。座標と重なる順は元のまま。
	var samples := {}
	for play in plays:
		var age := _age(play)
		if age >= float(play.shot.duration):
			continue
		var group: Array = samples.get(age,[])
		var row: Array = []
		for previous: Array in group:
			if is_same(previous[0],play.shot):
				row = previous
				break
		if row.is_empty():
			row = [play.shot,Cuts.sample(play.shot,age).particles,null]
			group.append(row)
			samples[age] = group
		var frames: Array = row[1]
		if frames.is_empty():
			continue
		var frame: Dictionary = frames[0]
		var emitter: Dictionary = frame.track.emitter
		if play.has("art"):
			if not play.art.textures.is_empty():
				_draw_lifetime_particles(frame, emitter, play.anchor, play.art)
			continue
		if (not emitter.get("lifetime_curves", {}).is_empty() or float(emitter.get("aspect", 1.0)) < 1.0
				or Cuts.particle_variation_range(emitter, "size") != Vector2.ZERO):
			_draw_lifetime_particles(frame, emitter, play.anchor)
			continue
		var color: Color = frame.pose.color
		var size := Vector2.ONE * float(frame.pose.size)
		var alpha := color.a
		if row[2] == null: row[2] = Cuts.particle_points(frame)
		for point: Vector3 in row[2]:
			if point.z <= 0.0:
				continue
			var center: Vector2 = play.anchor + Vector2(point.x, point.y)
			var rect := Rect2(center - size * 0.5, size)
			if _view.cull_rect.intersects(rect):
				color.a = alpha * point.z
				draw_texture_rect(_texture, rect, false, color)


# 発射点と命中点はそのまま使い、粒自身の経過割合で見た目を求める。
func _draw_lifetime_particles(frame: Dictionary, emitter: Dictionary, anchor: Vector2, art := {}) -> void:
	var base: Color = frame.pose.color
	base.a *= clampf(float(frame.pose.opacity), 0.0, 1.0)
	var diameter := float(frame.pose.size)
	if base.a <= 0.0 or diameter <= 0.0:
		return
	var bounds: Rect2 = _view.cull_rect
	var ages: Array[float] = []
	var sizes: Variant = [] if Cuts.particle_variation_range(emitter, "size") != Vector2.ZERO else null
	var points := Cuts.particle_points(frame, null, ages, sizes)
	for index in points.size():
		var point := points[index]
		var age := ages[index]
		var look := Cuts.particle_lifetime_look(emitter, age)
		var size_factor := 1.0 if sizes == null else float(sizes[index])
		var size := Vector2(1.0, look.w) * (diameter * look.x * size_factor)
		if look.y <= 0.0 or size.x <= 0.0:
			continue
		var center := anchor + Vector2(point.x, point.y)
		var tint := base * Cuts.particle_lifetime_tint(emitter, age)
		tint.a *= look.y
		if tint.a <= 0.0:
			continue
		if not art.is_empty():
			ParticlePaint.paint_sprite_particle(self, art, emitter, age, center, size, look.z, tint, bounds)
			continue
		# 回転後の四隅を含む範囲で、完全に画面外の粒を先に除く。
		var margin := Vector2.ONE * (size.length() * 0.5)
		if bounds.intersects(Rect2(center - margin, margin * 2.0)):
			ParticlePaint.paint_lifetime_particle(self, _texture, center, size, look.z, tint, bounds)


func _particle_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	return texture
