# MMD と同じ手順で骨の姿勢を計算する（段4）。計算は MMD の座標（左手系）のまま行い、最後に Godot の骨へ書く。
#
# 手順（MMD の決まり）：
#   1. 骨を「変形階層 → 番号」の順に並べる（物理の後で変形する骨は最後）。
#   2. その順に 1 本ずつ：
#        回転 ＝ 手で付けた回転 × IK の回転 × 付与の回転（付与元の回転を割合だけ）
#        移動 ＝ 休みの位置 ＋ 手で付けた移動 ＋ 付与の移動
#      を計算して、親の姿勢に掛ける。
#   3. IK の骨の番になったら、その場で CCD（つなぎの骨を先端から順に少しずつ回して、目標の骨を IK の骨へ近づける）を解く。
#      角度の制限があるつなぎ（ひざなど）は制限の中に収める。1 軸だけの制限は、その軸の回りだけで回す（ひざが横に曲がらない）。
#   ・固定軸の骨は、手で付けた回転を軸の回りだけにする。
#   ・骨の表情（ボーンモーフ）は、手で付けた移動と回転に重みで足す。
#   ・物理（段8）：物理の前の骨を計算 → 剛体を動かす → 物理で動く骨をその姿勢にし、子の骨を付け直す → 物理の後の骨。
# 物理を使わなければ時間で変わる物を覚えないので、同じ入力なら同じ姿勢になる。
# 計算は C++ 版（native/mmd/mmd_solver_core、MmdSolverNative）があればそちらで行う（同じ手順・同じ式で約 20 倍速い）。
# 下の GDScript の計算は、C++ 版が無いときと、試験で答えを比べるために残している。
extends RefCounted

const LIMIT_EPSILON := 1e-4

var model: Dictionary
var count := 0
var order: PackedInt32Array            # 計算の順
var rest_local: PackedVector3Array     # 休みの位置（親からの差、MMD の単位）
var parents: PackedInt32Array
var anim_move: PackedVector3Array      # 手で付けた移動（表情も足した物）
var anim_rotate: Array[Quaternion] = []
var ik_rotate: Array[Quaternion] = []
var append_move: PackedVector3Array
var append_rotate: Array[Quaternion] = []
var local_xf: Array[Transform3D]:      # 計算した局所の姿勢
	get:
		_sync()
		return _local
var global_xf: Array[Transform3D]:     # 計算した全体の姿勢（MMD の座標）
	get:
		_sync()
		return _global
var ik_enabled := {}                    # 骨の番号 → IK を使うか（既定はすべて使う）
var _user_move := {}
var _user_rotate := {}
var _morph_weights := {}
var _children: Array = []
var _local: Array[Transform3D] = []
var _global: Array[Transform3D] = []
# C++ 版（MmdSolverNative、native/mmd/mmd_solver_core）。同じ手順・同じ式で、ずっと速い。無ければ GDScript で計算する。
static var use_native := true
var native: RefCounted
var _dirty := false
var _names := {}  # 骨の名前 → 番号
var _morph_ids := PackedInt32Array()  # 骨・グループの表情の番号（C++ 版に重みを渡す）


func _init(data: Dictionary) -> void:
	model = data
	var bones: Array = data.bones
	count = bones.size()
	parents = PackedInt32Array()
	rest_local = PackedVector3Array()
	parents.resize(count)
	rest_local.resize(count)
	anim_move.resize(count)
	append_move.resize(count)
	for i in count:
		var b: Dictionary = bones[i]
		var p := int(b.parent)
		parents[i] = p if p >= 0 and p < count and p != i else -1
		rest_local[i] = b.position - (bones[parents[i]].position if parents[i] >= 0 else Vector3.ZERO)
		anim_rotate.append(Quaternion.IDENTITY)
		ik_rotate.append(Quaternion.IDENTITY)
		append_rotate.append(Quaternion.IDENTITY)
		_local.append(Transform3D.IDENTITY)
		_global.append(Transform3D.IDENTITY)
		_children.append([])
	for i in count:
		if parents[i] >= 0:
			_children[parents[i]].append(i)
	# 変形の順：物理の後か → 変形階層 → 番号。
	var ids := range(count)
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ba: Dictionary = bones[a]
		var bb: Dictionary = bones[b]
		var ka := [1 if ba.get("after_physics", false) else 0, int(ba.get("layer", 0)), a]
		var kb := [1 if bb.get("after_physics", false) else 0, int(bb.get("layer", 0)), b]
		return ka < kb)
	order = PackedInt32Array(ids)
	if use_native and ClassDB.class_exists("MmdSolverNative"):
		native = ClassDB.instantiate("MmdSolverNative")
		var morphs: Array = data.get("morphs", [])
		native.setup(bones, morphs)
		for mi in morphs.size():
			if morphs[mi].get("kind", "") in ["bone", "group"]:
				_morph_ids.append(mi)


