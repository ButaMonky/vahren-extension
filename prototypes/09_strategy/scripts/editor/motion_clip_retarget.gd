# 別の骨組みへ、基準姿勢からの変化を通常のキーだけで移す。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const CLIP_FIELDS := ["duration", "loop", "tracks", "blend_seconds"]
const POSITION := ["x", "y"]


# 動く骨と、その親子関係を確かめるために必要な祖先を出す。
static func required_bones(document: Dictionary, clip_id: String) -> Array[String]:
	var definitions := bones_by_id(document)
	var required := {}
	var clip: Dictionary = document.clips.get(clip_id, {})
	for id: String in clip.get("tracks", {}):
		var track: Dictionary = clip.tracks[id]
		if not track.values().any(func(lane: Array) -> bool: return not lane.is_empty()):
			continue
		var ancestor := id
		while not ancestor.is_empty() and not required.has(ancestor):
			required[ancestor] = true
			ancestor = definitions[ancestor].get("parent", "")
	var ordered: Array[String] = []
	for id: String in definitions:
		if required.has(id):
			ordered.append(id)
	return ordered


static func bones_by_id(document: Dictionary) -> Dictionary:
	var result := {}
	for bone: Dictionary in document.bones:
		result[bone.id] = bone
	return result


# 保存した一コマだけを動きの対応表と変換に渡せる一時のキーにする。
static func with_pose_clip(document: Dictionary, title: String) -> Dictionary:
	var pose: Dictionary = document.get("saved_poses", {}).get(title, {})
	var tracks := {}
	for bone: Dictionary in document.bones:
		if not pose.has(bone.id):
			continue
		var keys := {}
		for channel: String in Rig.CHANNELS:
			keys[channel] = [[0.0, float(pose[bone.id][channel])]]
		tracks[bone.id] = keys
	var copy := document.duplicate()
	copy.clips = {title: {"duration":1.0, "tracks":tracks}} if not tracks.is_empty() else {}
	return copy


# ファイルも作品も変更せず、組が全部決まった時だけ書き込めるクリップを返す。
static func build(source: Dictionary, clip_id: String, destination: Dictionary, mapping: Dictionary) -> Dictionary:
	var source_problem := Rig.validate(source)
	if not source_problem.is_empty():
		return _error("元の作品を確認してください。 " + source_problem)
	var target_problem := Rig.validate(destination)
	if not target_problem.is_empty():
		return _error("移し先の作品を確認してください。 " + target_problem)
	var clip: Dictionary = source.clips.get(clip_id, {})
	if clip.is_empty():
		return _error("元の作品で移す動きを選んでください。")
	if clip.has("spear"):
		return _error("槍の動きには専用の画像と当たり判定があります。同じ作品の複製を使ってください。")
	for key in clip:
		if not key in CLIP_FIELDS:
			return _error("動きに移せない項目「%s」があります。" % key)

	var source_bones := bones_by_id(source)
	var target_bones := bones_by_id(destination)
	var required := required_bones(source, clip_id)
	var missing := PackedStringArray()
	var used := {}
	for id in required:
		var target: String = str(mapping.get(id, ""))
		if not target_bones.has(target):
			missing.append(_name(source_bones[id]))
			continue
		if used.has(target):
			return _error("移し先「%s」が重複しています。骨ごとに別の移し先を選んでください。" % _name(target_bones[target]))
		used[target] = true
	if not missing.is_empty():
		return _error("未割当の骨があります。対応を選んでください。 %s" % "、".join(missing))

	var tracks := {}
	for id in required:
		var from: Dictionary = source_bones[id]
		var to: Dictionary = target_bones[mapping[id]]
		var parent: String = from.get("parent", "")
		if to.get("parent", "") != mapping.get(parent, ""):
			return _error("「%s」と「%s」の親が対応していません。上の骨から対応を確認してください。" % [_name(from), _name(to)])
		var original: Dictionary = clip.get("tracks", {}).get(id, {})
		if original.is_empty():
			continue
		var transformed := _transfer_track(from, to, original)
		if not transformed.problem.is_empty():
			return _error("骨「%s」→「%s」。%s" % [_name(from), _name(to), transformed.problem])
		if not transformed.track.is_empty():
			tracks[to.id] = transformed.track
	var result := clip.duplicate(true)
	result.tracks = tracks
	return {"problem":"", "clip":result}


