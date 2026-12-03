# 手足の先から、親とその親の二つの回転を求める。結果は普通の回転キーにできる。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const Keyframes := preload("res://scripts/keyframes.gd")
const MIN_LENGTH := 0.00001
const BASIS_TOLERANCE := 0.0001


# 目標と結果はリグの座標。bend は、右向きの目標に対して +1 で下、-1 で上へ曲げる。
static func solve(data: Dictionary, pose: Dictionary, end_id: String, target: Vector2, bend: int) -> Dictionary:
	if not target.is_finite():
		return _failure("目標の座標に有限の数を入れてください。")
	var definitions := {}
	var raw_definitions: Variant = data.get("bones")
	if raw_definitions is Array:
		for bone: Variant in raw_definitions:
			if bone is Dictionary and bone.get("id") is String:
				definitions[bone.id] = bone
	var lower := _parent_id(definitions, end_id)
	var upper := _parent_id(definitions, lower)
	if lower.is_empty() or upper.is_empty() or not definitions.has(upper) or lower == end_id or upper in [lower, end_id]:
		return _failure("終点の骨には、親とその親の二本が必要です。")
	for id: String in [upper, lower]:
		var limit_error := Rig.joint_limit_error(definitions[id])
		if not limit_error.is_empty():
			return _failure(limit_error)
	var raw_bones: Variant = pose.get("bones")
	if not raw_bones is Dictionary:
		return _failure("現在の姿勢に、選んだ骨の位置がありません。")
	var posed: Dictionary = raw_bones
	for id: String in [upper, lower, end_id]:
		var sampled: Variant = posed.get(id)
		if not sampled is Transform2D or not sampled.is_finite():
			return _failure("現在の姿勢に、選んだ骨の位置がありません。")
	var upstream := Transform2D.IDENTITY
	var upstream_id := _parent_id(definitions, upper)
	if not upstream_id.is_empty():
		var matrix: Variant = posed.get(upstream_id)
		if not matrix is Transform2D or not _can_invert(matrix):
			return _failure("親の骨の拡大を 0 以外にしてください。")
		upstream = matrix

	# 上の骨の親を基準にすれば、その親までの縦横別の拡大や反転を扱える。
	var inverse := upstream.affine_inverse()
	var shoulder: Transform2D = inverse * posed[upper]
	var elbow: Transform2D = inverse * posed[lower]
	if not _uniform_basis(shoulder):
		return _failure("上の骨の縦と横の拡大を、同じ大きさの 0 以外の値にしてください。")
	var lower_local := shoulder.affine_inverse() * elbow
	if not _uniform_basis(lower_local):
		return _failure("下の骨の縦と横の拡大を、同じ大きさの 0 以外の値にしてください。")

	var end: Transform2D = inverse * posed[end_id]
	var first := elbow.origin - shoulder.origin
	var second := end.origin - elbow.origin
	var first_length := first.length()
	var second_length := second.length()
	if not is_finite(first_length) or not is_finite(second_length) or minf(first_length, second_length) <= MIN_LENGTH:
		return _failure("回す骨の長さが 0 です。次の骨を離して置いてください。")

	var desired := inverse * target - shoulder.origin
	var distance := desired.length()
	if not is_finite(distance):
		return _failure("目標が遠すぎます。骨の近くに指定してください。")
	var length := clampf(distance, absf(first_length - second_length), first_length + second_length)
	var forward := desired / distance if distance > MIN_LENGTH else (first + second).normalized()
	if forward.is_zero_approx():
		forward = first / first_length
	var wanted_tip := forward * length
	var along := first_length
	var sideways := 0.0
	if length > MIN_LENGTH:
		# 二つの長さと目標までの距離から、ひじ・ひざの横への張り出しを求める。
		along = clampf((first_length * first_length + length * length - second_length * second_length)
			/ (2.0 * length), -first_length, first_length)
		sideways = sqrt(maxf(0.0, first_length * first_length - along * along))
	var upper_start := _rotation_at(pose, definitions[upper], shoulder)
	var lower_start := _rotation_at(pose, definitions[lower], lower_local)
	if not is_finite(upper_start) or not is_finite(lower_start):
		return _failure("現在の骨の回転に有限の数を入れてください。")
	var reflection := signf(shoulder.determinant())
	var upper_bounds := _bounds(definitions[upper])
	var lower_bounds := _bounds(definitions[lower])
	var candidates: Array = []
	var side := -1.0 if bend < 0 else 1.0
	for direction: float in [side, -side]:
		var wanted_first := first
		if length > MIN_LENGTH:
			wanted_first = forward * along + Vector2(-forward.y, forward.x) * sideways * direction
		var upper_delta := first.angle_to(wanted_first)
		var lower_delta := second.rotated(upper_delta).angle_to(wanted_tip - wanted_first) * reflection
		var angles := [upper_start + rad_to_deg(upper_delta), lower_start + rad_to_deg(lower_delta)]
		if upper_bounds.is_empty() and lower_bounds.is_empty():
			return {"ok": true, "rotations": {upper: angles[0], lower: angles[1]},
				"tip": upstream * (shoulder.origin + wanted_tip), "reachable": is_equal_approx(distance, length), "reason": ""}
		candidates.append(angles)

	# 届かないときの最近点は、どちらかの角度の上下限か、二本が一直線になる所にある。
	# 片方を固定すると、もう片方の回転による先端の軌道は親座標内の円弧になる。
	for upper_angle: float in upper_bounds:
		var turn := deg_to_rad(upper_angle - upper_start)
		var elbow_to_target := desired - first.rotated(turn)
		for delta: float in _arc_turns(second.rotated(turn), elbow_to_target, upstream):
			candidates.append([upper_angle, lower_start + delta * reflection])
		for lower_angle: float in lower_bounds:
			candidates.append([upper_angle, lower_angle])
	var straight := lower_start + rad_to_deg(second.angle_to(first)) * reflection
	var fixed_lower := lower_bounds.duplicate()
	fixed_lower.append(straight)
	fixed_lower.append(straight + 180.0)
	for lower_angle: float in fixed_lower:
		lower_angle = _fit_angle(lower_angle, lower_start, lower_bounds)
		var arm := first + second.rotated(deg_to_rad(lower_angle - lower_start) * reflection)
		for delta: float in _arc_turns(arm, desired, upstream):
			candidates.append([upper_start + delta, lower_angle])

	var best_distance := INF
	var best_tip := Vector2.ZERO
	var rotations := {}
	var reachable := false
	for angles: Array in candidates:
		var upper_angle := _fit_angle(angles[0], upper_start, upper_bounds)
		var lower_angle := _fit_angle(angles[1], lower_start, lower_bounds)
		var forearm := second.rotated(deg_to_rad(lower_angle - lower_start) * reflection)
		var tip := (first + forearm).rotated(deg_to_rad(upper_angle - upper_start))
		var rig_tip := upstream * (shoulder.origin + tip)
		if not rig_tip.is_finite():
			continue
		var offset := upstream.basis_xform(tip - desired)
		var miss := offset.x * offset.x + offset.y * offset.y
		if miss < best_distance:
			best_distance = miss
			rotations = {upper: upper_angle, lower: lower_angle}
			best_tip = rig_tip
			reachable = tip.distance_to(desired) <= maxf(1.0, distance) * 0.00001
			if reachable:
				break
	if rotations.is_empty():
		return _failure("座標や回転が大きすぎます。骨の設定を確認してください。")
	return {
		"ok": true, "rotations": rotations, "tip": best_tip, "reachable": reachable, "reason": "",
	}


