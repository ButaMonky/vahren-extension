# The rig evaluator supplies the same transforms in the workshop and in battle.
# Put its parts in the existing depth-sorted batch, where scenery and terrain can hide them.
extends RefCounted

const MotionRig := preload("res://scripts/motion_rig.gd")

var atlas_kinds := {}
var _image_sizes := {}
var _units: Array[int] = []
var _seen_units := 0
var _states := {}
var _last_tick := -1
var _strikes := {}


func reset(sim) -> void:
	_units.clear()
	_states.clear()
	_strikes.clear()
	_last_tick = -1
	_seen_units = 0
	_sync_units(sim)


func _sync_units(sim) -> void:
	for unit: int in range(_seen_units, sim.n):
		if sim.motion_rigs.has(sim.utype[unit]):
			_units.append(unit)
	_seen_units = sim.n


func append_atlas_images(sim, images: Array) -> Dictionary:
	_image_sizes.clear()
	var slots := {}
	var used_types := {}
	for unit: int in _units:
		used_types[sim.utype[unit]] = true
	# 戦闘中の増員に備え、召喚できる兵種の絵も開始時に取り込む。
	for definition: Dictionary in sim.types:
		var wave: Dictionary = definition.get("summon_wave", {})
		var target := int(wave.get("unit_type", -1))
		if sim.motion_rigs.has(target):
			used_types[target] = true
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
				_image_sizes[path] = tex.get_size()
				images.append([tex.get_image(), Vector2.ZERO])
	return slots


func set_atlas_kinds(slots: Dictionary, kinds: Array[int]) -> void:
	atlas_kinds.clear()
	for path: String in slots:
		atlas_kinds[path] = kinds[slots[path]]


func update(view, delta: float) -> void:
	var sim = view.sim
	if sim.n > _seen_units:
		_sync_units(sim)
	if _units.is_empty() or not view.batcher.has_method("set_motion_parts"):
		return
	var tick_changed: bool = _last_tick != sim.tick
	if tick_changed:
		_strikes.clear()
		var raw: PackedFloat32Array = sim.native.get_fixed_strikes()
		for i in range(0, raw.size(), 4):
			_strikes[int(raw[i])] = [Vector2(raw[i + 1], raw[i + 2]), raw[i + 3]]
		_last_tick = sim.tick
	var parts := {}
	var deform: bool = view.batcher.has_method("supports_motion_corner_pins")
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
		var mirror := pose_mirror(direction)
		var facing := pose_facing(direction)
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
			var kind: int = atlas_kinds[path]
			if kind < 0:
				continue
			if deform and part.has("corner_transforms"):
				_pack_corners(packed, kind, part, _image_sizes[path], mirror)
				continue
			var transform: Transform2D = part.transform
			var corner: Vector2 = transform * -Vector2(part.pivot)
			packed.append_array(PackedFloat32Array([kind, corner.x * mirror, corner.y,
				transform.x.x * mirror, transform.x.y, transform.y.x * mirror, transform.y.y]))
		if not packed.is_empty():
			parts[unit] = packed
	view.batcher.set_motion_parts(parts)


# 本体と発射の光で、手前・奥と左右反転の切替をそろえる。
static func pose_facing(direction: Vector2) -> String:
	return "far" if direction.x + direction.y < 0.0 else "near"


static func pose_mirror(direction: Vector2) -> float:
	return -1.0 if direction.x < direction.y else 1.0


# 今の描画フレームの歩行・待機の姿勢から、発射時の向きで発射点を組み立てる。
func muzzle_offset(sim, source: int, direction: Vector2, muzzle: Dictionary) -> Variant:
	var rig: Dictionary = sim.motion_rigs.get(sim.utype[source], {})
	if rig.is_empty():
		return null
	var state: Dictionary = _states.get(source, {})
	var clip := "walk" if state.get("walking", false) else "idle"
	var pose := MotionRig.sample(rig.data, clip, float(state.get("time", 0.0)), pose_facing(direction))
	var bone: String = muzzle.bone
	if not pose.get("bones", {}).has(bone):
		return null
	var matrix: Transform2D = pose.bones[bone]
	var local := matrix * Vector2(muzzle.offset_x, muzzle.offset_y)
	return Vector2(local.x * pose_mirror(direction), local.y)


# 画像の対角線で二つに分け、従来と同じ位置・二軸の形式で描画に渡す。
func _pack_corners(out: PackedFloat32Array, kind: int, part: Dictionary, size: Vector2, mirror: float) -> void:
	var p := MotionRig.corner_positions(part, size)
	var top: Vector2 = (p[1] - p[0]) / size.x
	var right: Vector2 = (p[2] - p[1]) / size.y
	var bottom: Vector2 = (p[2] - p[3]) / size.x
	var left: Vector2 = (p[3] - p[0]) / size.y
	out.append_array(PackedFloat32Array([-2 * kind - 1, p[0].x * mirror, p[0].y,
		top.x * mirror, top.y, right.x * mirror, right.y]))
	out.append_array(PackedFloat32Array([-2 * kind - 2, p[0].x * mirror, p[0].y,
		bottom.x * mirror, bottom.y, left.x * mirror, left.y]))
