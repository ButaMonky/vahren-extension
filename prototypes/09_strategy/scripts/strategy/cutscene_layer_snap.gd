# 押し始めに固定側の端を時刻順に並べ、移動中は前後の候補だけを比較する。
extends RefCounted

var times := PackedFloat64Array()


func prepare(tracks: Array, moving: Array = []) -> void:
	var excluded := {}
	for id: String in moving:
		excluded[id] = true
	times.clear()
	for track: Dictionary in tracks:
		if not excluded.has(track.id):
			times.append(track.start)
			times.append(track.end)
	times.sort()


func nearest(edges: PackedFloat64Array, radius: float) -> Dictionary:
	var best := {}
	var distance := INF
	for edge in edges.size():
		var i := times.bsearch(edges[edge])
		for j in range(maxi(0, i - 1), mini(times.size(), i + 1)):
			var gap := absf(times[j] - edges[edge])
			if gap > radius:
				continue
			if gap < distance - 1e-12 or (absf(gap - distance) <= 1e-12 and times[j] < best.time):
				best = {"time": times[j], "edge": edge, "object": true}
				distance = gap
	return best