# 骨の設定（付与の割合・変形階層など）を書き換えた後に呼ぶ（C++ 版は骨の設定を写して持っているため）。
func reload_model() -> void:
	_names.clear()
	if native != null:
		native.setup(model.bones, model.get("morphs", []))
		for index: int in _user_move:
			native.set_bone(index, _user_move[index], _user_rotate[index])


# ---- 入力 ----
func clear_pose() -> void:
	_user_move.clear()
	_user_rotate.clear()
	if native != null:
		native.clear_pose()


# 骨に移動と回転を付ける（MMD の座標と単位。VPD・VMD の値そのまま）。
func set_bone(index: int, move: Vector3, rotate: Quaternion) -> void:
	if index < 0 or index >= count:
		return
	_user_move[index] = move
	_user_rotate[index] = rotate.normalized()
	if native != null:
		native.set_bone(index, move, rotate)


func set_bone_by_name(bone_name: String, move: Vector3, rotate: Quaternion) -> bool:
	var index := find_bone(bone_name)
	set_bone(index, move, rotate)
	return index >= 0


func find_bone(bone_name: String) -> int:
	if _names.is_empty():
		for i in range(count - 1, -1, -1):  # 同じ名前が 2 つあれば、番号の小さい方
			_names[String(model.bones[i].name)] = i
	return _names.get(bone_name, -1)


func set_morph_weights(weights: Dictionary) -> void:
	_morph_weights = weights


# ---- 計算 ----
# physics：mmd_physics.gd（無ければ物理なし）。dt：物理をすすめる秒。reset_physics：剛体を今の骨の姿勢に置き直す。
func solve(physics: RefCounted = null, dt := 0.0, reset_physics := false) -> void:
	if native != null:
		_solve_native(physics, dt, reset_physics)
		return
	var bones: Array = model.bones
	for i in count:
		anim_move[i] = _user_move.get(i, Vector3.ZERO)
		var q: Quaternion = _user_rotate.get(i, Quaternion.IDENTITY)
		var b: Dictionary = bones[i]
		if b.has("fixed_axis"):
			q = _twist(q, (b.fixed_axis as Vector3).normalized())
		anim_rotate[i] = q
		ik_rotate[i] = Quaternion.IDENTITY
		append_rotate[i] = Quaternion.IDENTITY
		append_move[i] = Vector3.ZERO
	_apply_bone_morphs()
	var split := order.size()
	for k in order.size():
		if bones[order[k]].get("after_physics", false):
			split = k
			break
	for k in split:
		_solve_bone(order[k])
	if physics != null:
		_apply_physics(physics, dt, split, reset_physics)
	for k in range(split, order.size()):
		_solve_bone(order[k])


