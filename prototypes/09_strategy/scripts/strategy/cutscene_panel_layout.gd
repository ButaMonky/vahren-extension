# AviUtl2 の左右列と、その間の上・中央・下の各エリアに編集パネルを配置する。
extends MarginContainer

const AREAS := ["左側エリア", "右側エリア", "上側エリア", "下側エリア", "中央エリア"]
const ORDER := ["先頭に移動", "上に移動", "下に移動", "最後に移動"]
const TITLES := {"preview": "プレビュー編集", "inspector": "オブジェクト設定", "timeline": "レイヤー編集"}
const CREATE_GROUP := 100
const LEAVE_GROUP := 101
var _groups: Array[Dictionary] = []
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
			panel.show()
		if not _panels.values().has(_frame):
			_frame.free()
	var columns: Array[Control] = []
	var middle: Array[Control] = []
	for area: int in [0, 2, 4, 3, 1]:
		if area == 1 and not middle.is_empty():
			columns.append(_combine(middle, true, "StoryTimelineSplit"))
		var members: Array[Control] = []
		for id: String in _slots(area):
			var tabs := _group_of(id)
			members.append(_panels[id] if tabs.is_empty() else _tab_frame(tabs))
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
		var layout_key := str(divider.name) + str(_areas) + str(_groups.map(func(g: Dictionary): return g.tabs))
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
	var slots := _slots(area)
	var first := _slot_control(slots[index])
	var second := _slot_control(slots[index + 1])
	var axis := 1 if vertical else 0
	var mouse: float = (get_canvas_transform().affine_inverse() * event.global_position)[axis]
	if mouse < first.get_global_rect().position[axis] or mouse > second.get_global_rect().end[axis]:
		reorder_panel.call_deferred(slots[index], index + 1)


# タブの場合は非表示の子ではなく枠の端を測る。
func _slot_control(id: String) -> Control:
	return _panels[id] if _group_of(id).is_empty() else _panels[id].get_parent()


# 右クリックで指定されたエリアに移す。
func move_panel(id: String, area: int) -> void:
	var old := _area_of(id)
	if old < 0 or area < 0 or area >= _areas.size() or area == old:
		return
	_leave(id)
	_areas[old].erase(id)
	_areas[area].append(id)
	_arrange()


# 他のエリアを変えずに同じ列・行の中だけを並べ替える。
func reorder_panel(id: String, index: int) -> void:
	var area := _area_of(id)
	if area < 0:
		return
	var slots := _slots(area)
	var group := _group_of(id)
	var slot: String = id if group.is_empty() else group.tabs[0]
	if index < 0 or index >= slots.size() or slots[index] == slot:
		return
	slots.erase(slot)
	slots.insert(index, slot)
	# 加入順はタブの順番にのみ使い、分離時の並びは移動前の相対順を保つ。
	var previous: Array = _areas[area]
	_areas[area] = []
	for member in slots:
		var tabs := _group_of(member)
		for old_id: String in previous:
			if old_id == member or (not tabs.is_empty() and old_id in tabs.tabs):
				_areas[area].append(old_id)
	_arrange()


# 各パネルのメニューに配置を追加する。
func append_menu(menu: PopupMenu, id: String) -> void:
	var placement := PopupMenu.new()
	_fill_placement(placement, id)
	if menu.item_count > 0:
		menu.add_separator()
	menu.add_submenu_node_item("ウィンドウ配置", placement)


# タブとパネルで同じ配置操作を使う。
func _fill_placement(placement: PopupMenu, id: String) -> void:
	var area := _area_of(id)
	placement.name = &"StoryWindowPlacement"
	for i in AREAS.size():
		placement.add_check_item(AREAS[i], i)
		placement.set_item_checked(i, area == i)
	placement.id_pressed.connect(_placement_action.bind(id), CONNECT_DEFERRED)
	var order := PopupMenu.new()
	var slots := _slots(area)
	var group := _group_of(id)
	var current := slots.find(id if group.is_empty() else group.tabs[0])
	var last := slots.size() - 1
	var targets := [0, current - 1, current + 1, last]
	for i in ORDER.size():
		order.add_item(ORDER[i], i)
		order.set_item_disabled(i, current == (0 if i < 2 else last))
	order.id_pressed.connect(func(i: int): reorder_panel.call_deferred(id, targets[i]))
	placement.add_separator()
	placement.add_submenu_node_item("ウィンドウの移動", order)
	_group_menu(placement, id)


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
	_show_popup(menu)


