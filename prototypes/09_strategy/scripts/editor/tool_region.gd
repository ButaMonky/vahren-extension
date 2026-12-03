# 四角（や円）を引いて作る道具のひな形。区域・効果範囲・配置区域がこれを使う。
# 左ドラッグで四角を引いて新しく作る。一覧で選んで、名前を変えたり消したりできる。
extends "res://scripts/editor/editor_tool.gd"

var selected := -1                # 一覧の中の番号
var _selected_name := ""           # 履歴から復元したときに別の区域を選ばない
var _start := Vector2i(-1, -1)
var _end := Vector2i(-1, -1)
var _list: VBoxContainer
var _name_edit: LineEdit
var _bounds: GridContainer
var _bound_fields: Array[SpinBox] = []
var _apply_bounds: Button
var _duplicate_button: Button
var circle := false               # true なら、押した所を中心に円を引く


func uses_brush() -> bool:
	return false


# ---- 子の道具が決めるもの ----
func items() -> Array:            # 編集する物の配列（地図のもの）
	return []


func item_label(_it) -> String:
	return ""


func make_item(_rect: Rect2i, _center: Vector2, _radius: float):
	return null


func item_name(it) -> String:
	return String(it.get("name", ""))


func set_item_name(it, n: String) -> void:
	it["name"] = n


# 物の四角（円なら囲む四角）
func item_rect(it) -> Rect2i:
	if it.has("rect"):
		return it["rect"]
	var c: Vector2 = it["center"]
	var r: float = it["radius"]
	return Rect2i(floori(c.x - r), floori(c.y - r), ceili(r * 2), ceili(r * 2))


func set_item_rect(it, rect: Rect2i) -> void:
	it["rect"] = rect


func add_item(it) -> int:
	items().append(it)
	return items().size() - 1


func remove_item(i: int) -> void:
	items().remove_at(i)


func default_name() -> String:
	return "区域"


# 新しく作った物に名前を付ける（戻り値を一覧に足す）
func name_new_item(it, n: String):
	set_item_name(it, n)
	return it


# 配置区域は形と設定を丸ごと複製する。名前キーで持つ区域は子の道具で作る。
func duplicate_named_item(it, n: String):
	return name_new_item(it.duplicate(true), n)


# 選んだ物の設定（効果・役割など）。子の道具が足す
func build_item_options(_box: VBoxContainer) -> void:
	pass


# ---- 共通 ----
func build_common(box: VBoxContainer, note: String) -> void:
	box.add_child(editor.make_note(note))
	build_item_options(box)
	box.add_child(editor.make_label("選んでいる物の名前"))
	_name_edit = LineEdit.new()
	_name_edit.text_submitted.connect(func(t: String) -> void: _rename(t))
	_name_edit.focus_exited.connect(func() -> void: _rename(_name_edit.text))
	box.add_child(_name_edit)
	_bounds = GridContainer.new()
	_bounds.columns = 2
	_bound_fields.clear()
	for caption: String in ["左端 X", "上端 Y", "幅", "高さ"]:
		_bounds.add_child(editor.make_label(caption))
		var field := SpinBox.new()
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bound_fields.append(field)
		_bounds.add_child(field)
	box.add_child(_bounds)
	_apply_bounds = editor._button("位置と大きさを適用", _edit_bounds)
	box.add_child(_apply_bounds)
	var header := HBoxContainer.new()
	var list_title: Label = editor.make_label("一覧")
	list_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(list_title)
	_duplicate_button = editor._button("複製", _duplicate_selected)
	_duplicate_button.name = "RegionDuplicate"
	_duplicate_button.tooltip_text = "選んだ区域の形と設定を、別の名前で複製します。"
	header.add_child(_duplicate_button)
	box.add_child(header)
	_list = VBoxContainer.new()
	box.add_child(_list)
	refresh()


static func _can_duplicate(item: Variant) -> bool:
	return item is String or (item is Dictionary and item.has("role"))


