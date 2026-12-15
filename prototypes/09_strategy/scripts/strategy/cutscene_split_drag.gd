# 分割した帯を別段で同時に再生する場合だけ、移動側に独立した再生用IDを割り当てる。
extends RefCounted


# 元のIDを土台として参照する帯は、分割片を通して参照が続く必要がある。
static func clip_bases(tracks: Array) -> Dictionary:
	var bases := {}
	for track: Dictionary in tracks:
		if track.has("clip_base"):
			bases[track.clip_base] = true
	return bases


# ドラッグ確定時だけ呼ぶ。元データを触らず、移動と同じ履歴で戻せる候補を作る。
static func prepare(shot: Dictionary, ids: Array, shift: float) -> Dictionary:
	if shift == 0.0:
		return shot
	var moving := {}
	for id: String in ids:
		moving[id] = true
	var groups := {}
	for track: Dictionary in shot.tracks:
		if moving.has(track.id) and track.has("split_group"):
			if not groups.has(track.split_group):
				groups[track.split_group] = []
			groups[track.split_group].append(track)
	if groups.is_empty():
		return shot
	var used := clip_bases(shot.tracks)
	for base: String in used:
		groups.erase(base)
	var separate := {}
	for other: Dictionary in shot.tracks:
		var group: String = other.get("split_group", other.id)
		used[other.id] = true
		used[group] = true
		if moving.has(other.id) or not groups.has(group) or separate.has(group):
			continue
		for member: Dictionary in groups[group]:
			# 境界同士が接するだけなら、移動量を足し戻す丸めで分けない。
			if shift > float(other.start) - float(member.end) and shift < float(other.end) - float(member.start):
				separate[group] = true
				break
	if separate.is_empty():
		return shot
	var result := shot.duplicate()
	result.tracks = shot.tracks.duplicate()
	var names := {}
	for i in shot.tracks.size():
		var track: Dictionary = shot.tracks[i]
		if not moving.has(track.id) or not separate.has(track.get("split_group", "")):
			continue
		var group: String = track.split_group
		if not names.has(group):
			var suffix := 1
			var key := "%s_overlap_%d" % [track.id, suffix]
			while used.has(key):
				suffix += 1
				key = "%s_overlap_%d" % [track.id, suffix]
			used[key] = true
			names[group] = key
		result.tracks[i] = track.duplicate()
		result.tracks[i].motion_origin_id = track.get("motion_origin_id", group)
		result.tracks[i].split_group = names[group]
	return result
