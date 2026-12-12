# AviUtl2 の左右列と、その間の上・中央・下の各エリアに編集パネルを配置する。
extends MarginContainer

const AREAS := ["左側エリア", "右側エリア", "上側エリア", "下側エリア", "中央エリア"]
const ORDER := ["先頭に移動", "上に移動", "下に移動", "最後に移動"]
var _areas: Array = [[], ["inspector"], ["preview"], ["timeline"], []]
var _panels: Dictionary
var _frame: Control
var _offsets := {}


# 編集内容を持つ各パネルは移動時も同じものを使う。
func mount(preview: Control, inspector: Control, timeline: Control) -> void:
	_panels = {"preview": preview, "inspector": inspector, "timeline": timeline}
	for id: String in _panels:
		var panel: Control = _panels[id]
		panel.name = "StoryPanel" + id.capitalize()
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		panel.size_flags_vertical = SIZE_EXPAND_FILL
	_arrange()


# 配置メニューのチェックと並べ替えに使う所属先を返す。
func _area_of(id: String) -> int:
	for i in _areas.size():
		if id in _areas[i]:
			return i
	return -1


# 同じ配置に戻したときは境界を前回の位置に戻す。
func _remember(node: Control) -> void:
	if node is SplitContainer:
		_offsets[node.get_meta("layout_key")] = node.split_offset
		for child: Node in node.get_children():
			if child is SplitContainer:
				_remember(child)


# 左右の列が全高を使い、中央の行は空のエリアを詰めて配置する。
func _arrange() -> void:
	if _frame:
		_remember(_frame)
		for panel: Control in _panels.values():
			panel.get_parent().remove_child(panel)
		if _frame is SplitContainer:
			_frame.free()
	var columns: Array[Control] = []
	var middle: Array[Control] = []
	for area: int in [0, 2, 4, 3, 1]:
		if area == 1 and not middle.is_empty():
			columns.append(_combine(middle, true, "StoryTimelineSplit"))
		var members: Array[Control] = []
		for id: String in _areas[area]:
			members.append(_panels[id])
		if members.is_empty():
			continue
		var group := _combine(members, area in [0, 1], "StoryArea%d" % area, area)
		if area in [0, 1]:
			columns.append(group)
		else:
			middle.append(group)
	_frame = _combine(columns, false, "StoryColumnSplit")
	add_child(_frame)


# 分割位置をパネル順ごとに記憶するため、同じ向きの境界にも別の名前を付ける。
func _combine(parts: Array[Control], vertical: bool, title: String, area := -1) -> Control:
	var tail: Control = parts.back()
	for i in range(parts.size() - 2, -1, -1):
		var divider: SplitContainer = VSplitContainer.new() if vertical else HSplitContainer.new()
		divider.name = title if i == 0 else title + str(i)
		divider.size_flags_horizontal = SIZE_EXPAND_FILL
		divider.size_flags_vertical = SIZE_EXPAND_FILL
		divider.add_theme_constant_override("separation", 5)
		divider.add_theme_constant_override("autohide", 0)
		divider.add_child(parts[i])
		divider.add_child(tail)
		var ratio := float(parts.size() - i - 1)
		if title == "StoryColumnSplit" and parts.size() == 2:
			ratio = 0.25 if _areas[0].is_empty() else 4.0
		elif title == "StoryTimelineSplit" and parts.size() == 2 and not _areas[3].is_empty():
			ratio = 0.4
		parts[i].size_flags_stretch_ratio = 1.0
		tail.size_flags_stretch_ratio = ratio
		var layout_key := str(divider.name) + str(_areas)
		divider.set_meta("layout_key", layout_key)
		divider.split_offset = _offsets.get(layout_key, 0)
		var handle: Control = divider.get_drag_area_controls()[0]
		handle.mouse_default_cursor_shape = CURSOR_VSIZE if vertical else CURSOR_HSIZE
		if area >= 0:
			handle.gui_input.connect(_check_swap.bind(area, i, vertical))
		tail = divider
	return tail


# 同一エリア内の境界を隣の枠の外まで引き切ったときに限り入れ替える。
func _check_swap(event: InputEvent, area: int, index: int, vertical: bool) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or event.pressed:
		return
	var first: Control = _panels[_areas[area][index]]
	var second: Control = _panels[_areas[area][index + 1]]
	var axis := 1 if vertical else 0
	var mouse: float = (get_canvas_transform().affine_inverse() * event.global_position)[axis]
	if mouse < first.get_global_rect().position[axis] or mouse > second.get_global_rect().end[axis]:
		reorder_panel.call_deferred(_areas[area][index], index + 1)


# 右クリックで指定されたエリアに移す。
func move_panel(id: String, area: int) -> void:
	var old := _area_of(id)
	if old < 0 or area < 0 or area >= _areas.size() or area == old:
		return
	_areas[old].erase(id)
	_areas[area].append(id)
	_arrange()


# 他のエリアを変えずに同じ列・行の中だけを並べ替える。
func reorder_panel(id: String, index: int) -> void:
	var area := _area_of(id)
	if area < 0 or index < 0 or index >= _areas[area].size() or _areas[area][index] == id:
		return
	_areas[area].erase(id)
	_areas[area].insert(index, id)
	_arrange()


# 各パネルのメニューに現在地とその場で使える移動操作を付ける。
func append_menu(menu: PopupMenu, id: String) -> void:
	var area := _area_of(id)
	var placement := PopupMenu.new()
	placement.name = &"StoryWindowPlacement"
	for i in AREAS.size():
		placement.add_check_item(AREAS[i], i)
		placement.set_item_checked(i, area == i)
	placement.id_pressed.connect(func(target: int): move_panel.call_deferred(id, target))
	var order := PopupMenu.new()
	var current: int = _areas[area].find(id)
	var last: int = _areas[area].size() - 1
	var targets := [0, current - 1, current + 1, last]
	for i in ORDER.size():
		order.add_item(ORDER[i], i)
		order.set_item_disabled(i, current == (0 if i < 2 else last))
	order.id_pressed.connect(func(i: int): reorder_panel.call_deferred(id, targets[i]))
	placement.add_separator()
	placement.add_submenu_node_item("ウィンドウの移動", order)
	if menu.item_count > 0:
		menu.add_separator()
	menu.add_submenu_node_item("ウィンドウ配置", placement)


# 数値の直接入力や本文の右クリックは各入力欄の編集メニューに譲る。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if not hovered or hovered is LineEdit or hovered is TextEdit:
		return
	if hovered.name == &"StoryTimelineCanvas":
		return
	for id: String in _panels:
		var panel: Control = _panels[id]
		if hovered != panel and not panel.is_ancestor_of(hovered):
			continue
		open_menu(id)
		return


# 編集用の右クリック操作がない場所にも配置への入口を用意する。
func open_menu(id: String) -> void:
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	append_menu(menu, id)
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.position = Vector2i(get_screen_position() + get_local_mouse_position())
	menu.popup()
	get_viewport().set_input_as_handled()
