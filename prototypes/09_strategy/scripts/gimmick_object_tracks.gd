# 台本の指定時刻に、名前付きの物か区域内の同種の物を差し替える。
extends RefCounted

const Transitions := preload("object_transitions.gd")


static func apply(map, track: Dictionary) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var replacement := String(track.get("to", ""))
	if replacement.is_empty() or not map.object_defs.has(replacement):
		return changed
	var objects: Array = []
	var name := String(track.get("object", ""))
	if not name.is_empty():
		var instance: Dictionary = map.object_by_event_name(name)
		if not instance.is_empty():
			objects.append(instance)
	else:
		var area: Rect2i = map.areas.get(String(track.get("area", "")), Rect2i())
		if not area.has_area():
			return changed
		for instance: Dictionary in map.objects:
			if area.has_point(Vector2i(instance.x, instance.y)):
				objects.append(instance)
	var material := String(track.get("from", ""))
	var kind := _battle_kind(map.object_defs[replacement])
	var seen := {}
	for instance: Dictionary in objects:
		if instance.id == replacement or (not material.is_empty() and instance.id != material):
			continue
		# 戦闘開始時に作った建物・景観の体力枠はそのまま使う。
		if _battle_kind(instance.def) != kind:
			continue
		var cells: Array[Vector2i] = map.object_cells(instance)
		Transitions.replace(map, instance, replacement)
		cells.append_array(map.object_cells(instance))
		for cell in cells:
			if map.in_bounds(cell) and not seen.has(cell):
				seen[cell] = true
				changed.append(cell)
	if not changed.is_empty():
		map.rebuild_objects()
	return changed


static func _battle_kind(def: Dictionary) -> int:
	if not def.has("hp"):
		return 0
	return 1 if def.get("scenery", false) else 2