func _solve_native(physics: RefCounted, dt: float, reset_physics: bool) -> void:
	var weights := PackedFloat32Array()
	weights.resize(model.get("morphs", []).size())
	for mi in _morph_ids:
		weights[mi] = float(_morph_weights.get(model.morphs[mi].name, 0.0))
	native.set_morph_weights(weights)
	native.clear_ik_enabled()
	for bone: int in ik_enabled:
		native.set_ik_enabled(bone, bool(ik_enabled[bone]))
	native.solve_before_physics()
	_dirty = true
	if physics != null and physics.native.step_with_solver(native, dt, reset_physics):
		pass  # 剛体と骨の受け渡しも C++ の中で済んだ
	elif physics != null:
		_sync()
		if reset_physics:
			physics.reset(_global)
		physics.step(_global, dt)
		physics.write_bones(_global, _local, parents)
		var ids := PackedInt32Array()
		var flat := PackedFloat32Array()
		for bone: int in physics.driven:
			ids.append(bone)
			var x: Transform3D = _global[bone]
			for r in 3:
				flat.append_array([x.basis[0][r], x.basis[1][r], x.basis[2][r]])
			flat.append_array([x.origin.x, x.origin.y, x.origin.z])
		native.apply_physics(ids, flat)
	native.solve_after_physics()
	_dirty = true


# C++ 版の計算の結果を、local_xf・global_xf として読めるように写す（読まれた時だけ）。
func _sync() -> void:
	if not _dirty:
		return
	_dirty = false
	var g: PackedFloat32Array = native.get_globals()
	var l: PackedFloat32Array = native.get_locals()
	for i in count:
		_global[i] = _xf(g, i * 12)
		_local[i] = _xf(l, i * 12)


static func _xf(p: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Basis(Vector3(p[o], p[o + 3], p[o + 6]), Vector3(p[o + 1], p[o + 4], p[o + 7]), Vector3(p[o + 2], p[o + 5], p[o + 8])),
		Vector3(p[o + 9], p[o + 10], p[o + 11]))


func _solve_bone(i: int) -> void:
	_update_append(i)
	_update_local(i)
	_update_global(i)
	var b: Dictionary = model.bones[i]
	if b.has("ik") and ik_enabled.get(i, true):
		_solve_ik(i, b.ik)


# 物理：剛体を骨に合わせて進め、物理で動く骨の姿勢を受け取り、その子の骨を付け直す。
func _apply_physics(physics: RefCounted, dt: float, split: int, reset_physics: bool) -> void:
	if reset_physics:
		physics.reset(_global)
	physics.step(_global, dt)
	physics.write_bones(_global, _local, parents)
	var driven: Dictionary = physics.driven
	for k in split:
		var i := order[k]
		if driven.has(i):
			var p := parents[i]
			_local[i] = _global[p].affine_inverse() * _global[i] if p >= 0 else _global[i]
		else:
			_update_global(i)


# 骨の表情：重みに応じて移動を足し、回転を掛ける（グループの表情の中も見る）。
func _apply_bone_morphs() -> void:
	var collected := {}
	for mi in model.morphs.size():
		var w := float(_morph_weights.get(model.morphs[mi].name, 0.0))
		if w != 0.0:
			_collect_bone_morph(mi, w, collected, 0)
	for key: int in collected:
		for entry: Array in collected[key]:
			var offset: Dictionary = entry[0]
			var w: float = entry[1]
			anim_move[key] += (offset.move as Vector3) * w
			anim_rotate[key] = anim_rotate[key] * Quaternion.IDENTITY.slerp((offset.rotate as Quaternion).normalized(), clampf(w, 0.0, 1.0))


func _collect_bone_morph(index: int, weight: float, out: Dictionary, depth: int) -> void:
	if depth > 8 or index < 0 or index >= model.morphs.size():
		return
	var m: Dictionary = model.morphs[index]
	if m.kind == "bone":
		for o: Dictionary in m.offsets:
			var b := int(o.bone)
			if b >= 0 and b < count:
				if not out.has(b):
					out[b] = []
				out[b].append([o, weight])
	elif m.kind == "group":
		for o: Dictionary in m.offsets:
			_collect_bone_morph(int(o.morph), weight * float(o.ratio), out, depth + 1)


