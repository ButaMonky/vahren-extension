# The rig evaluator supplies the same transforms in the workshop and in battle.
# Put its parts in the existing depth-sorted batch, where scenery and terrain can hide them.
extends RefCounted

const MotionRig := preload("res://scripts/motion_rig.gd")
enum NativeEvent { HIT = 0, DEATH = 1, HAZARD = 3, EFFECT = 4 }
const CORNERS := Vector4i(0, 1, 2, 3)
const MESH_CELLS := [
	Vector4i(0, 1, 4, 3), Vector4i(1, 2, 5, 4),
	Vector4i(3, 4, 7, 6), Vector4i(4, 5, 8, 7),
]

# 16ビット整数の範囲で任意の三角形を登録し、旧来の種類番号と区別する。
const TOPOLOGY_TRIANGLE_BASE := 1048576
const TOPOLOGY_TRIANGLES_PER_ROW := 256
const MAX_TOPOLOGY_TRIANGLES := 65536

var atlas_kinds := {}
var _image_sizes := {}
var _mesh_paths := {}
var _mesh_kinds := {}
var _topology_sources := {}
var _topology_slots := {}
var _topology_uv_texture: ImageTexture
var _bound_topology_material: ShaderMaterial
var _bound_topology_texture: ImageTexture
var _units: Array[int] = []
var _seen_units := 0
var _states := {}
var _last_tick := -1
var _strikes := {}
var _hit_durations := {}
var _hit_starts := {}
var _defeat_durations := {}
var _defeat_times := {}


func reset(sim) -> void:
	_units.clear()
	_states.clear()
	_strikes.clear()
	_last_tick = -1
	_seen_units = 0
	_hit_durations.clear()
	_hit_starts.clear()
	_defeat_durations.clear()
	_defeat_times.clear()
	for kind: int in sim.motion_rigs:
		var hit: Dictionary = sim.motion_rigs[kind].data.clips.get("hit", {})
		if not hit.is_empty():
			_hit_durations[kind] = float(hit.duration)
		var defeat: Dictionary = sim.motion_rigs[kind].data.clips.get("defeat", {})
		if not defeat.is_empty():
			_defeat_durations[kind] = float(defeat.duration)
	_sync_units(sim)


# 1描画で数刻み進むときも、被弾した刻みを取りこぼさない。
func on_step(sim) -> void:
	if _hit_durations.is_empty() and _defeat_durations.is_empty():
		return
	var events: PackedFloat32Array = sim.native.get_events()
	for offset in range(0, events.size(), 5):
		var kind := int(events[offset])
		if kind == NativeEvent.DEATH:
			var unit := int(events[offset + 1])
			if unit >= 0 and unit < sim.n and sim.alive[unit] == 0 and _defeat_durations.has(sim.utype[unit]):
				_defeat_times[unit] = 0.0
			continue
		var amount := events[offset + 4]
		if not ((kind in [NativeEvent.HIT, NativeEvent.HAZARD] and amount > 0.0)
				or (kind == NativeEvent.EFFECT and amount < 0.0)):
			continue
		var target := int(events[offset + 2])
		if target >= 0 and target < sim.n and sim.alive[target] != 0 and _hit_durations.has(sim.utype[target]):
			_hit_starts[target] = sim.tick


func _hit_elapsed(unit: int, rig_type: int, tick: int, step_seconds: float) -> float:
	if not _hit_starts.has(unit):
		return -1.0
	var elapsed := float(tick - int(_hit_starts[unit])) * step_seconds
	if elapsed >= float(_hit_durations.get(rig_type, 0.0)):
		_hit_starts.erase(unit)
		return -1.0
	return elapsed


func _sync_units(sim) -> void:
	for unit: int in range(_seen_units, sim.n):
		if sim.motion_rigs.has(sim.utype[unit]):
			_units.append(unit)
	_seen_units = sim.n


func unit_transformed(view, unit: int) -> void:
	_units.erase(unit)
	_hit_starts.erase(unit)
	_defeat_times.erase(unit)
	_strikes.erase(unit)
	if view.sim.motion_rigs.has(view.sim.utype[unit]):
		_units.append(unit)
		_units.sort()
	elif _units.is_empty() and view.batcher.has_method("set_motion_parts"):
		view.batcher.set_motion_parts({})


