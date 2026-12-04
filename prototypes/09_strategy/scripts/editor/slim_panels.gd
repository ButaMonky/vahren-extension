# 高さモードの左右を個別に切り替える。設定やタブは一個だけ持ち、帯から開くときに一時移動する。
extends RefCounted

const Rail := preload("slim_rail.gd")
const STATES := ["normal", "slim", "hidden"]
const LABELS := ["ふつう", "細い帯", "隠す"]
const WIDTH := 40

var editor
var workbench:
	get: return editor._height_ui
var popup_side := ""
var _enabled := false
var _temporary_hide := false
var _states := {"left": "normal", "right": "slim"}
var _rails := {}
var _edges := {}
var _edge_columns:={}
var _grips:={}
var resize_side:=""
var drag_start:=0.0
var width_start:=0.0
var _normal := {}
var _overlay: Control
var _popup: PanelContainer
var _caption: Label
var _content: ScrollContainer
var _original_parent: Node
var _original_index := 0
var _moved: Control
var _dismiss_button := 0


func setup(wb) -> void:
	editor = wb.editor
	_states.left = wb.settings.left_panel
	_states.right = wb.settings.right_panel
	_normal = {"left": wb._left_panel, "right": editor._inspector}
	# ミニマップよりも手前に出す。開いていない部分は地図の入力をそのまま通す。
	_overlay = Control.new()
	_overlay.name = "PanelControls"
	_overlay.theme = editor._ui.theme
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	editor._ui.get_parent().add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		var bar := Rail.new()
		bar.name = "LeftSlimRail" if side == "left" else "RightSlimRail"
		bar.custom_minimum_size.x = WIDTH
		var parent: Container = _normal[side].get_parent()
		parent.add_child(bar)
		parent.move_child(bar, _normal[side].get_index())
		bar.setup(wb, side, self)
		_rails[side] = bar
		var edge := Button.new()
		edge.name = "LeftPanelEdge" if side == "left" else "RightPanelEdge"
		edge.focus_mode = Control.FOCUS_NONE
		edge.size = Vector2(26, 30)
		edge.pressed.connect(_cycle.bind(side))
		var column:=VBoxContainer.new()
		column.custom_minimum_size.x=24;column.size_flags_vertical=Control.SIZE_EXPAND_FILL
		parent.add_child(column)
		parent.move_child(column,_normal[side].get_index()+1 if side=="left" else bar.get_index())
		column.add_child(edge)
		var grip:=Control.new();grip.name="PanelWidthGrip"
		grip.size_flags_vertical=Control.SIZE_EXPAND_FILL;grip.mouse_default_cursor_shape=Control.CURSOR_HSIZE
		grip.tooltip_text = "ドラッグでパネルの幅を変える"
		if side == "right":
			grip.tooltip_text += "。ダブルクリックで元の幅に戻す。"
		column.add_child(grip)
		grip.gui_input.connect(_resize_input.bind(side,grip))
		grip.draw.connect(func():
			var x:=grip.size.x*.5;var y:=grip.size.y*.5
			grip.draw_line(Vector2(x,y-16),Vector2(x,y+16),Color.SLATE_GRAY,3))
		_edge_columns[side]=column;_grips[side]=grip
		_edges[side] = edge
	_build_popup()
	editor._map_space.item_rect_changed.connect(_place)
	editor._map_space.visibility_changed.connect(_place)
	_overlay.resized.connect(_place)
	_apply()


func _build_popup() -> void:
	_popup = PanelContainer.new()
	_popup.name = "PanelFlyout"
	_popup.add_theme_stylebox_override("panel", editor._panel_style(Color("#252a31")))
	_overlay.add_child(_popup)
	var stack := VBoxContainer.new()
	_popup.add_child(stack)
	var header := HBoxContainer.new()
	stack.add_child(header)
	_caption = Label.new()
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_caption)
	var pin := Button.new()
	pin.name = "PinPanel"
	pin.text = "◆ 固定する"
	pin.modulate = Color("#ffd680")
	pin.tooltip_text = "ふつうのパネルに戻して固定"
	pin.pressed.connect(_pin)
	header.add_child(pin)
	_content = ScrollContainer.new()
	_content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_content)
	_popup.hide()


func activate(on: bool) -> void:
	if _overlay == null: return
	if not on:
		close_popup()
		_temporary_hide = false
	_enabled = on
	_apply()


func state(side: String) -> String:
	return "hidden" if _temporary_hide else _states[side]


func rail(side: String) -> Control:
	return _rails.get(side)


func refresh_left() -> void:
	if _rails.has("left") and _rails.left.is_visible_in_tree(): _rails.left.refresh()
	if popup_side == "left": _caption.text = workbench._title.text


func set_state(side: String, value: String, persist := true) -> void:
	if not _states.has(side) or value not in STATES: return
	close_popup()
	_temporary_hide = false
	_states[side] = value
	if persist: workbench.settings.set_panel_state(side, value)
	_apply()


