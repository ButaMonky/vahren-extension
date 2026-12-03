# 複数のレーンにある選択キーを、すべて確認してから一度に編集する。
extends RefCounted

const TIME_EPSILON := 0.000001
const INVALID_SELECTION := "選んだキーを確認してください。"
const OUTSIDE_DURATION := "キーが動きの時間の範囲を超えます。"
const OVERLAP := "同じレーンでキーの時刻が重なります。"


static func shift_problem(groups: Array[Dictionary], duration: float, delta: float, duplicate: bool) -> String:
	if not is_finite(duration) or not is_finite(delta) or duration < 0.0:
		return OUTSIDE_DURATION
	var lanes := _selected_lanes(groups)
	if lanes.size() != groups.size():
		return INVALID_SELECTION
	if delta == 0.0 and not duplicate:
		return ""
	for lane: Dictionary in lanes:
		if lane.marked.is_empty():
			continue
		var points: Array[Dictionary] = []
		for time: float in lane.times:
			if duplicate or not lane.marked.has(time):
				points.append({"time": time, "edited": false})
		for start: float in lane.marked:
			var target := start + delta
			if not is_finite(target) or target < -TIME_EPSILON or target > duration + TIME_EPSILON:
				return OUTSIDE_DURATION
			points.append({"time": clampf(target, 0.0, duration), "edited": true})
		points.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
		for i in range(1, points.size()):
			var before: Dictionary = points[i - 1]
			var after: Dictionary = points[i]
			if (before.edited or after.edited) and float(after.time) - float(before.time) <= TIME_EPSILON:
				return OVERLAP
	return ""


static func apply_shift(groups: Array[Dictionary], duration: float, delta: float, duplicate: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not shift_problem(groups, duration, delta, duplicate).is_empty():
		return result
	for group: Dictionary in groups:
		var keys: Array = group["keys"]
		var selected: Array = group["selected"].duplicate() if duplicate else group["selected"]
		for original: Array in selected:
			var key := original.duplicate(true) if duplicate else original
			if delta != 0.0:
				key[0] = clampf(float(original[0]) + delta, 0.0, duration)
			if duplicate:
				keys.append(key)
			result.append({"bone": group.bone, "lane": group.lane, "key": key})
		if not selected.is_empty() and delta != 0.0:
			keys.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	return result


static func delete_problem(groups: Array[Dictionary]) -> String:
	var lanes := _selected_lanes(groups)
	if lanes.size() != groups.size():
		return INVALID_SELECTION
	for i in groups.size():
		var marked: Dictionary = lanes[i].marked
		if groups[i].bone.is_empty() and not marked.is_empty() and marked.size() == lanes[i].times.size():
			return "このレーンにはキーを1つ以上残してください。"
	return ""


static func apply_delete(groups: Array[Dictionary]) -> void:
	if not delete_problem(groups).is_empty():
		return
	for group: Dictionary in groups:
		var selected: Array = group["selected"]
		if selected.is_empty():
			continue
		var keys: Array = group["keys"]
		var marked := {}
		for key: Array in selected:
			marked[float(key[0])] = true
		var kept := []
		for key: Array in keys:
			if not marked.has(float(key[0])):
				kept.append(key)
		keys.assign(kept)


# 時刻で元のキーを引き、内容が同じ写しでも実際のキーと取り違えない。
static func _selected_lanes(groups: Array[Dictionary]) -> Array[Dictionary]:
	var lanes: Array[Dictionary] = []
	var seen := {}
	for group: Dictionary in groups:
		if not group.get("bone") is String or not group.get("lane") is String:
			return []
		var label := [group.bone, group.lane]
		if seen.has(label) or not group.get("keys") is Array or not group.get("selected") is Array:
			return []
		seen[label] = true
		var by_time := {}
		for key: Variant in group["keys"]:
			if not _has_time(key):
				return []
			var time := float(key[0])
			if by_time.has(time):
				return []
			by_time[time] = key
		var marked := {}
		for key: Variant in group["selected"]:
			if not _has_time(key):
				return []
			var time := float(key[0])
			if marked.has(time) or not is_same(by_time.get(time), key):
				return []
			marked[time] = true
		lanes.append({"times": by_time.keys(), "marked": marked})
	return lanes


static func _has_time(key: Variant) -> bool:
	return key is Array and key.size() >= 2 and (key[0] is float or key[0] is int) and is_finite(float(key[0]))