func _duplicate_selected() -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size() or not _can_duplicate(arr[selected]):
		return
	var source = arr[selected]
	var original_name := item_name(source)
	var names := arr.map(item_name)
	var copy_name: String = editor.unique_name(original_name + "のコピー", names)
	var before: Dictionary = editor._meta_state()
	var copy = duplicate_named_item(source, copy_name)
	selected = add_item(copy)
	_sync()
	refresh()
	editor.look_at_rect(item_rect(copy))
	editor.push_custom(title + "を複製",
		_restore_duplicate.bind(before, original_name), _restore_duplicate.bind(editor._meta_state(), copy_name))


# 通常の地図履歴と同じ復元を使い、UndoとRedoで選ぶ名前だけを一緒に戻す。
func _restore_duplicate(state: Dictionary, selection_name: String) -> void:
	_selected_name = selection_name
	editor._apply_record({"cells": {}, "objects_before": null, "meta_before": state}, true)
	if editor.tools[editor.tool_i] != self:
		selected = items().map(item_name).find(selection_name)


func _rename(t: String) -> void:
	var arr := items()
	var name := t.strip_edges()
	if selected < 0 or selected >= arr.size() or name.is_empty() or name == item_name(arr[selected]):
		return
	for i in arr.size():
		if i != selected and item_name(arr[i]) == name:
			_name_edit.text = item_name(arr[selected])
			editor._message("同じ名前がすでに使われています")
			return
	var item = arr[selected]
	editor.begin_meta_edit()
	set_item_name(item, name)
	editor.end_meta_edit()
	arr = items()
	for i in arr.size():
		if item_name(arr[i]) == name:
			selected = i
			break
	refresh()


func refresh() -> void:
	if not is_instance_valid(_list):
		return
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	var arr := items()
	if selected >= arr.size():
		selected = -1
	for i in arr.size():
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = ("▶ " if i == selected else "") + item_label(arr[i])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.pressed.connect(func() -> void:
			selected = i
			editor.look_at_rect(item_rect(arr[i]))
			_sync()
			refresh())
		row.add_child(b)
		var del := Button.new()
		del.text = "消す"
		del.pressed.connect(func() -> void:
			editor.begin_meta_edit()
			remove_item(i)
			editor.end_meta_edit()
			selected = -1
			refresh())
		row.add_child(del)
		_list.add_child(row)
	_selected_name = item_name(arr[selected]) if selected >= 0 else ""
	_name_edit.text = _selected_name
	_name_edit.editable = selected >= 0
	_duplicate_button.visible = selected >= 0 and _can_duplicate(arr[selected])
	_refresh_bounds(arr)


func changed() -> void:
	selected = -1
	if not _selected_name.is_empty():
		var arr := items()
		for i in arr.size():
			if item_name(arr[i]) == _selected_name:
				selected = i
				break
	_sync()
	refresh()


func _refresh_bounds(arr: Array) -> void:
	var has_selection := selected >= 0 and selected < arr.size()
	_bounds.visible = has_selection
	_apply_bounds.visible = has_selection
	if not has_selection:
		return
	var item = arr[selected]
	var is_circle: bool = item is Dictionary and item.get("shape", "") == "circle"
	var values: Array
	if is_circle:
		values = [item.center.x, item.center.y, item.radius, 0.0]
	else:
		var rect := item_rect(item)
		values = [rect.position.x, rect.position.y, rect.size.x, rect.size.y]
	var labels: Array = ["中心 X", "中心 Y", "半径", ""] if is_circle else ["左端 X", "上端 Y", "幅", "高さ"]
	var limit: int = maxi(editor.map.width, editor.map.height)
	for i in _bound_fields.size():
		var label := _bounds.get_child(i * 2) as Label
		var field := _bound_fields[i]
		label.text = labels[i]
		label.visible = not (is_circle and i == 3)
		field.visible = label.visible
		field.step = 0.5 if is_circle else 1.0
		field.min_value = 0 if i < 2 else (0.5 if is_circle else 1.0)
		field.max_value = limit
		field.allow_greater = true
		field.set_value_no_signal(values[i])


