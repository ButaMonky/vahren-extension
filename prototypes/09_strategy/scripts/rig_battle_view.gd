# The rig evaluator supplies the same transforms in the workshop and in battle.
# Put its parts in the existing depth-sorted batch, where scenery and terrain can hide them.
extends RefCounted

const MotionRig := preload("res://scripts/motion_rig.gd")

var atlas_kinds := {}
var _units: Array[int] = []
var _states := {}
var _last_tick := -1
var _strikes := {}


func reset(sim) -> void:
	_units.clear()
	_states.clear()
	_strikes.clear()
	_last_tick = -1
	for unit in sim.n:
		if sim.motion_rigs.has(sim.utype[unit]):
			_units.append(unit)


func append_atlas_images(sim, images: Array) -> Dictionary:
	var slots := {}
	var used_types := {}
	for unit: int in _units:
		used_types[sim.utype[unit]] = true
	for kind: int in used_types:
		var item: Dictionary = sim.motion_rigs[kind]
		for part: Dictionary in item.data.parts:
			for field in ["image", "image_far"]:
				var filename := String(part.get(field, ""))
				if filename.is_empty():
					continue
				var path := MotionRig.image_path(item.path, filename)
				if slots.has(path):
					continue
				var tex := MotionRig.read_image(item.path, filename)
				if tex == null:
					continue
				slots[path] = images.size()
				images.append([tex.get_image(), Vector2.ZERO])
	return slots


func set_atlas_kinds(slots: Dictionary, kinds: Array[int]) -> void:
	atlas_kinds.clear()
	for path: String in slots:
		atlas_kinds[path] = kinds[slots[path]]


func update(view, delta: float) -> void:
	if _units.is_empty() or not view.batcher.has_method("set_motion_parts"):
		return
	var sim = view.sim
	var tick_changed: bool = _last_tick != sim.tick
	if tick_changed:
		_strikes.clear()
		var raw: PackedFloat32Array = sim.native.get_fixed_strikes()
		for i in range(0, raw.size(), 4):
			_strikes[int(raw[i])] = [Vector2(raw[i + 1], raw[i + 2]), raw[i + 3]]
		_last_tick = sim.tick
	var parts := {}
	for unit: int in _units:
		if sim.alive[unit] == 0:
			continue
		var pos: Vector2 = sim.pos[unit]
		var state: Dictionary = _states.get(unit, {"pos": pos, "walking": false, "time": 0.0})
		if tick_changed:
			state.walking = state.pos.distance_squared_to(pos) > 0.00001
			state.pos = pos
		state.time = fmod(state.time + delta, 3600.0)
		_states[unit] = state
		var foot: Vector2 = view.foot_of(unit)
		if not view.cull_rect.grow(160.0).has_point(foot):
			continue
		var rig: Dictionary = sim.motion_rigs[sim.utype[unit]]
		var direction: Vector2 = sim.facing[unit]
		var mirror := -1.0 if direction.x < direction.y else 1.0
		var facing := "far" if direction.x + direction.y < 0.0 else "near"
		var clip := "walk" if state.walking else "idle"
		var elapsed: float = state.time
		var locked_target: Variant = null
		if _strikes.has(unit):
			var strike: Array = _strikes[unit]
			var locked: Vector2 = strike[0]
			var screen: Vector2 = view.world(locked.x, locked.y,
				view.renderer.ground_at(locked.x, locked.y)) - foot
			var spear: Dictionary = rig.data.clips.spear.spear
			var authored: Array = spear.to
			locked_target = Vector2(screen.x * mirror, screen.y + float(authored[1]))
			elapsed = strike[1]
			clip = "spear"
		var pose := MotionRig.sample(rig.data, clip, elapsed, facing, locked_target)
		var packed := PackedFloat32Array()
		for part: Dictionary in pose.parts:
			var path := MotionRig.image_path(rig.path, part.image)
			if not atlas_kinds.has(path):
				continue
			var transform: Transform2D = part.transform
			var corner: Vector2 = transform * -Vector2(part.pivot)
			packed.append_array(PackedFloat32Array([atlas_kinds[path], corner.x * mirror, corner.y,
				transform.x.x * mirror, transform.x.y, transform.y.x * mirror, transform.y.y]))
		if not packed.is_empty():
			parts[unit] = packed
	view.batcher.set_motion_parts(parts)
