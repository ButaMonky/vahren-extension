# 使用段と展開中の項目だけを保持する。段名ドラッグ中は開始時の表も参照する。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
var _entries: Dictionary[int, Dictionary] = {}
var _used_slots: Array[int] = []
var _prop_slots: Array[int] = []
var _prop_layers: Array[int] = []
var _count := 0


func add_layer(layer: int, members: Array[int], selected: int) -> int:
	var slot := layer - 1 + _prop_slots.size()
	_used_slots.append(slot)
	var lead := selected if selected in members else members[0]
	_entries[slot] = {"track": lead, "prop": "", "layer": layer, "members": members}
	return slot


func add_property(layer: int, index: int, prop: String) -> void:
	var slot := layer + _prop_slots.size()
	_prop_slots.append(slot)
	_prop_layers.append(layer)
	_entries[slot] = {"track": index, "prop": prop, "layer": layer, "members": [] as Array[int]}


func resize(count: int) -> void:
	_count = mini(count, Layers.LAYER_HARD_MAX + _prop_slots.size())


func size() -> int:
	return _count


func is_empty() -> bool:
	return _count == 0


func property_count() -> int:
	return _prop_slots.size()


func last_layer() -> int:
	return _count - _prop_slots.size()


func layer_slot(layer: int) -> int:
	if layer < 1 or layer > last_layer():
		return -1
	return layer - 1 + _prop_layers.bsearch(layer)


func at(slot: int) -> Dictionary:
	if _entries.has(slot):
		return _entries[slot]
	if slot < 0 or slot >= _count:
		return {}
	var layer := slot + 1 - _prop_slots.bsearch(slot)
	return {"track": -1, "prop": "", "layer": layer, "members": [] as Array[int]}


func back() -> Dictionary:
	return at(_count - 1)


func occupied() -> Array[Dictionary]:
	return _entries.values()


# 矩形選択で空段を走査しない。終端は範囲に含めない。
func used_slots(first: int, end: int) -> Array[int]:
	return _used_slots.slice(_used_slots.bsearch(first), _used_slots.bsearch(end))