func _edit_bounds() -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size():
		return
	var item = arr[selected]
	if item is Dictionary and item.get("shape", "") == "circle":
		var center := Vector2(
			clampf(_bound_fields[0].value, 0.5, editor.map.width - 0.5),
			clampf(_bound_fields[1].value, 0.5, editor.map.height - 0.5))
		var radius := clampf(_bound_fields[2].value, 0.5, Vector2(editor.map.width, editor.map.height).length())
		if item.center != center or item.radius != radius:
			editor.begin_meta_edit()
			item.center = center
			item.radius = radius
			editor.map.refresh_zone_cells(item)
			editor.end_meta_edit()
		refresh()
		return
	set_selected_bounds(Rect2i(int(_bound_fields[0].value), int(_bound_fields[1].value),
		int(_bound_fields[2].value), int(_bound_fields[3].value)))


func set_selected_bounds(requested: Rect2i) -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size():
		return
	var item = arr[selected]
	if item is Dictionary and item.get("shape", "") == "circle":
		return
	var map_size := Vector2i(editor.map.width, editor.map.height)
	var position := requested.position.clamp(Vector2i.ZERO, map_size - Vector2i.ONE)
	var rect := Rect2i(position, requested.size.clamp(Vector2i.ONE, map_size - position))
	if rect != item_rect(item):
		editor.begin_meta_edit()
		set_item_rect(item, rect)
		if item is Dictionary and item.has("effect"):
			editor.map.refresh_zone_cells(item)
		editor.end_meta_edit()
	refresh()


# 選んだ物が変わったとき、設定の欄をその物に合わせる（子の道具が使う）
func _sync() -> void:
	pass


func begin_stroke(start: Vector2i) -> void:
	_start = start
	_end = start


func apply(cells: Array[Vector2i]) -> void:
	if not cells.is_empty():
		_end = cells[0]


func end_stroke() -> void:
	if _start.x < 0:
		return
	var a := Vector2i(mini(_start.x, _end.x), mini(_start.y, _end.y))
	var b := Vector2i(maxi(_start.x, _end.x), maxi(_start.y, _end.y))
	var rect := Rect2i(a, b - a + Vector2i.ONE)
	var center := Vector2(_start) + Vector2(0.5, 0.5)
	var radius := maxf(0.7, center.distance_to(Vector2(_end) + Vector2(0.5, 0.5)))
	var it = make_item(rect, center, radius)
	_start = Vector2i(-1, -1)
	if it == null:
		return
	var names: Array = []
	for o in items():
		names.append(item_name(o))
	it = name_new_item(it, editor.unique_name(default_name(), names))
	selected = add_item(it)
	editor.meta_changed()
	refresh()


func draw_preview(node: Node2D) -> void:
	draw_projected_preview(node, editor)


func draw_projected_preview(node: Node2D, surface) -> void:
	var outline := Color(1.0, 0.94, 0.6, 1.0)
	var fill := Color(1.0, 0.94, 0.6, 0.1)
	if _start.x < 0 or not editor._painting:
		var arr := items()
		if selected < 0 or selected >= arr.size():
			return
		var item = arr[selected]
		if item is Dictionary and item.get("shape", "") == "circle":
			editor.draw_ground_circle(node, item.center, item.radius, outline, fill, surface)
		else:
			editor.draw_ground_rect(node, item_rect(item), outline, fill, surface)
	elif circle:
		var center := Vector2(_start) + Vector2(0.5, 0.5)
		var radius := maxf(0.7, center.distance_to(Vector2(_end) + Vector2(0.5, 0.5)))
		editor.draw_ground_circle(node, center, radius, outline, fill, surface)
	else:
		var first := _start.min(_end)
		var last := _start.max(_end)
		editor.draw_ground_rect(node, Rect2i(first, last - first + Vector2i.ONE), outline, fill, surface)


func pick(c: Vector2i) -> void:
	var arr := items()
	selected = -1
	for i in range(arr.size() - 1, -1, -1):
		var item = arr[i]
		var inside := item_rect(item).has_point(c)
		if item is Dictionary and item.get("shape", "") == "circle":
			inside = editor.map.in_zone(item, Vector2(c) + Vector2(0.5, 0.5))
		if inside:
			selected = i
			break
	_sync()
	refresh()
