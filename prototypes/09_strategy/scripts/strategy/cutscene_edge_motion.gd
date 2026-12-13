# 端をつかんだShift移動。つかんだ端の可動域を求めてから、
# 同じ側がそろう帯に同量の移動を適用する。
extends RefCounted

const Shared := preload("cutscene_shared_edge.gd")
const Layers := preload("cutscene_layers.gd")
const Points := preload("cutscene_band_points.gd")
const Keys := preload("cutscene_key_tools.gd")


# 別の帯にぶつかる手前で止める。離したときの確定にも同じ移動量を使う。
static func plan(shot: Dictionary, row: int, left: bool, delta: float, fps: float) -> Dictionary:
	var track: Dictionary = shot.tracks[row]
	var linked := Shared.connected(shot, track, left, false)
	linked[row] = left
	var first := float(track.start)
	var last := float(track.end)
	var bound := Points.limit(track, left, fps)
	if left:
		delta = minf(delta, minf(bound, maxf(first, last - 1.0 / fps)) - first)
	else:
		delta = maxf(delta, maxf(bound, minf(last, first + 1.0 / fps)) - last)
	var layers := {}
	var spans := {}
	var duration := float(shot.duration)
	var numbers := Layers.layers_in_track_order(shot)
	for i: int in linked:
		var member: Dictionary = shot.tracks[i]
		if member.get("locked", false):
			delta = 0.0
		layers[member.id] = numbers[i]
		spans[numbers[i]] = member
		delta = maxf(delta, -float(member.start))
	for i in shot.tracks.size():
		if linked.has(i) or not spans.has(numbers[i]):
			continue
		var other: Dictionary = shot.tracks[i]
		var member: Dictionary = spans[numbers[i]]
		if other.end <= member.start:
			delta = maxf(delta, float(other.end) - float(member.start))
		elif other.start >= member.end:
			delta = minf(delta, float(other.start) - float(member.end))
	var edges := {}
	for i: int in linked:
		var member: Dictionary = shot.tracks[i]
		var start := Keys.frame_boundary(float(member.start) + delta, fps)
		var end := Keys.frame_boundary(float(member.end) + delta, fps)
		edges[i] = PackedFloat64Array([start, end])
		duration = maxf(duration, end)
	return {"edges": edges, "shift": delta, "duration": duration, "layers": layers, "problem": ""}
