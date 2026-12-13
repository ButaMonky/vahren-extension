# 共有境界と同じ側が揃ったグループを、押した端から順にたどる。
extends RefCounted

const Groups := preload("cutscene_band_groups.gd")
const Keys := preload("cutscene_key_tools.gd")


# 戻り値は帯番号ごとに変更する端（true が開始）。左右の端を混同しない。
static func connected(shot: Dictionary, track: Dictionary, left: bool, adjacent: bool) -> Dictionary:
	if not adjacent and Groups.group_of(track).is_empty():
		return {}
	var anchor := float(track.start if left else track.end)
	var at_layer := {}
	var at_group := {}
	var pending: Array[int] = []
	var sides := {}
	for i in shot.tracks.size():
		var member: Dictionary = shot.tracks[i]
		var start := absf(float(member.start) - anchor) <= Keys.TIME_EPSILON
		if not start and absf(float(member.end) - anchor) > Keys.TIME_EPSILON:
			continue
		sides[i] = start
		if member.id == track.id:
			pending.append(i)
		if adjacent and member.has("layer"):
			at_layer[Vector2i(int(member.layer), int(start))] = i
		var group := Groups.group_of(member)
		if not group.is_empty():
			var key := [group, start]
			if not at_group.has(key):
				at_group[key] = []
			at_group[key].append(i)
	var linked := {}
	while not pending.is_empty():
		var i: int = pending.pop_back()
		if linked.has(i):
			continue
		var member: Dictionary = shot.tracks[i]
		linked[i] = sides[i]
		var key := [Groups.group_of(member), sides[i]]
		if at_group.has(key):
			pending.append_array(at_group[key])
			at_group.erase(key)
		if adjacent and member.has("layer"):
			var opposite := Vector2i(int(member.layer), int(not sides[i]))
			if at_layer.has(opposite):
				pending.append(at_layer[opposite])
	if linked.size() == 1 and Groups.group_of(track).is_empty():
		return {}
	return linked
