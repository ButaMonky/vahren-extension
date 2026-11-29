# 細い帯から通常の道具箱・高さの入力・右のタブを操作する。
extends VBoxContainer

const Catalog := preload("height_workbench_catalog.gd")
const TAB_IDS := ["Layers", "Channels", "Paths", "History"]
const TAB_PATHS := [
	"M3 8 12 3 21 8 12 13Z M3 12l9 5 9-5 M3 16l9 5 9-5",
	"M3 6h18 M3 12h18 M3 18h18 M8 4v4 M16 10v4 M10 16v4",
	"M4 18C10 18 9 6 20 6 M2 16h4v4H2Z M18 4h4v4h-4Z",
	"M3 6v5h5 M3 11a9 9 0 1 1 2 7 M12 7v6l4 2",
]

var workbench
var panels
var rail_side: String
var _column: VBoxContainer
var _buttons: Array[Button] = []
var _swatches: Array[Button] = []
var _terrain_chip: Button


func setup(owner_ui, side: String, manager) -> void:
	workbench = owner_ui
	rail_side = side
	panels = manager
	add_theme_constant_override("separation", 2)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	if side == "left":
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.follow_focus = true
		add_child(scroll)
		_column = VBoxContainer.new()
		_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_column.add_theme_constant_override("separation", 1)
		scroll.add_child(_column)
		_build_tools()
		workbench.tool_groups_changed.connect(_build_tools)
		add_child(HSeparator.new())
		_make_swatches()
	else:
		_build_tabs()
		workbench.dock_tabs.tab_changed.connect(func(_index: int) -> void: refresh())
	visibility_changed.connect(refresh)
	refresh()


func _button(parent: Container, id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.custom_minimum_size = Vector2(28, 30)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 23)
	button.toggle_mode = true
	parent.add_child(button)
	return button


func _build_tools() -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_buttons.clear()
	for index in workbench._groups.size():
		var members: Array = workbench._groups[index]
		var button := _button(_column, "SlimTool_" + str(members[0]))
		_buttons.append(button)
		button.pressed.connect(_select.bind(index, button))
		if members.size() <= 1:
			continue
		var choices := PopupMenu.new()
		choices.name = "Choices"
		button.add_child(choices)
		for id: String in members:
			choices.add_icon_item(workbench._icon(id, 16), Catalog.NAMES[id])
		choices.id_pressed.connect(_select_member.bind(index))
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = 0.5
		button.add_child(timer)
		button.button_down.connect(func() -> void:
			button.set_meta("held", false)
			timer.start())
		button.button_up.connect(timer.stop)
		timer.timeout.connect(func() -> void:
			button.set_meta("held", true)
			workbench._open_group(button, choices))
		button.gui_input.connect(workbench._group_input.bind(button, choices))
		button.draw.connect(func() -> void:
			var p := button.size - Vector2(4, 4)
			button.draw_colored_polygon(PackedVector2Array([p, p - Vector2(5, 0), p - Vector2(0, 5)]), workbench.ACCENT))
	refresh()


func _select(index: int, button: Button) -> void:
	if button.get_meta("held", false):
		refresh()
		return
	workbench.select_tool(workbench._current[index])
	panels.open_popup("left")


func _select_member(item: int, group: int) -> void:
	workbench._group_choice(item, group)
	panels.open_popup("left")


func _make_swatches() -> void:
	_terrain_chip=_button(self,"SlimTerrainPalette")
	_terrain_chip.toggle_mode=false
	_terrain_chip.pressed.connect(panels.set_state.bind("left","normal"))
	for i in 2:
		var button := _button(self, ["SlimForegroundHeight", "SlimBackgroundHeight"][i])
		button.toggle_mode = false
		button.add_theme_font_size_override("font_size", 11)
		button.pressed.connect(workbench._swatches._edit.bind(i == 1))
		_swatches.append(button)


func _build_tabs() -> void:
	for i in TAB_IDS.size():
		var button := _button(self, "Slim" + str(TAB_IDS[i]))
		var image := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><path d="%s" fill="none" stroke="#dfebe8" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>' % TAB_PATHS[i]
		image.load_svg_from_string(svg)
		button.icon = ImageTexture.create_from_image(image)
		button.tooltip_text = workbench.dock_tabs.get_tab_title(i)
		button.pressed.connect(_open_tab.bind(i))
		_buttons.append(button)


func _open_tab(index: int) -> void:
	panels.open_popup("right", index)
	refresh()


# 色と文言は通常の四角をそのまま参照し、別の設定値を持たない。
func refresh() -> void:
	if workbench == null:
		return
	if rail_side == "right":
		for i in _buttons.size():
			_buttons[i].set_pressed_no_signal(workbench.dock_tabs.current_tab == i)
		return
	for i in mini(_buttons.size(), workbench._tools.size()):
		var source: Button = workbench._tools[i]
		var button := _buttons[i]
		button.icon = source.icon
		button.tooltip_text = source.tooltip_text
		button.set_pressed_no_signal(source.button_pressed)
	var terrain:bool=workbench.editor.mode=="terrain"
	if is_instance_valid(_terrain_chip):
		_terrain_chip.visible=terrain
		if terrain:
			var id:String=workbench.palette.selected
			_terrain_chip.text="＋" if id.is_empty() else ""
			_terrain_chip.icon=null if id.is_empty() else workbench.palette_view.tile_texture(id)
			_terrain_chip.tooltip_text="地形パレットを開く"
	for i in _swatches.size():
		_swatches[i].visible=not terrain
		if terrain:continue
		var source: Button = workbench._swatches._buttons[i]
		var button := _swatches[i]
		button.text = source.text
		button.tooltip_text = source.tooltip_text
		for style in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(style, source.get_theme_stylebox(style))
		for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color, source.get_theme_color(color))