# 指定区間の始点で足先を決め、二本の回転だけを通常のキーにする。
static func bake_foot_lock(data: Dictionary, clip_id: String, end_id: String,
		from: float, to: float, bend: int) -> Dictionary:
	var source: Dictionary = data.get("clips", {}).get(clip_id, {})
	var duration := float(source.get("duration", 0.0))
	if not is_finite(from) or not is_finite(to) or from < 0.0 or to > duration or to - from < 0.001 or to - from > 60.0:
		return {"problem": "時間軸で 0.001～60 秒の接地区間を指定してください。"}
	var definitions := {}
	for bone: Dictionary in data.bones:
		definitions[bone.id] = bone
	var lower := _parent_id(definitions, end_id)
	var upper := _parent_id(definitions, lower)
	if upper.is_empty() or not definitions.has(upper):
		return {"problem": "親が二本つながった足先の骨を選んでください。"}
	var chain := [upper, lower]
	var original_tracks: Dictionary = source.get("tracks", {})
	var probe_clip := source.duplicate()
	probe_clip.loop = false
	probe_clip.erase("spear")
	var probe := {"bones": data.bones, "clips": {clip_id: probe_clip}}
	var start_pose := Rig.sample(probe, clip_id, from)
	if not start_pose.bones.has(end_id):
		return {"problem": "始点の足先を計算できません。"}
	var foot: Transform2D = start_pose.bones[end_id]
	var anchor := foot.origin
	var authored := _foot_lock_key_times(definitions, original_tracks, end_id, chain, from, to)
	var miss := from
	for rate: float in [30.0, 60.0, 120.0]:
		probe_clip.tracks = original_tracks
		var times := _foot_lock_sample_times(authored, from, to, rate)
		var baked := {upper: [], lower: []}
		for frame in times.size():
			var time := times[frame]
			var pose := Rig.sample(probe, clip_id, time)
			pose.local_rotations = {}
			for id: String in chain:
				var keys: Array = original_tracks.get(id, {}).get("rotation", [])
				pose.local_rotations[id] = float(definitions[id].get("rotation", 0.0)) 					if keys.is_empty() else float(Keyframes.sample(keys, time))
			var solved := solve(data, pose, end_id, anchor, bend)
			if not solved.ok:
				return {"problem": "%.3f 秒の接地を計算できません。%s" % [time, solved.reason]}
			if not solved.reachable:
				return {"problem": "%.3f 秒で足先が接地点に届かないため、記録しませんでした。" % time}
			for id: String in chain:
				var angle: float = solved.rotations[id]
				if frame > 0:
					angle = _fit_angle(angle, float(baked[id][-1][1]), _bounds(definitions[id]))
				baked[id].append([time, angle, "linear"])

		var checked := _check_foot_lock(probe, clip_id, end_id, original_tracks, chain, baked, anchor)
		if checked < 0.0:
			var tracks := original_tracks.duplicate()
			for id: String in chain:
				var lanes: Dictionary = tracks.get(id, {}).duplicate()
				var old: Array = lanes.get("rotation", [])
				var prefix := old.filter(func(key: Array) -> bool: return float(key[0]) < from)
				var suffix := old.filter(func(key: Array) -> bool: return float(key[0]) > to)
				lanes.rotation = prefix + baked[id] + suffix
				tracks[id] = lanes
			var clip := source.duplicate()
			clip.tracks = tracks
			return {"problem": "", "clip": clip, "count": times.size()}
		miss = checked
	return {"problem": "%.3f 秒の前後で姿勢が急に変わり、足先が接地点からずれます。区間を分けてください。" % miss}


