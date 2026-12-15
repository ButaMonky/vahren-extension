# 帯内の効果は並び順を持つ。独立した効果帯と設定定義を共用し、描画処理には渡さない。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const KEY := "attached_effects"


static func valid(items: Variant) -> bool:
	if not items is Array:
		return false
	for item: Variant in items:
		if not item is Dictionary or not item.get("enabled") is bool or not item.get("properties") is Dictionary:
			return false
		if item.get("kind") not in Filters.EFFECT_KINDS or not Filters.valid(item):
			return false
		var defaults := Filters.defaults(item.filter_name)
		if defaults.size() != item.properties.size():
			return false
		for key: String in defaults:
			var value: Variant = item.properties.get(key)
			var spec: Array = Filters.Fields.NUMBERS[key]
			if not (value is float or value is int) or not is_finite(value) or value < spec[1] or value > spec[2]:
				return false
			if spec[3] == 1.0 and value != roundf(value):
				return false
	return true


# 右クリック対象が未選択のことがある。開いた後に作品や対象が替わったメニューは無効。
static func append(board: Control, track: Dictionary, title: String, anchor: Variant = null, saved := {}) -> void:
	var index: int = board.shot.get("tracks", []).find_custom(func(t): return is_same(t, track))
	var kind := Filters.kind_for(title, true)
	if index < 0 or kind.is_empty() or not board._can_edit_target(track):
		return
	# ＋とEは末尾、効果見出しからはその直前。削除済みの見出しには追加しない。
	var at: int = track.get(KEY, []).size()
	if anchor != null:
		at = index_of(board, anchor)
		if at < 0 or not is_same(board._current(), track):
			return
	var before: Dictionary = board._edit_view()
	var item := {"kind": kind, "enabled": true}
	if saved.is_empty():
		preload("cutscene_effect_context.gd").initialize(item, title, valid)
	else:
		item = saved.duplicate(true)
	if not track.has(KEY):
		track[KEY] = []
	var items: Array = track[KEY]
	var folded: Dictionary = board._inspector.folded
	for i in range(items.size() - 1, at - 1, -1):
		if folded.get(group(i), false):
			folded[group(i + 1)] = true
		else:
			folded.erase(group(i + 1))
	items.insert(at, item)
	folded.erase("all")
	folded.erase(group(at))
	board.select_track(index)
	board._changed(title + "を追加", before)
	# 再構築した直後はスクロール上限がまだ前の高さのため、配置確定後に表示する。
	board.get_tree().process_frame.connect(_reveal.bind(board, item), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


static func _reveal(board: Control, item: Dictionary) -> void:
	if not is_instance_valid(board) or not board.is_inside_tree():
		return
	var id := group(index_of(board, item))
	if board._inspector.groups.has(id):
		board._inspector.contents.ensure_control_visible(board._inspector.groups[id].button)


static func group(index: int) -> String:
	return "attached_%d" % index


static func index_of(board: Control, item: Dictionary) -> int:
	var track: Dictionary = board._current()
	if not board._can_edit_target(track):
		return -1
	return track.get(KEY, []).find_custom(func(entry): return is_same(entry, item))


static func change(value: Variant, board: Control, item: Dictionary, prop: String) -> void:
	if index_of(board, item) < 0:
		return
	var target: Dictionary = item if prop == "enabled" else item.properties
	if target[prop] == value:
		return
	var before: Dictionary = board._edit_view()
	target[prop] = value
	board._changed(item.filter_name + "を変更", before)


# 削除・移動後も、それぞれの見出しの折りたたみ状態を保つ。
static func place(board: Control, item: Dictionary, destination: int) -> void:
	var index := index_of(board, item)
	if index < 0 or destination == index:
		return
	var track: Dictionary = board._current()
	var items: Array = track[KEY]
	if destination < -1 or destination >= items.size():
		return
	var before: Dictionary = board._edit_view()
	var states: Array[bool] = []
	for i in items.size():
		states.append(board._inspector.folded.get(group(i), false))
		board._inspector.folded.erase(group(i))
	var closed := states[index]
	states.remove_at(index)
	items.remove_at(index)
	if destination >= 0:
		items.insert(destination, item)
		states.insert(destination, closed)
	if items.is_empty():
		track.erase(KEY)
	for i in states.size():
		if states[i]:
			board._inspector.folded[group(i)] = true
	board._rebuild()
	board._changed(item.filter_name + ("を削除" if destination < 0 else "を移動"), before)