# パネル配置のメニューをポインター位置に開く。
func _show_popup(menu: PopupMenu) -> void:
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.position = Vector2i(get_screen_position() + get_local_mouse_position())
	menu.popup()
	get_viewport().set_input_as_handled()


# 一つのグループは表示枠を一つ使う。解除後の順番はエリア側に残す。
func _group_of(id: String) -> Dictionary:
	for group in _groups:
		if id in group.tabs:
			return group
	return {}


# 同じグループの複数のタブを移動メニューに重複して数えない。
func _slots(area: int) -> Array[String]:
	var ids: Array[String] = []
	for id: String in _areas[area]:
		var group := _group_of(id)
		if group.is_empty() or group.tabs[0] == id:
			ids.append(id)
	return ids


# 追加前の所属を外し、残っているタブの選択を保つ。
func _leave(id: String) -> void:
	var group := _group_of(id)
	if group.is_empty():
		return
	group.tabs.erase(id)
	if group.tabs.is_empty():
		_groups.erase(group)
	elif group.active == id:
		group.active = group.tabs[0]


# 同一エリアの既存グループに追加する。新規の場合は単独のタブから始める。
func _join(id: String, group: Dictionary) -> void:
	if not group.is_empty() and (_area_of(id) != _area_of(group.tabs[0]) or id in group.tabs):
		return
	_leave(id)
	if group.is_empty():
		group = {"tabs": [], "active": id}
		_groups.append(group)
	group.tabs.append(id)
	group.active = id
	_arrange()


# グループの最後の一枚でも、明示的に解除するまではタブを表示する。
func _ungroup(id: String) -> void:
	_leave(id)
	_arrange()


# 選択中のタブだけに描画と入力の領域を割り当てる。
func _activate(id: String, group: Dictionary, bar: HBoxContainer) -> void:
	group.active = id
	for i in group.tabs.size():
		var member: String = group.tabs[i]
		_panels[member].visible = member == id
		var tab: Button = bar.get_child(i)
		tab.set_pressed_no_signal(member == id)


# タブ上では「ウィンドウ配置」の中身を直接開き、選択は変更しない。
func _tab_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var menu := PopupMenu.new()
		_fill_placement(menu, id)
		_show_popup(menu)


# 幅を等分し、短い枠では省略した正式名をツールチップにも表示する。
func _tab_frame(group: Dictionary) -> VBoxContainer:
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 0)
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	frame.add_child(bar)
	for id: String in group.tabs:
		var tab := Button.new()
		tab.name = "StoryTab_" + id
		tab.text = TITLES[id]
		tab.tooltip_text = tab.text
		tab.clip_text = true
		tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tab.custom_minimum_size.y = 24
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", 13)
		tab.add_theme_color_override("font_color", Color("#999999"))
		tab.add_theme_color_override("font_pressed_color", Color.WHITE)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("#373737") if state == "normal" else Color("#494949")
			style.border_color = Color("#606060")
			style.set_border_width_all(1)
			tab.add_theme_stylebox_override(state, style)
		tab.pressed.connect(_activate.bind(id, group, bar))
		tab.gui_input.connect(_tab_input.bind(id))
		bar.add_child(tab)
		var panel: Control = _panels[id]
		panel.size_flags_stretch_ratio = 1.0
		frame.add_child(panel)
	_activate(group.active, group, bar)
	return frame


# グループへの追加先には同じエリアのグループだけを表示する。
func _group_menu(menu: PopupMenu, id: String) -> void:
	var local: Array[Dictionary] = []
	for group in _groups:
		if _area_of(group.tabs[0]) == _area_of(id):
			local.append(group)
	menu.add_separator()
	if not local.is_empty():
		var choices := PopupMenu.new()
		for i in local.size():
			var labels: Array[String] = []
			for member: String in local[i].tabs:
				labels.append(TITLES[member])
			choices.add_check_item("[" + ",".join(labels) + "]", i)
			choices.set_item_checked(i, id in local[i].tabs)
		choices.id_pressed.connect(func(i: int): _join.call_deferred(id, local[i]))
		menu.add_submenu_node_item("ウィンドウのグループに追加", choices)
	menu.add_item("ウィンドウのグループを作成", CREATE_GROUP)
	menu.add_item("ウィンドウのグループから外す", LEAVE_GROUP)
	menu.set_item_disabled(menu.item_count - 1, _group_of(id).is_empty())


# メニューが閉じてから分割枠を組み直す。
func _placement_action(action: int, id: String) -> void:
	match action:
		CREATE_GROUP: _join(id, {})
		LEAVE_GROUP: _ungroup(id)
		_: move_panel(id, action)
