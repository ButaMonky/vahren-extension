# 編集用の組は場面内だけで有効。分割後の素材の再生単位とは独立させる。
extends RefCounted


# 空欄や無効な値は、ほかの未所属の帯と結び付けない。
static func group_of(track: Dictionary) -> String:
	var value: Variant = track.get("band_group")
	return value if value is String and not value.strip_edges().is_empty() else ""


# 選択表示では鍵付きの帯を主選択にしない。編集の検査では組全体を扱う。
static func selectable(shot: Dictionary, ids: Dictionary, include_group := true) -> Dictionary:
	var result := (expand(shot, ids) if include_group else ids).duplicate()
	for track: Dictionary in shot.tracks:
		if track.get("locked", false):
			result.erase(track.id)
	return result


# 段単位の変更や伸縮で組を分断しない。
static func protected_group(shot: Dictionary, ids: Dictionary, deleting := false) -> bool:
	var all_ids := expand(shot, ids)
	for track: Dictionary in shot.tracks:
		if all_ids.has(track.id) and not group_of(track).is_empty():
			if track.get("locked", false) or (deleting and not ids.has(track.id)):
				return true
	return false


# 選択した帯に属する組だけを一度に展開する。
static func expand(shot: Dictionary, ids: Dictionary) -> Dictionary:
	var groups := {}
	for track: Dictionary in shot.tracks:
		if ids.has(track.id) and not group_of(track).is_empty():
			groups[track.band_group] = true
	if groups.is_empty():
		return ids
	var result := ids.duplicate()
	for track: Dictionary in shot.tracks:
		if groups.has(group_of(track)):
			result[track.id] = true
	return result


# 新規グループと複写先で重ならない名前を一括で用意する。
static func fresh(shot: Dictionary, count: int) -> Array[String]:
	var used := {}
	for track: Dictionary in shot.tracks:
		if not group_of(track).is_empty():
			used[track.band_group] = true
	var names: Array[String] = []
	var n := 1
	while names.size() < count:
		var name := "group_%d" % n
		if not used.has(name):
			names.append(name)
		n += 1
	return names


# 複写した組同士の区別を保ち、既存の組に加わらないようにする。
static func remap(shot: Dictionary, copies: Array[Dictionary]) -> void:
	var groups := {}
	for track: Dictionary in copies:
		if not group_of(track).is_empty():
			groups[track.band_group] = true
	if groups.is_empty():
		return
	var names := fresh(shot, groups.size())
	for key: String in groups:
		groups[key] = names.pop_back()
	for track: Dictionary in copies:
		if not group_of(track).is_empty():
			track.band_group = groups[track.band_group]
