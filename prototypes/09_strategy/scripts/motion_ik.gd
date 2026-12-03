# 手足の先から、親とその親の二つの回転を求める。結果は普通の回転キーにできる。
extends RefCounted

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
	var wanted_first := first
	if length > MIN_LENGTH:
		# 二つの長さと目標までの距離から、ひじ・ひざの横への張り出しを求める。
		var along := clampf((first_length * first_length + length * length - second_length * second_length)
			/ (2.0 * length), -first_length, first_length)
		var sideways := sqrt(maxf(0.0, first_length * first_length - along * along))
		var perpendicular := Vector2(-forward.y, forward.x)
		wanted_first = forward * along + perpendicular * sideways * (-1.0 if bend < 0 else 1.0)
	var upper_delta := first.angle_to(wanted_first)
	var lower_delta := second.rotated(upper_delta).angle_to(wanted_tip - wanted_first)
	# 上の骨の座標が反転していれば、下の骨の回転で進む向きも反転する。
	lower_delta *= signf(shoulder.determinant())
	return {
		"ok": true,
		"rotations": {
			upper: _rotation_at(pose, definitions[upper], shoulder) + rad_to_deg(upper_delta),
			lower: _rotation_at(pose, definitions[lower], lower_local) + rad_to_deg(lower_delta),
		},
		"tip": upstream * (shoulder.origin + wanted_tip),
		"reachable": is_equal_approx(distance, length),
		"reason": "",
	}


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