# 付与：付与元の（手で付けた＋IK の、または付与元の付与の）回転と移動を、割合だけ受け取る。
func _update_append(i: int) -> void:
	var b: Dictionary = model.bones[i]
	if not b.has("append"):
		return
	var ap: Dictionary = b.append
	var src := int(ap.parent)
	if src < 0 or src >= count or src == i:
		return
	var ratio := float(ap.ratio)
	var src_bone: Dictionary = model.bones[src]
	if ap.rotate:
		var q: Quaternion
		if ap.local:
			q = anim_rotate[src]
		elif src_bone.has("append"):
			q = append_rotate[src] * anim_rotate[src]
		else:
			q = anim_rotate[src]
		q = ik_rotate[src] * q
		append_rotate[i] = _scale_rotation(q, ratio)
	if ap.translate:
		var t: Vector3
		if ap.local:
			t = anim_move[src]
		elif src_bone.has("append"):
			t = append_move[src] + anim_move[src]
		else:
			t = anim_move[src]
		append_move[i] = t * ratio


func _update_local(i: int) -> void:
	var q := ik_rotate[i] * anim_rotate[i] * append_rotate[i]
	_local[i] = Transform3D(Basis(q.normalized()), rest_local[i] + anim_move[i] + append_move[i])


func _update_global(i: int) -> void:
	var p := parents[i]
	_global[i] = _global[p] * _local[i] if p >= 0 else _local[i]


# 骨 i とその子孫の全体の姿勢を作り直す（IK で回した後）。
func _update_subtree(i: int) -> void:
	_update_local(i)
	_update_global(i)
	var stack: Array = (_children[i] as Array).duplicate()
	while not stack.is_empty():
		var c: int = stack.pop_back()
		_update_global(c)
		stack.append_array(_children[c])


# ---- IK（CCD）----
func _solve_ik(ik_bone: int, ik: Dictionary) -> void:
	var target := int(ik.target)
	if target < 0 or target >= count:
		return
	var links: Array = ik.links
	var limit_angle := float(ik.limit)
	var loops := clampi(int(ik.loop), 1, 255)
	var plane_angles := {}
	for link: Dictionary in links:
		var li := int(link.bone)
		if li >= 0 and li < count:
			ik_rotate[li] = Quaternion.IDENTITY
			plane_angles[li] = 0.0
			_update_subtree(li)
	var best := INF
	var saved := {}
	for iteration in loops:
		_ccd_step(ik_bone, target, links, limit_angle, iteration, plane_angles)
		var dist := _global[ik_bone].origin.distance_to(_global[target].origin)
		if dist < best:
			best = dist
			for link: Dictionary in links:
				saved[int(link.bone)] = ik_rotate[int(link.bone)]
		else:
			# 遠くなったら、いちばん近かった時に戻して終わる。
			for li: int in saved:
				ik_rotate[li] = saved[li]
			for link: Dictionary in links:
				_update_subtree(int(link.bone))
			break
		if dist < 1e-4:
			break


func _ccd_step(ik_bone: int, target: int, links: Array, limit_angle: float, iteration: int, plane_angles: Dictionary) -> void:
	var ik_pos := _global[ik_bone].origin
	for link: Dictionary in links:
		var li := int(link.bone)
		if li < 0 or li >= count or li == target:
			continue
		var axis_only := _single_axis(link)
		if axis_only >= 0:
			_solve_plane(li, target, ik_pos, link, axis_only, limit_angle, iteration, plane_angles)
			continue
		var inv := _global[li].affine_inverse()
		var to_ik := (inv * ik_pos).normalized()
		var to_target := (inv * _global[target].origin).normalized()
		var dot := clampf(to_target.dot(to_ik), -1.0, 1.0)
		var angle := minf(acos(dot), limit_angle)
		if angle < 1e-3:
			continue
		var axis := to_target.cross(to_ik)
		if axis.length() < 1e-8:
			continue
		var rot := Quaternion(axis.normalized(), angle)
		var chain := ik_rotate[li] * anim_rotate[li] * rot
		if link.get("limited", false):
			chain = _limit_euler(chain, link.lower, link.upper)
		ik_rotate[li] = (chain * anim_rotate[li].inverse()).normalized()
		_update_subtree(li)


# つなぎの制限が 1 軸だけ（ひざなど）か。0 X・1 Y・2 Z、そうでなければ -1。
func _single_axis(link: Dictionary) -> int:
	if not link.get("limited", false):
		return -1
	var lo: Vector3 = link.lower
	var hi: Vector3 = link.upper
	var free := []
	for k in 3:
		if absf(lo[k]) > LIMIT_EPSILON or absf(hi[k]) > LIMIT_EPSILON:
			free.append(k)
	return free[0] if free.size() == 1 else -1