# コマの間にある親のキーなど、足先に影響が残る元の時刻も必ず評価する。
static func _foot_lock_key_times(definitions: Dictionary, tracks: Dictionary, end_id: String,
		chain: Array, from: float, to: float) -> PackedFloat64Array:
	var times := PackedFloat64Array()
	var seen := {}
	var id := end_id
	while definitions.has(id) and not seen.has(id):
		seen[id] = true
		var lanes: Dictionary = tracks.get(id, {})
		for lane: String in lanes:
			if lane == "rotation" and id in chain:
				continue
			for key: Array in lanes[lane]:
				var time := float(key[0])
				if time > from and time < to:
					times.append(time)
		id = _parent_id(definitions, id)
	return times


static func _foot_lock_sample_times(authored: PackedFloat64Array, from: float, to: float,
		rate: float) -> PackedFloat64Array:
	var candidates := authored.duplicate()
	var steps := ceili((to - from) * rate)
	for i in range(1, steps):
		candidates.append(lerpf(from, to, float(i) / steps))
	candidates.sort()
	var times := PackedFloat64Array([from])
	for time in candidates:
		if time - times[-1] > 0.0000001 and to - time > 0.0000001:
			times.append(time)
	times.append(to)
	return times


# 通常再生でキー間も同じ地点を保つか測る。丸ごとのキー列を毎回走査しない。
static func _check_foot_lock(probe: Dictionary, clip_id: String, end_id: String, source: Dictionary,
		chain: Array, baked: Dictionary, anchor: Vector2) -> float:
	var tracks := source.duplicate()
	var window := {}
	for id: String in chain:
		var lanes: Dictionary = tracks.get(id, {}).duplicate()
		lanes.rotation = []
		window[id] = lanes.rotation
		tracks[id] = lanes
	probe.clips[clip_id].tracks = tracks
	var samples: Array = baked[chain[0]]
	for i in samples.size() - 1:
		for id: String in chain:
			window[id].assign([baked[id][i], baked[id][i + 1]])
		for fraction: float in [0.25, 0.5, 0.75]:
			var time := lerpf(float(samples[i][0]), float(samples[i + 1][0]), fraction)
			var foot: Transform2D = Rig.sample(probe, clip_id, time).bones[end_id]
			if foot.origin.distance_to(anchor) > 0.25:
				return time
	return -1.0


# 上下限のない骨は従来どおり自由に回す。角度の単位と原点は通常の回転キーと同じ。
static func _bounds(bone: Dictionary) -> PackedFloat64Array:
	if bone.has("limit_min_deg") and bone.has("limit_max_deg"):
		return PackedFloat64Array([bone.limit_min_deg, bone.limit_max_deg])
	return PackedFloat64Array()


