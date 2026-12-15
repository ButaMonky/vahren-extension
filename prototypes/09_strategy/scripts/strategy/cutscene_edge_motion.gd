# 端をつかんだShift移動。つかんだ端の可動域を求めてから、
# 同じ側がそろう帯に同量の移動を適用する。
extends RefCounted

const Shared := preload("cutscene_shared_edge.gd")
const Layers := preload("cutscene_layers.gd")
const Points := preload("cutscene_band_points.gd")
const Keys := preload("cutscene_key_tools.gd")


# 別の帯にぶつかる手前で止める。離したときの確定にも同じ移動量を使う。
static func plan(shot: Dictionary, row: int, left: bool, delta: float, fps: float, connected := {}) -> Dictionary:
	var track: Dictionary = shot.tracks[row]
	var linked: Dictionary = connected if not connected.is_empty() else Shared.connected(shot, track, left, false)
	var moving := {row: left}
	var neighbors := {}
	for i: int in linked:
		if linked[i] == left:
			moving[i] = left
		else:
			neighbors[i] = not left
	var first := float(track.start)
	var last := float(track.end)
	var bound := Points.limit(track, left, fps)
	if left:
		delta = minf(delta, minf(bound, maxf(first, last - 1.0 / fps)) - first)
	else:
		delta = maxf(delta, maxf(bound, minf(last, first + 1.0 / fps)) - last)
	var layers := {}
	var spans := {}
	var protected := {}
	var bases := preload("cutscene_split_drag.gd").clip_bases(shot.tracks)
	var duration := float(shot.duration)
	var numbers := Layers.layers_in_track_order(shot)
	for i: int in moving:
		var member: Dictionary = shot.tracks[i]
		if member.get("locked", false):
			delta = 0.0
		layers[member.id] = numbers[i]
		spans[numbers[i]] = member
		if bases.has(member.get("split_group", member.id)):
			protected[member.get("split_group", member.id)] = member
		delta = maxf(delta, -float(member.start))
	for i in shot.tracks.size():
		if moving.has(i) or neighbors.has(i):
			continue
		var other: Dictionary = shot.tracks[i]
		if spans.has(numbers[i]):
			delta = _limit(delta, spans[numbers[i]], other)
		var group: String = other.get("split_group", other.id)
		if protected.has(group):
			delta = _limit(delta, protected[group], other)
	var edges := {}
	for i: int in moving:
		var member: Dictionary = shot.tracks[i]
		var start := Keys.frame_boundary(float(member.start) + delta, fps)
		var end := Keys.frame_boundary(float(member.end) + delta, fps)
		edges[i] = PackedFloat64Array([start, end])
		duration = maxf(duration, end)
	# 反対側の隣接帯は外側の端を固定。共通の境界はつかんだ帯と同じ丸め結果を使う。
	var boundary: float = edges[row][0 if left else 1]
	for i: int in neighbors:
		var other: Dictionary = shot.tracks[i]
		edges[i] = PackedFloat64Array([other.start, boundary] if left else [boundary, other.end])
	return {"neighbors": neighbors, "edges": edges, "shift": delta, "duration": duration, "layers": layers, "problem": ""}


# 同段の帯、および別段にあるクリッピング土台の分割片を越えない。
static func _limit(delta: float, member: Dictionary, other: Dictionary) -> float:
	if other.end <= member.start:
		return maxf(delta, float(other.end) - float(member.start))
	if other.start >= member.end:
		return minf(delta, float(other.start) - float(member.end))
	return delta