# 1 軸だけで回るつなぎ（ひざ）：その軸に垂直な面で、IK の骨と目標の骨の向きの角度だけ回す。
func _solve_plane(li: int, target: int, ik_pos: Vector3, link: Dictionary, axis_index: int, limit_angle: float, iteration: int, plane_angles: Dictionary) -> void:
	var axis := Vector3.ZERO
	axis[axis_index] = 1.0
	var inv := _global[li].affine_inverse()
	var to_ik := (inv * ik_pos).normalized()
	var to_target := (inv * _global[target].origin).normalized()
	var dot := clampf(to_target.dot(to_ik), -1.0, 1.0)
	var angle := minf(acos(dot), limit_angle)
	if angle < 1e-3:
		return
	# 回す向きは、両方を試して近い方。
	var lo := float((link.lower as Vector3)[axis_index])
	var hi := float((link.upper as Vector3)[axis_index])
	var current: float = plane_angles[li]
	var best_angle := current
	var best_dist := INF
	for sign: float in [1.0, -1.0]:
		var next := current + angle * sign
		if iteration == 0 and (next < lo or next > hi):
			# 1 回目に制限の外へ出る向きは、反対へ曲げてみる（伸びきったひざが曲がり始めるため）。
			next = current - angle * sign
		next = clampf(next, lo, hi)
		var q := Quaternion(axis, next)
		var test_local := Transform3D(Basis((q * anim_rotate[li] * append_rotate[li]).normalized()), _local[li].origin)
		var p := parents[li]
		var test_global := _global[p] * test_local if p >= 0 else test_local
		var tip := test_global * ((_global[li].affine_inverse()) * _global[target].origin)
		var d := tip.distance_to(ik_pos)
		if d < best_dist:
			best_dist = d
			best_angle = next
	plane_angles[li] = best_angle
	ik_rotate[li] = Quaternion(axis, best_angle)
	_update_subtree(li)


# オイラー角（X→Y→Z）にして制限の中に収める。
func _limit_euler(q: Quaternion, lower: Vector3, upper: Vector3) -> Quaternion:
	var e := Basis(q.normalized()).get_euler(EULER_ORDER_XYZ)
	e = Vector3(clampf(e.x, lower.x, upper.x), clampf(e.y, lower.y, upper.y), clampf(e.z, lower.z, upper.z))
	return Basis.from_euler(e, EULER_ORDER_XYZ).get_rotation_quaternion()


static func _twist(q: Quaternion, axis: Vector3) -> Quaternion:
	var v := Vector3(q.x, q.y, q.z)
	var p := axis * v.dot(axis)
	var t := Quaternion(p.x, p.y, p.z, q.w)
	return t.normalized() if t.length_squared() > 1e-12 else Quaternion.IDENTITY


static func _scale_rotation(q: Quaternion, ratio: float) -> Quaternion:
	if ratio >= 0.0:
		return Quaternion.IDENTITY.slerp(q, ratio)
	return Quaternion.IDENTITY.slerp(q.inverse(), -ratio)


# ---- Godot の骨へ書く ----
# MMD（左手系）→ Godot（右手系）：位置は Z を反転、回転は (x, y, z, w) → (-x, -y, z, w)。
func write_to(skeleton: Skeleton3D, unit: float) -> void:
	if native != null:
		native.write_to(skeleton, unit)
		return
	for i in mini(count, skeleton.get_bone_count()):
		var t := _local[i].origin
		var q := _local[i].basis.get_rotation_quaternion()
		skeleton.set_bone_pose_position(i, Vector3(t.x, t.y, -t.z) * unit)
		skeleton.set_bone_pose_rotation(i, Quaternion(-q.x, -q.y, q.z, q.w))


static func to_godot_rotation(q: Quaternion) -> Quaternion:
	return Quaternion(-q.x, -q.y, q.z, q.w)
