# 粒の出生時刻から、対応する立ち絵の骨にある位置を計算する。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const LIMIT_OFFSET := 2048.0
const POINT_LIMIT := 768
const SERIES_LIMIT := 24


# 保存するのは同じ場面の帯ID、骨IDと、骨からのピクセルのずれ。
static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 3 or not value.get("portrait") is String 			or not value.get("bone") is String or value.portrait.strip_edges().is_empty() or value.bone.strip_edges().is_empty():
		return false
	var offset: Variant = value.get("offset")
	if not offset is Array or offset.size() != 2:
		return false
	for component: Variant in offset:
		if not (component is float or component is int) or not is_finite(float(component)) or absf(float(component)) > LIMIT_OFFSET:
			return false
	return true


static func portrait(shot: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in shot.get("tracks", []):
		if track.kind == "portrait" and track.id == id:
			return track
	return {}


static func name_of(track: Dictionary, fallback: String) -> String:
	var title := String(track.get("title", "")).strip_edges()
	return title if not title.is_empty() else String(track.get("id", fallback))


# 骨が消えても保存データは読み込める。発生元の帯と骨の名前を検査へ出す。
static func binding_problem(shot: Dictionary, track: Dictionary, load_rig: Callable) -> String:
	var binding: Dictionary = track.get("bone_emitter", {})
	if binding.is_empty():
		return ""
	var source := portrait(shot, binding.portrait)
	var bone: String = binding.bone
	if source.is_empty():
		return "粒子「%s」の立ち絵「%s」がありません（骨「%s」）。" % [name_of(track, ""), binding.portrait, bone]
	var rig: Dictionary = load_rig.call(source.get("source", ""))
	if rig.is_empty():
		return "粒子「%s」の立ち絵「%s」で動きの素材を開けません（骨「%s」）。" % [name_of(track, ""), name_of(source, ""), bone]
	if not _has_bone(rig, bone):
		return "粒子「%s」の立ち絵「%s」に骨「%s」がありません。" % [name_of(track, ""), name_of(source, ""), bone]
	return ""


static func _has_bone(rig: Dictionary, id: String) -> bool:
	return rig.get("bones", []).any(func(bone: Dictionary) -> bool: return bone.id == id)


# 出た粒が手を追わないよう、現在の立ち絵ではなく粒が出た時点の骨を読む。
class Series:
	var signature: Array
	var rig: Dictionary
	var source: Dictionary
	var binding: Dictionary
	var chain: Array[Dictionary]
	var motions := {}
	var pose_at: Callable
	var points := {}
	var order := PackedFloat64Array()
	var next_slot := 0

	func at(when: float) -> Variant:
		if points.has(when):
			return points[when]
		var result: Variant = null
		if when >= float(source.start) and when < float(source.end):
			var pose: Dictionary = pose_at.call(source, when)
			if not motions.has(pose.clip):
				if motions.size() >= SERIES_LIMIT:
					motions.clear()
				motions[pose.clip] = Rig.prepare_bone_transform(rig, pose.clip, chain)
			var bone := Rig.sample_bone_transform(motions[pose.clip], pose.get("clip_offset", pose.offset),
				rig.get("clips", {}), pose.bone_expression_drivers)
			var offset := Vector2(float(binding.offset[0]), float(binding.offset[1]))
			var stage := Transform2D(deg_to_rad(float(pose.rotation)), Vector2.ONE * float(pose.scale), 0.0, Vector2(pose.x, pose.y))
			var point := stage * (bone * offset)
			if point.is_finite():
				result = point
		if order.size() < POINT_LIMIT:
			order.append(when)
		else:
			points.erase(order[next_slot])
			order[next_slot] = when
			next_slot = (next_slot + 1) % POINT_LIMIT
		points[when] = result
		return result


# 素材と帯のキーが同じときだけ、停止や巻き戻しを挟んでも出生位置を再利用する。
static func origins(load_rig: Callable, pose_at: Callable) -> Origins:
	return Origins.new(_resolve_source.bind(load_rig), pose_at)


static func _resolve_source(shot: Dictionary, track: Dictionary, load_rig: Callable) -> Array:
	var binding: Variant = track.get("bone_emitter")
	if not valid(binding) or not load_rig.is_valid():
		return []
	var source := portrait(shot, binding.portrait)
	if source.is_empty():
		return []
	var rig: Dictionary = load_rig.call(source.get("source", ""))
	if rig.is_empty() or not _has_bone(rig, binding.bone):
		return []
	return [binding, source, rig]


class Origins:
	var _list: Array[Series] = []
	var _source: Callable
	var _pose_at: Callable

	func _init(source: Callable, pose_at: Callable) -> void:
		_source = source
		_pose_at = pose_at

	func clear() -> void:
		_list.clear()

	func resolve(shot: Dictionary, track: Dictionary) -> Series:
		var found: Array = _source.call(shot, track)
		if found.is_empty():
			return null
		var binding: Dictionary = found[0]
		var source: Dictionary = found[1]
		var rig: Dictionary = found[2]
		var path: String = source.get("source", "")
		var signature := [binding, path, source.start, source.end, source.get("key_start"),
			source.get("properties", {}), source.get("keys", {}), source.get("expression_parameters", []),
			source.get("split_group")]
		for index in range(_list.size() - 1, -1, -1):
			var cached: Series = _list[index]
			if cached.signature == signature and is_same(cached.rig, rig):
				_list.remove_at(index)
				_list.append(cached)
				return cached
		var series := Series.new()
		series.signature = signature.duplicate(true)
		series.rig = rig
		series.source = source.duplicate(true)
		series.binding = binding.duplicate(true)
		series.chain = Rig.bone_chain(rig, binding.bone)
		if series.chain.is_empty():
			return null
		series.pose_at = _pose_at
		if _list.size() == SERIES_LIMIT:
			_list.pop_front()
		_list.append(series)
		return series