func append_atlas_images(sim, images: Array) -> Dictionary:
	_image_sizes.clear()
	_mesh_paths.clear()
	_topology_sources.clear()
	var slots := {}
	var used_types := {}
	for unit: int in _units:
		used_types[sim.utype[unit]] = true
	# 演出からの変身と召喚に備え、まだ出ていない兵種も取り込む。
	for kind: int in sim.awakening_types.values():
		if sim.motion_rigs.has(kind):
			used_types[kind] = true
	# 戦闘の途中で足した型（BATTLE-SUMMON-SKILLS §8）は、足したときに読み足す。
	if sim.has_method(&"late_type_numbers"):
		for kind: int in sim.late_type_numbers():
			if sim.motion_rigs.has(kind):
				used_types[kind] = true
	# 戦闘中の増員に備え、召喚できる兵種の絵も開始時に取り込む。
	for definition: Dictionary in sim.types:
		var wave: Dictionary = definition.get("summon_wave", {})
		var target := int(wave.get("unit_type", -1))
		if sim.motion_rigs.has(target):
			used_types[target] = true
	for kind: int in used_types:
		var item: Dictionary = sim.motion_rigs[kind]
		var topology_by_part := {}
		for part: Dictionary in item.data.parts:
			var paths := {}
			for field in ["image", "image_far"]:
				var filename := String(part.get(field, ""))
				if filename.is_empty():
					continue
				var path := MotionRig.image_path(item.path, filename)
				if part.has("mesh"):
					_mesh_paths[path] = true
				if part.has("mesh_topology"):
					paths[path] = true
				if slots.has(path):
					continue
				var tex := MotionRig.read_image(item.path, filename)
				if tex == null:
					continue
				slots[path] = images.size()
				_image_sizes[path] = tex.get_size()
				images.append([tex.get_image(), Vector2.ZERO])
			if not paths.is_empty():
				topology_by_part[part.id] = {"mesh":part.mesh_topology, "paths":paths}
		if not topology_by_part.is_empty():
			_topology_sources[kind] = topology_by_part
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
	_build_topology_atlas(slots, batcher, places, atlas_size)


# 画像は既存アトラスを使い、1面につき3点の絶対UVだけを別の表に並べる。
func _build_topology_atlas(slots: Dictionary, batcher: Object, places: Array[Vector2i], atlas_size: Vector2) -> void:
	_topology_slots.clear()
	_topology_uv_texture = null
	if not batcher.has_method("set_motion_triangle_count"):
		return
	var table := PackedFloat32Array()
	var skipped := false
	for unit_type: int in _topology_sources:
		var by_part := {}
		for id: String in _topology_sources[unit_type]:
			var source: Dictionary = _topology_sources[unit_type][id]
			var indices := MotionRig.topology_indices(source.mesh.triangles)
			var by_image := {}
			for path: String in source.paths:
				if not slots.has(path):
					continue
				var first := table.size() / 8
				var count := indices.size() / 3
				if first + count > MAX_TOPOLOGY_TRIANGLES:
					skipped = true
					continue
				by_image[path] = first
				var origin := Vector2(places[slots[path]]) / atlas_size
				var size: Vector2 = _image_sizes[path] / atlas_size
				var uvs := PackedVector2Array()
				for vertex: Dictionary in source.mesh.vertices:
					var uv := Vector2(vertex.uv[0], vertex.uv[1])
					uvs.append(origin + uv * size)
				for i in range(0, indices.size(), 3):
					var a := uvs[indices[i]]
					var b := uvs[indices[i + 1]]
					var c := uvs[indices[i + 2]]
					table.append_array(PackedFloat32Array([a.x, a.y, b.x, b.y, c.x, c.y, 0.0, 0.0]))
			by_part[id] = by_image
		_topology_slots[unit_type] = by_part
	if skipped:
		push_warning("戦闘の任意メッシュがアトラスの上限を超えました。登録できない画像は剛体で描きます。")
	var count := table.size() / 8
	if not batcher.set_motion_triangle_count(count):
		_topology_slots.clear()
		push_warning("戦闘の任意メッシュのUVを登録できません。画像は剛体で描きます。")
		return
	if count > 0:
		var width := TOPOLOGY_TRIANGLES_PER_ROW * 2
		var height := ceili(float(count) / TOPOLOGY_TRIANGLES_PER_ROW)
		table.resize(width * height * 4)
		var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBAF, table.to_byte_array())
		_topology_uv_texture = ImageTexture.create_from_image(image)
		if _topology_uv_texture == null or not _topology_uv_texture.get_rid().is_valid():
			_topology_slots.clear()
			_topology_uv_texture = null
			batcher.set_motion_triangle_count(0)
			push_warning("戦闘のUVテクスチャを作成できません。任意メッシュの画像は剛体で描きます。")