# 同じ姿勢を表す角度のうち、可動域に入り、現在の回転キーから最も近い値を選ぶ。
static func _fit_angle(angle: float, current: float, bounds: PackedFloat64Array) -> float:
	if absf(angle - current) > 180.0:
		angle = current + wrapf(angle - current, -180.0, 180.0)
	if bounds.is_empty() or (angle >= bounds[0] and angle <= bounds[1]):
		return angle
	if angle < bounds[0]:
		angle += 360.0 * ceilf((bounds[0] - angle) / 360.0)
	else:
		angle -= 360.0 * ceilf((angle - bounds[1]) / 360.0)
	if angle >= bounds[0] and angle <= bounds[1]:
		return angle
	var to_min := absf(wrapf(angle - bounds[0], -180.0, 180.0))
	var to_max := absf(wrapf(angle - bounds[1], -180.0, 180.0))
	return bounds[0] if to_min <= to_max else bounds[1]


# 円上で目標との距離が極小になる回転を求める。親の縦横倍率が違うとリグ座標では楕円になる。
static func _arc_turns(arm: Vector2, target: Vector2, parent: Transform2D) -> PackedFloat64Array:
	if arm.is_zero_approx() or _uniform_basis(parent):
		return PackedFloat64Array([rad_to_deg(arm.angle_to(target))])
	# 楕円の主軸に合わせると、角度 t での距離の二乗の微分は
	# 2 * (d sin(t) cos(t) + u sin(t) - v cos(t)) となる。
	var major := 0.5 * atan2(2.0 * parent.x.dot(parent.y), parent.x.length_squared() - parent.y.length_squared())
	var axis := Vector2.from_angle(major) * arm.length()
	var x := parent.basis_xform(axis)
	var y := parent.basis_xform(Vector2(-axis.y, axis.x))
	var goal := parent.basis_xform(target)
	var d := y.length_squared() - x.length_squared()
	var u := goal.dot(x)
	var v := goal.dot(y)
	# sin(t) cos(t) で割った微分が単調になるよう、各象限を tan(t)^3 = -v/u で分ける。
	var cut := atan2(-signf(v) * pow(absf(v), 1.0 / 3.0), signf(u) * pow(absf(u), 1.0 / 3.0))
	var cuts := PackedFloat64Array([0.0, PI / 2, PI, 3 * PI / 2, TAU, fposmod(cut, TAU), fposmod(cut + PI, TAU)])
	cuts.sort()
	var turns := PackedFloat64Array()
	for i in range(1, cuts.size()):
		var lo := cuts[i - 1]
		var hi := cuts[i]
		turns.append(rad_to_deg(wrapf(major + lo - arm.angle(), -PI, PI)))
		var initial := signf(_ellipse_slope(lo, d, u, v))
		if initial == signf(_ellipse_slope(hi, d, u, v)):
			continue
		for step in 32:
			var mid := (lo + hi) * 0.5
			if signf(_ellipse_slope(mid, d, u, v)) == initial:
				lo = mid
			else:
				hi = mid
		turns.append(rad_to_deg(wrapf(major + (lo + hi) * 0.5 - arm.angle(), -PI, PI)))
	return turns


# 距離が増える向きから、区間内の極値を二分法で探す。
static func _ellipse_slope(t: float, d: float, u: float, v: float) -> float:
	return (d * cos(t) + u) * sin(t) - v * cos(t)


static func _parent_id(definitions: Dictionary, id: String) -> String:
	var bone: Dictionary = definitions.get(id, {})
	var parent: Variant = bone.get("parent", "")
	return parent if parent is String else ""


static func _can_invert(matrix: Transform2D) -> bool:
	var axis_product := matrix.x.length() * matrix.y.length()
	return matrix.is_finite() and is_finite(axis_product) and axis_product > 0.0 \
		and absf(matrix.determinant()) > axis_product * BASIS_TOLERANCE


static func _uniform_basis(matrix: Transform2D) -> bool:
	if not _can_invert(matrix):
		return false
	var x_length := matrix.x.length()
	var y_length := matrix.y.length()
	return absf(x_length - y_length) <= maxf(x_length, y_length) * BASIS_TOLERANCE \
		and absf(matrix.x.dot(matrix.y)) <= x_length * y_length * BASIS_TOLERANCE


# 回転キーの現在値があれば、それを基準に一周以上回した値も保つ。
static func _rotation_at(pose: Dictionary, bone: Dictionary, local: Transform2D) -> float:
	var hints: Variant = pose.get("local_rotations")
	if hints is Dictionary:
		var angle: Variant = hints.get(bone.id)
		if (angle is float or angle is int) and is_finite(float(angle)):
			return float(angle)
	var current := rad_to_deg(local.x.angle())
	if float(bone.get("scale_x", 1.0)) < 0:
		current -= 180.0
	var rest := float(bone.get("rotation", 0.0))
	return rest + wrapf(current - rest, -180.0, 180.0)


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "rotations": {}, "tip": Vector2.ZERO, "reachable": false, "reason": reason}
