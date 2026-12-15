# 単独の帯の移動。全体が収まる空きのうち最も近い位置を使う。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
const EPS := 1e-9


static func nearest_shift(shot: Dictionary, track: Dictionary, layer: int, requested: float) -> float:
	var first := float(track.start)
	var last := float(track.end)
	var wanted := maxf(-first, requested)
	var fixed: Array[Dictionary] = []
	var explicit := Layers.layered(shot)
	var group: String = track.get("split_group", track.id)
	var linked := preload("cutscene_split_drag.gd").clip_bases(shot.tracks).has(group) if track.has("split_group") else false
	var blocked := false
	for i in shot.tracks.size():
		var other: Dictionary = shot.tracks[i]
		var at: int = Layers.layer_of(other) if explicit else i + 1
		# 土台の参照を共有する分割片だけは別段でも重ねない。
		if other.id == track.id or (at != layer and not (linked and other.get("split_group", other.id) == group)):
			continue
		fixed.append(other)
		if other.start < last + wanted - EPS and other.end > first + wanted + EPS:
			blocked = true
	if not blocked:
		return wanted
	# 帯の配列は時刻順とは限らない。短すぎる隙間は飛ばして両側を比較する。
	fixed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.start < b.start)
	var previous := -INF
	var left := -first
	for other in fixed:
		var right := float(other.start) - last
		if right >= left - EPS:
			if wanted < left:
				break
			previous = maxf(left, right)
		left = maxf(left, float(other.end) - first)
	# 同距離では後ろへ。先頭に収まらない場合も後ろを選ぶ。
	return previous if wanted - previous < left - wanted - EPS else left
