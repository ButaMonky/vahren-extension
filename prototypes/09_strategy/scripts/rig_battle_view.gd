# The rig evaluator supplies the same transforms in the workshop and in battle.
# Put its parts in the existing depth-sorted batch, where scenery and terrain can hide them.
extends RefCounted

const MotionRig := preload("res://scripts/motion_rig.gd")
const CORNERS := Vector4i(0, 1, 2, 3)
const MESH_CELLS := [
	Vector4i(0, 1, 4, 3), Vector4i(1, 2, 5, 4),
	Vector4i(3, 4, 7, 6), Vector4i(4, 5, 8, 7),
]

var atlas_kinds := {}
var _image_sizes := {}
var _mesh_paths := {}
var _mesh_kinds := {}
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
	_mesh_paths.clear()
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
				if part.has("mesh"):
					_mesh_paths[path] = true
				if slots.has(path):
					continue
				var tex := MotionRig.read_image(item.path, filename)
				if tex == null:
					continue
				slots[path] = images.size()
				_image_sizes[path] = tex.get_size()
				images.append([tex.get_image(), Vector2.ZERO])
	return slots


# 九点メッシュでは、元画像を複製せず、四分割した範囲を同じアトラスに登録する。
func set_atlas_kinds(slots: Dictionary, kinds: Array[int], batcher: Object,
		places: Array[Vector2i], atlas_size: Vector2) -> void:
	atlas_kinds.clear()
	_mesh_kinds.clear()
	var deform := batcher.has_method("supports_motion_corner_pins")
	for path: String in slots:
		var slot: int = slots[path]
		atlas_kinds[path] = kinds[slot]
		if not deform or not _mesh_paths.has(path):
			continue
		# 奇数幅でも、中央の頂点に合うよう画像の半分を小数で扱う。
		var half: Vector2 = _image_sizes[path] * 0.5
		var cell_kinds := PackedInt32Array()
		for y in 2:
			for x in 2:
				var origin := Vector2(places[slot]) + Vector2(x, y) * half
				var region := Rect2(origin / atlas_size, half / atlas_size)
				cell_kinds.append(batcher.add_kind(region, half, Vector2.ZERO))
		_mesh_kinds[path] = cell_kinds


# アトラスを引き継いでも、変形に使う元の絵の寸法と分割番号を引き続き使う。
func inherit_atlas(previous: RefCounted) -> void:
	atlas_kinds = previous.atlas_kinds.duplicate()
	_image_sizes = previous._image_sizes.duplicate()
	_mesh_kinds = previous._mesh_kinds.duplicate()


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
	var shared_poses := {}
	var deform: bool = view.batcher.has_method("supports_motion_corner_pins")
	for unit: int in _units:
		if sim.alive[unit] == 0:
			continue
		var pos: Vector2 = sim.pos[unit]
		var state: Dictionary = _states.get(unit, {"pos": pos, "walking": false, "time": 0.0, "walk_weight": 0.0})
		var rig_type: int = sim.utype[unit]
		var rig: Dictionary = sim.motion_rigs[rig_type]
		if tick_changed:
			state.walking = state.pos.distance_squared_to(pos) > 0.00001
			state.pos = pos
		# 画面の外でも歩き具合を進め、途中で立ち止まったら現在の姿勢から戻す。
		var target_weight := 1.0 if state.walking else 0.0
		if state.walk_weight != target_weight:
			var clip: Dictionary = rig.data.clips.get("walk" if state.walking else "idle", {})
			var seconds := float(clip.get("blend_seconds", 0.0))
			if seconds > 0.0:
				state.walk_weight = move_toward(state.walk_weight, target_weight, delta / seconds)
			else:
				state.walk_weight = target_weight
		state.time = fmod(state.time + delta, 3600.0)
		_states[unit] = state
		var foot: Vector2 = view.foot_of(unit)
		if not view.cull_rect.grow(160.0).has_point(foot):
			continue
		var direction: Vector2 = sim.facing[unit]
		var mirror := pose_mirror(direction)
		var facing := pose_facing(direction)
		var pose: Dictionary
		var pose_key := []
		if _strikes.has(unit):
			var strike: Array = _strikes[unit]
			var locked: Vector2 = strike[0]
			var screen: Vector2 = view.world(locked.x, locked.y,
				view.renderer.ground_at(locked.x, locked.y)) - foot
			var spear: Dictionary = rig.data.clips.spear.spear
			var authored: Array = spear.to
			var locked_target := Vector2(screen.x * mirror, screen.y + float(authored[1]))
			pose = MotionRig.sample(rig.data, "spear", strike[1], facing, locked_target)
		else:
			# 同じ再生時刻でも、歩きへ移る途中の割合が違えば別の姿勢になる。
			pose_key = [rig_type, state.walk_weight, state.time, facing, mirror]
			var cached: Variant = shared_poses.get(pose_key)
			if cached is PackedFloat32Array:
				if not cached.is_empty():
					parts[unit] = cached
				continue
			pose = MotionRig.sample_locomotion(rig.data, state.time, facing, state.walk_weight)
		var packed := PackedFloat32Array()
		for part: Dictionary in pose.parts:
			var path := MotionRig.image_path(rig.path, part.image)
			if not atlas_kinds.has(path):
				continue
			var kind: int = atlas_kinds[path]
			if kind < 0:
				continue
			if deform and part.has("mesh_transforms") and _mesh_kinds.has(path):
				var size: Vector2 = _image_sizes[path]
				var points := MotionRig.mesh_positions(part, size)
				var cell_kinds: PackedInt32Array = _mesh_kinds[path]
				for cell in MESH_CELLS.size():
					_pack_quad(packed, cell_kinds[cell], points, MESH_CELLS[cell], size * 0.5, mirror)
				continue
			if deform and part.has("corner_transforms"):
				var size: Vector2 = _image_sizes[path]
				_pack_quad(packed, kind, MotionRig.corner_positions(part, size), CORNERS, size, mirror)
				continue
			var transform: Transform2D = part.transform
			var corner: Vector2 = transform * -Vector2(part.pivot)
			packed.append_array(PackedFloat32Array([kind, corner.x * mirror, corner.y,
				transform.x.x * mirror, transform.x.y, transform.y.x * mirror, transform.y.y]))
		if not pose_key.is_empty():
			shared_poses[pose_key] = packed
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
	var pose := MotionRig.sample_locomotion(rig.data, state.get("time", 0.0),
		pose_facing(direction), state.get("walk_weight", 0.0))
	var bone: String = muzzle.bone
	if not pose.get("bones", {}).has(bone):
		return null
	var matrix: Transform2D = pose.bones[bone]
	var local := matrix * Vector2(muzzle.offset_x, muzzle.offset_y)
	return Vector2(local.x * pose_mirror(direction), local.y)


# ひと区画を左上から右下に分け、既存の二つの三角形として送る。
func _pack_quad(out: PackedFloat32Array, kind: int, points: PackedVector2Array,
		ids: Vector4i, size: Vector2, mirror: float) -> void:
	var origin := points[ids.x]
	var top := (points[ids.y] - origin) / size.x
	var right := (points[ids.z] - points[ids.y]) / size.y
	var bottom := (points[ids.z] - points[ids.w]) / size.x
	var left := (points[ids.w] - origin) / size.y
	out.append_array(PackedFloat32Array([-2 * kind - 1, origin.x * mirror, origin.y,
		top.x * mirror, top.y, right.x * mirror, right.y]))
	out.append_array(PackedFloat32Array([-2 * kind - 2, origin.x * mirror, origin.y,
		bottom.x * mirror, bottom.y, left.x * mirror, left.y]))