# アトラスを引き継いでも、変形に使う元の絵の寸法と分割番号を引き続き使う。
func inherit_atlas(previous: RefCounted) -> void:
	atlas_kinds = previous.atlas_kinds.duplicate()
	_image_sizes = previous._image_sizes.duplicate()
	_mesh_kinds = previous._mesh_kinds.duplicate()
	_topology_slots = previous._topology_slots.duplicate()
	_topology_uv_texture = previous._topology_uv_texture


func update(view, delta: float) -> void:
	var sim = view.sim
	if sim.n > _seen_units:
		_sync_units(sim)
	if _units.is_empty() or not view.batcher.has_method("set_motion_parts"):
		return
	if _topology_uv_texture != null or _bound_topology_material != null:
		var material := view._sprites.material as ShaderMaterial
		if material != _bound_topology_material or _bound_topology_texture != _topology_uv_texture:
			material.set_shader_parameter("motion_uv_tex", _topology_uv_texture)
			_bound_topology_material = material
			_bound_topology_texture = _topology_uv_texture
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
		var rig_type: int = sim.utype[unit]
		var fallen: bool = sim.alive[unit] == 0
		var defeat_time := -1.0
		if fallen:
			_hit_starts.erase(unit)
			if not _defeat_times.has(unit):
				continue
			defeat_time = _defeat_times[unit]
			if defeat_time >= float(_defeat_durations[rig_type]):
				_defeat_times.erase(unit)
				continue
			# 決着して計算が止まった後も、最後に倒れたユニットを描画時間で再生する。
			_defeat_times[unit] = defeat_time + delta
		var rig: Dictionary = sim.motion_rigs[rig_type]
		var state: Dictionary
		var hit_time := -1.0
		if not fallen:
			hit_time = _hit_elapsed(unit, rig_type, sim.tick, sim.dt)
			var pos: Vector2 = sim.pos[unit]
			state = _states.get(unit, {"pos": pos, "walking": false, "time": 0.0, "walk_weight": 0.0})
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
		if fallen:
			pose = MotionRig.sample(rig.data, "defeat", defeat_time, facing)
		elif _strikes.has(unit):
			var strike: Array = _strikes[unit]
			var locked: Vector2 = strike[0]
			var screen: Vector2 = view.world(locked.x, locked.y,
				view.renderer.ground_at(locked.x, locked.y)) - foot
			var spear: Dictionary = rig.data.clips.spear.spear
			var authored: Array = spear.to
			var locked_target := Vector2(screen.x * mirror, screen.y + float(authored[1]))
			pose = MotionRig.sample(rig.data, "spear", strike[1], facing, locked_target)
		elif hit_time >= 0.0:
			pose = MotionRig.sample(rig.data, "hit", hit_time, facing)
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
		var topology_by_part: Dictionary = _topology_slots.get(rig_type, {})
		for part: Dictionary in pose.parts:
			var path := MotionRig.image_path(rig.path, part.image)
			if not atlas_kinds.has(path):
				continue
			var kind: int = atlas_kinds[path]
			if kind < 0:
				continue
			if part.has("topology_transforms") and topology_by_part.has(part.id):
				var first: int = topology_by_part[part.id].get(path, -1)
				if first >= 0:
					_pack_topology(packed, part, first, _image_sizes[path], mirror)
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
		# 意図的に隠した絵だけの組では、既定のユニット画像を出さない。
		# 面積ゼロの四角を送ると、従来の描画バッチでも画像の差し替えを保てる。
		if packed.is_empty() and pose.get("has_hidden_parts", false):
			packed.resize(7)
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


# 並びを変えず、任意三角形も従来と同じ7値で送る。
func _pack_topology(out: PackedFloat32Array, part: Dictionary, first: int, size: Vector2, mirror: float) -> void:
	var points := MotionRig.topology_positions(part, size)
	var indices: PackedInt32Array = part.topology_indices
	var write := out.size()
	var face := first
	out.resize(write + indices.size() * 7 / 3)
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var ab := points[indices[i + 1]] - a
		var ac := points[indices[i + 2]] - a
		out[write] = float(-TOPOLOGY_TRIANGLE_BASE - face)
		out[write + 1] = a.x * mirror
		out[write + 2] = a.y
		out[write + 3] = ab.x * mirror
		out[write + 4] = ab.y
		out[write + 5] = ac.x * mirror
		out[write + 6] = ac.y
		write += 7
		face += 1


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