func _cycle(side: String) -> void:
	set_state(side, STATES[(STATES.find(state(side)) + 1) % STATES.size()])


func toggle_temporary() -> void:
	close_popup()
	_temporary_hide = not _temporary_hide
	_apply()


func add_menu(menu: PopupMenu, caption: String, side: String) -> void:
	var choices := PopupMenu.new()
	choices.name = "LeftPanelMenu" if side == "left" else "RightPanelMenu"
	menu.add_submenu_node_item(caption, choices)
	for label: String in LABELS: choices.add_radio_check_item(label)
	choices.about_to_popup.connect(func() -> void:
		for i in STATES.size(): choices.set_item_checked(i, STATES[i] == state(side)))
	choices.id_pressed.connect(func(i: int) -> void: set_state(side, STATES[i]))


func _apply() -> void:
	for side: String in ["left", "right"]:
		_normal[side].visible = not _enabled or state(side) == "normal"
		_rails[side].visible = _enabled and state(side) == "slim"
		_edge_columns[side].visible = _enabled and not _temporary_hide
		_grips[side].visible=state(side)=="normal"
		var toward_map := state(side) == "hidden"
		_edges[side].text = "›" if (side == "left") == toward_map else "‹"
		var next := (STATES.find(state(side)) + 1) % STATES.size()
		var name_ja := "左" if side == "left" else "右"
		_edges[side].tooltip_text = "%sのパネル：%s → %s" % [name_ja, LABELS[STATES.find(state(side))], LABELS[next]]
	refresh_left()
	_place()


# 現在の地図区画とパネルの内縁を基準にするので、1画面でも2画面でも同じ位置になる。
func _place() -> void:
	if _overlay == null or _popup == null: return
	_overlay.visible = _enabled and editor._map_space.is_visible_in_tree()
	if not _overlay.visible:
		close_popup()
		return
	var rect: Rect2 = editor._map_space.get_global_rect()
	if popup_side.is_empty(): return
	var width := minf(editor.INSPECTOR_W, rect.size.x)
	_popup.size = Vector2(width, minf(620, rect.size.y))
	_popup.global_position = Vector2(rect.position.x if popup_side == "left" else rect.end.x - _popup.size.x, rect.position.y)


func open_popup(side: String, tab := -1) -> void:
	if not _enabled or state(side) != "slim": return
	if side == "right" and tab >= 0: workbench.dock_tabs.current_tab = tab
	if popup_side != side:
		close_popup()
		popup_side = side
		_moved = workbench.options if side == "left" else workbench.resources
		_original_parent = _moved.get_parent()
		_original_index = _moved.get_index()
		_moved.reparent(_content, false)
	_caption.text = workbench._title.text if side == "left" else workbench.dock_tabs.get_tab_title(workbench.dock_tabs.current_tab)
	_popup.show()
	_place()


func close_popup() -> void:
	if popup_side.is_empty(): return
	_moved.reparent(_original_parent, false)
	_original_parent.move_child(_moved, _original_index)
	_popup.hide()
	popup_side = ""
	_moved = null
	_original_parent = null


func _pin() -> void:
	if not popup_side.is_empty(): set_state(popup_side, "normal")


# 地図を押して閉じたとき、その同じ押下が筆や選択の始点になることを防ぐ。
func consume_input(event: InputEvent) -> bool:
	if not _enabled: return false
	if event is InputEventMouseButton and not event.pressed and event.button_index == _dismiss_button:
		_dismiss_button = 0
		return true
	if popup_side.is_empty(): return false
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_popup()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		var hovered:Control=editor.get_viewport().gui_get_hovered_control()
		if hovered and (_popup==hovered or _popup.is_ancestor_of(hovered)):return false
		if _popup.get_global_rect().has_point(event.position): return false
		close_popup()
		if editor._map_space.get_global_rect().has_point(event.position):
			for edge: Button in _edges.values():
				if edge.is_visible_in_tree() and edge.get_global_rect().has_point(event.position): return false
			_dismiss_button = event.button_index
			return true
	return false

func _resize_input(event: InputEvent, side: String, grip: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		resize_side = side if event.pressed and (side != "right" or not event.double_click) else ""
		drag_start = event.global_position.x
		width_start = _normal[side].size.x
		if side == "right":
			if event.double_click:
				editor.set_inspector_width(editor.INSPECTOR_W)
			elif not event.pressed:
				editor.set_inspector_width(_normal[side].custom_minimum_size.x)
		grip.accept_event()
	elif event is InputEventMouseMotion and resize_side == side:
		var delta: float = event.global_position.x - drag_start
		if side == "right":
			editor.set_inspector_width(width_start - delta, false)
		else:
			_normal[side].custom_minimum_size.x = clampf(width_start + delta, 180, editor.get_viewport_rect().size.x * 0.45)
		grip.accept_event()
