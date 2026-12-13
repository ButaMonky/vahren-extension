# 押し始めに固定側の端を時刻順に並べ、移動中は前後の候補だけを比較する。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")

var times := PackedFloat64Array()


func prepare(tracks: Array, moving: Array = [], playhead := -1.0) -> void:
	var excluded := {}
	for id: String in moving:
		excluded[id] = true
	times.clear()
	# 再生線は帯を動かす場合だけ、押下時の位置を候補にする。
	if playhead >= 0.0:
		times.append(playhead)
	for track: Dictionary in tracks:
		if not excluded.has(track.id):
			times.append(track.start)
			times.append(track.end)
			if playhead >= 0.0 and track.has("midpoints"):
				var origin := Cuts.key_origin(track)
				for offset: float in track.midpoints:
					var at := origin + offset
					if at > track.start and at < track.end:
						times.append(at)
	times.sort()


func nearest(edges: PackedFloat64Array, radius: float) -> Dictionary:
	var best := {}
	var distance := INF
	for edge in edges.size():
		var i := times.bsearch(edges[edge])
		for j in range(maxi(0, i - 1), mini(times.size(), i + 1)):
			var gap := absf(times[j] - edges[edge])
			if gap > radius + 1e-12:
				continue
			if gap < distance - 1e-12 or (absf(gap - distance) <= 1e-12 and times[j] < best.time):
				best = {"time": times[j], "edge": edge, "object": true}
				distance = gap
	return best