# 親の中で D_rest * S_rest^-1 * S(t) と同じ変形を作る。
# 既存形式の位置・回転・拡縮で表せるよう、基準軸の拡縮比をそろえる。
static func _transfer_track(from: Dictionary, to: Dictionary, original: Dictionary) -> Dictionary:
	var old_x := float(from.get("scale_x", 1.0))
	var old_y := float(from.get("scale_y", 1.0))
	var new_x := float(to.get("scale_x", 1.0))
	var new_y := float(to.get("scale_y", 1.0))
	if minf(minf(old_x, old_y), minf(new_x, new_y)) <= 0.0:
		return _error("基準姿勢に反転かゼロの拡縮があります。正の拡縮の骨を選んでください。")
	var ratio_x := new_x / old_x
	var ratio_y := new_y / old_y
	if not is_finite(ratio_x) or not is_finite(ratio_y) or absf(ratio_x - ratio_y) > 1e-10 * maxf(ratio_x, ratio_y):
		return _error("基準姿勢の縦横で拡縮の比が異なります。そろえてから移してください。")
	var turn := float(to.get("rotation", 0.0)) - float(from.get("rotation", 0.0))
	if not is_finite(turn):
		return _error("基準姿勢の角度差を計算できません。")
	var rotation := _rotation_coefficients(turn)
	var output := {}
	var start := Vector2(float(from.get("x", 0.0)), float(from.get("y", 0.0)))
	for axis in 2:
		var factors := (rotation if axis == 0 else Vector2(-rotation.y, rotation.x)) * ratio_x
		var lane := _transfer_position(original, factors, start, float(to.get(POSITION[axis], 0.0)))
		if not lane.problem.is_empty():
			return lane
		if not lane.keys.is_empty():
			output[POSITION[axis]] = lane.keys

	for channel: String in ["rotation", "scale_x", "scale_y"]:
		var keys: Array = original.get(channel, []).duplicate(true)
		for key: Array in keys:
			key[1] = float(key[1]) + turn if channel == "rotation" else float(key[1]) * ratio_x
		if not keys.is_empty():
			output[channel] = keys
	for keys: Array in output.values():
		for key: Array in keys:
			if not is_finite(float(key[1])):
				return _error("変換後のキーが数値の範囲を超えます。")
	return {"problem":"", "track":output}


# 直角はゼロを厳密に扱い、別々の位置レーンでもそのまま軸を入れ替えられる。
static func _rotation_coefficients(degrees: float) -> Vector2:
	var angle := fposmod(degrees, 360.0)
	match angle:
		0.0: return Vector2.RIGHT
		90.0: return Vector2.UP
		180.0: return Vector2.LEFT
		270.0: return Vector2.DOWN
	var radians := deg_to_rad(angle)
	return Vector2(cos(radians), -sin(radians))


static func _transfer_position(original: Dictionary, factors: Vector2, start: Vector2, destination: float) -> Dictionary:
	var horizontal: Array = original.get("x", []) if factors.x != 0.0 else []
	var vertical: Array = original.get("y", []) if factors.y != 0.0 else []
	if not horizontal.is_empty() and not vertical.is_empty() and not _same_curve(horizontal, vertical):
		return _error("XとYのキーの時刻か補間が違います。同じ時刻・補間にそろえると移せます。")
	var keys: Array = (horizontal if not horizontal.is_empty() else vertical).duplicate(true)
	for index in keys.size():
		var dx := float(horizontal[index][1]) - start.x if not horizontal.is_empty() else 0.0
		var dy := float(vertical[index][1]) - start.y if not vertical.is_empty() else 0.0
		keys[index][1] = destination + factors.x * dx + factors.y * dy
	return {"problem":"", "keys":keys}


static func _same_curve(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if float(a[i][0]) != float(b[i][0]):
			return false
		if i == a.size() - 1:
			continue
		var ease_a: String = a[i][2] if a[i].size() > 2 else "linear"
		var ease_b: String = b[i][2] if b[i].size() > 2 else "linear"
		if ease_a != ease_b or (ease_a == "curve" and a[i][3] != b[i][3]):
			return false
	return true


static func _name(bone: Dictionary) -> String:
	return str(bone.get("name", bone.id))


static func _error(reason: String) -> Dictionary:
	return {"problem":reason, "clip":{}}
