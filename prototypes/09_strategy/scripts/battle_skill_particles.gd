# 光線の確定した発射・命中だけを読む。粒子は戦闘の状態と乱数に触れない。
extends Node2D

const Skill := preload("res://scripts/combat_skill.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const BEAM_STRIDE := 6
const EVENT_STRIDE := 5
const HIT_EVENT := 0
const IMPACT_ONLY := 4

var plays: Array[Dictionary] = []
var _view
var _project_launch: Callable
var _shots := {}
var _last_tick := -1
var _display_time := 0.0
var _texture: GradientTexture2D


func configure(view, project_launch: Callable) -> void:
	_view = view
	_project_launch = project_launch
	for type_index in view.sim.types.size():
		var type: Dictionary = view.sim.types[type_index]
		if not type.has("instant_beam"):
			continue
		var settings: Variant = type.get("beam_particles")
		if not settings is Dictionary:
			continue
		var phases := {}
		for phase: String in Skill.BEAM_PARTICLE_PHASES:
			if not settings.has(phase) or not Skill.beam_particle_problem(settings[phase]).is_empty():
				continue
			var preset: Dictionary = settings[phase]
			var properties: Dictionary = preset.properties.duplicate()
			properties["x"] = 0.0
			properties["y"] = 0.0
			var track := {"id": phase, "kind": Cuts.PARTICLE, "start": 0.0, "end": preset.span,
				"emitter": preset.emitter, "properties": properties, "keys": preset.keys}
			phases[phase] = {"duration": preset.span, "tracks": [track]}
		if not phases.is_empty():
			_shots[type_index] = phases
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_texture = _particle_texture()


# 同じ刻みに光線を出した術者だけを照合する。発射と命中、複数人の命中はそれぞれ別の再生。
func on_step(beams: PackedFloat32Array) -> void:
	var tick: int = _view.sim.tick
	if tick == _last_tick:
		return
	_last_tick = tick
	if beams.is_empty():
		return
	var hit_sources := {}
	for index in range(0, beams.size(), BEAM_STRIDE):
		var source := int(beams[index])
		if source < 0 or source >= _view.sim.n:
			continue
		var type: int = _view.sim.utype[source]
		var shots: Dictionary = _shots.get(type, {})
		if shots.has("launch"):
			var origin := Vector2(beams[index + 1], beams[index + 2])
			_play("launch", shots.launch, source, -1, _project_launch.call(origin))
		if shots.has("hit"):
			hit_sources[source] = shots.hit
	if not hit_sources.is_empty():
		var events: PackedFloat32Array = _view.sim.native.get_events()
		for index in range(0, events.size(), EVENT_STRIDE):
			if int(events[index]) != HIT_EVENT or (int(events[index + 3]) & IMPACT_ONLY) == 0:
				continue
			var source := int(events[index + 1])
			var target := int(events[index + 2])
			if hit_sources.has(source) and target >= 0 and target < _view.sim.n:
				_play("hit", hit_sources[source], source, target, _view.foot_of(target))
	if not plays.is_empty():
		queue_redraw()


func _play(phase: String, shot: Dictionary, source: int, target: int, anchor: Vector2) -> void:
	plays.append({"phase": phase, "shot": shot, "source": source, "target": target, "anchor": anchor,
		"tick": _last_tick, "shown_at": _display_time})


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
	for play in plays:
		var age := _age(play)
		if age >= float(play.shot.duration):
			continue
		var frames: Array = Cuts.sample(play.shot, age).particles
		if frames.is_empty():
			continue
		var frame: Dictionary = frames[0]
		var color: Color = frame.pose.color
		var size := Vector2.ONE * float(frame.pose.size)
		var alpha := color.a
		for point: Vector3 in Cuts.particle_points(frame):
			if point.z <= 0.0:
				continue
			var center: Vector2 = play.anchor + Vector2(point.x, point.y)
			var rect := Rect2(center - size * 0.5, size)
			if _view.cull_rect.intersects(rect):
				color.a = alpha * point.z
				draw_texture_rect(_texture, rect, false, color)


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
