# 高さモードの画面試作。道具を選んで設定と見本を比較する。
# 既存の高さ編集は元の道具に渡し、これから作る操作は地図に書き込まない。
extends RefCounted

const Catalog := preload("height_workbench_catalog.gd")
const ACCENT := Color("#8edcc9")
const ICON_DIR := "res://assets/editor_icons/proposals/"
var editor
var selected_id := "brush"
var menu_bar: HBoxContainer
var grid: GridContainer
var options: VBoxContainer
var resources: VBoxContainer
var display_picker: OptionButton
var _left: VBoxContainer
var _preview: VBoxContainer
var _old_scroll: ScrollContainer
var _left_panel: PanelContainer
var _tab_back: Node2D
var _tools: Array[Button] = []
var _current: Array[String] = []
var _title: Label
var _brush_choice := 0
var _brush_buttons: Array[Button] = []


# 普段のモードと試作のモードで、同じ編集道具と同じ折りたたみ設定を使う。
func setup(ed, layout: VBoxContainer) -> void:
	editor = ed
	menu_bar = HBoxContainer.new()
	grid = GridContainer.new()
	options = VBoxContainer.new()
	resources = VBoxContainer.new()
	display_picker = OptionButton.new()
	_left = VBoxContainer.new()
	_preview = VBoxContainer.new()
	_left_panel = editor._tool_strip.get_parent()
	_old_scroll = editor._options.get_parent()
	menu_bar.name = "HeightMenuBar"
	layout.add_child(menu_bar)
	layout.move_child(menu_bar, 1)
	_add_band_background(menu_bar)
	_tab_back = _add_band_background(editor._map_tabs)
	for category: String in Catalog.MENUS:
		var menu := MenuButton.new()
		menu.text = category
		menu.switch_on_hover = true
		menu_bar.add_child(menu)
		_build_menu(menu.get_popup(), category)
		menu.get_popup().id_pressed.connect(_menu_choice.bind(category))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_bar.add_child(gap)
	menu_bar.add_child(editor.make_label("真上の表示"))
	display_picker.name = "HeightDisplay"
	for label: String in Catalog.VIEWS: display_picker.add_item(label)
	display_picker.item_selected.connect(_choose_view)
	menu_bar.add_child(display_picker)
	_left_panel.add_child(_left)
	_left.add_theme_constant_override("separation", 6)
	_left.add_child(_heading("道具箱"))
	grid.name = "HeightToolGrid"
	grid.columns = 5
	_left.add_child(grid)
	_make_groups()
	_left.add_child(HSeparator.new())
	_title = _heading("道具の設定")
	_left.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(scroll)
	options.name = "HeightOptions"
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	options.add_child(_preview)
	resources.name = "HeightResources"
	editor._inspector.add_child(resources)
	_build_resources()
	activate(false)


# 試作を出すモードだけ、詳細の折りたたみを左の設定欄へ移す。
func activate(on: bool) -> void:
	_tab_back.visible = on
	menu_bar.visible = on
	_left.visible = on
	resources.visible = on
	_old_scroll.visible = not on
	editor._tool_strip.visible = not on
	_left_panel.custom_minimum_size.x = 368 if on else editor.TOOL_STRIP_W
	var target: Control = options if on else _old_scroll
	if editor._options.get_parent() != target:
		editor._options.reparent(target, false)
	if not on:
		editor._options.show()
		editor._quick_bar.get_parent().show()


# 明るい地図の上でもメニューと地図タブの文字が読めるよう、帯の背面だけを塗る。
func _add_band_background(strip: Control) -> Node2D:
	var background := Node2D.new()
	background.show_behind_parent = true
	strip.add_child(background, false, Node.INTERNAL_MODE_BACK)
	background.draw.connect(func() -> void:
		background.draw_rect(Rect2(Vector2.ZERO, strip.size), Color("#202329")))
	strip.resized.connect(background.queue_redraw)
	return background


# スクロール中でも道具や材料のまとまりを識別できる見出し。
func _heading(caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", ACCENT)
	return label


# 仕様書どおりの順序。長い道具一覧は道具箱と同じ仲間ごとに区切る。
func _build_menu(popup: PopupMenu, category: String) -> void:
	if category == "ツール":
		for members: Array in Catalog.GROUPS:
			for id: String in members:
				popup.add_item(Catalog.NAMES[id])
				popup.set_item_metadata(popup.item_count - 1, id)
		return
	for caption: String in Catalog.MENUS[category]:
		if category == "表示" and caption == "等高線": popup.add_separator("重ねて表示")
		popup.add_item(caption)
		if category == "地図" and caption == "新規作成":
			popup.set_item_tooltip(popup.item_count - 1, "テンプレート、大きさ、基準の高さ、初めの地形「未設定」を選ぶ予定です。")


# 試作の項目に地図の保存・消去等を結び付けず、今使える操作だけを振り分ける。
func _menu_choice(item: int, category: String) -> void:
	var menu := menu_bar.get_child(Catalog.MENUS.keys().find(category)) as MenuButton
	var popup := menu.get_popup()
	var index := popup.get_item_index(item)
	var caption := popup.get_item_text(index)
	if category == "ツール":
		select_tool(popup.get_item_metadata(index))
	elif category == "選択" and caption == "色域の選択":
		select_tool("by_color")
	elif category == "編集" and caption in ["元に戻す", "やり直し"]:
		if caption == "元に戻す": editor.undo()
		else: editor.redo()
	elif category == "表示" and caption in Catalog.VIEWS:
		_choose_view(Catalog.VIEWS.find(caption))
	elif category == "表示" and caption == "マス目":
		editor.view.set_grid(not editor.view.show_grid)
	elif category == "表示" and caption == "等高線":
		editor.display.flags ^= editor.display.FLAG_CONTOUR
		editor.display.clear()
	else:
		_unavailable(caption)


# ダミーの操作は下の帯に対象と予定を知らせる。
func _unavailable(caption: String) -> void:
	editor._message(caption + "　まだ作っていません（TASK-055 以降で作る予定）")


# どちらの表示選択からでも同じ描画と選択状態にする。
func _choose_view(index: int) -> void:
	display_picker.select(index)
	editor.set_height_display_mode(Catalog.VIEW_IDS[index])


# ボタンの中の余白を使って、右クリックできるまとまりだけに小さな角印を出す。
func _make_groups() -> void:
	for index in Catalog.GROUPS.size():
		var members: Array = Catalog.GROUPS[index]
		var button := Button.new()
		button.name = "Group_" + str(members[0])
		button.custom_minimum_size = Vector2(54, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.pressed.connect(_group_pressed.bind(index))
		grid.add_child(button)
		_tools.append(button)
		_current.append(members[0])
		var popup := PopupMenu.new()
		button.add_child(popup)
		for id: String in members:
			popup.add_icon_item(_icon(id, 16), Catalog.NAMES[id])
		popup.id_pressed.connect(_group_choice.bind(index))
		if members.size() > 1:
			var marker := Label.new()
			marker.text = "▾"
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.add_theme_font_size_override("font_size", 10)
			marker.add_theme_color_override("font_color", ACCENT)
			button.add_child(marker)
			marker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			marker.position -= Vector2(3, 0)
			button.gui_input.connect(_group_input.bind(button, popup))
		_update_group(index)


# 案 A の指定サイズをアイコンとして読む。
func _icon(id: String, pixels: int) -> Texture2D:
	return load(ICON_DIR + id + "_a_%d.png" % pixels)


# まとまりに最後に選んだ道具を表示する。
func _update_group(index: int) -> void:
	var id := _current[index]
	var button := _tools[index]
	button.icon = _icon(id, 32)
	button.tooltip_text = Catalog.NAMES[id]
	if Catalog.GROUPS[index].size() > 1:
		var titles := PackedStringArray()
		for member: String in Catalog.GROUPS[index]: titles.append(Catalog.NAMES[member])
		button.tooltip_text += "\n右クリックで選択　" + "・".join(titles)
	button.set_pressed_no_signal(id == selected_id)


# 左クリックは今表にある道具を呼ぶ。
func _group_pressed(index: int) -> void:
	select_tool(_current[index])


# 右クリックしたアイコンの直下に、このまとまりの道具を並べる。
func _group_input(event: InputEvent, button: Button, popup: PopupMenu) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		button.accept_event()
		var bounds := button.get_screen_transform() * Rect2(Vector2.ZERO, button.size)
		popup.popup(Rect2i(Vector2i(bounds.position.x, bounds.end.y), Vector2i.ZERO))


# まとまりの中で選んだ道具をボタンの表に出す。
func _group_choice(item: int, index: int) -> void:
	select_tool(Catalog.GROUPS[index][item])


# 道具箱とツールメニューで共用する。既存の道具番号を維持する。
func select_tool(id: String) -> void:
	if not Catalog.NAMES.has(id): return
	if id in Catalog.WORKING:
		var script_id := "tool_height"
		match id:
			"rect": script_id = "tool_select"
			"shape": script_id = "tool_shape"
			"mask": script_id = "tool_mask"
			_:
				var height = editor.tools[editor._tool_numbers.tool_height]
				match id:
					"ramp": height.mode = height.MODE_RAMP
					"terrace": height.mode = height.MODE_TERRACE
					"fix": height.mode = height.MODE_RELAX
					"brush":
						if height.mode >= height.MODE_RAMP:
							height.mode = 0
							height.shape = 0
		editor._select_tool(editor._tool_numbers[script_id])
	else:
		editor._section.finish_drag()
		if editor._painting: editor._end_stroke()
		editor.set_bottom_panel(null)
		_show_tool(id)
		_unavailable(Catalog.NAMES[id])


# キー操作や既存の設定欄から道具を変えたときも、格子のアイコンと設定を合わせる。
func sync_tool(script_id: String) -> void:
	var id := "brush"
	match script_id:
		"tool_shape": id = "shape"
		"tool_mask": id = "mask"
		"tool_select": id = "rect"
		"tool_height":
			match editor.tools[editor.tool_i].mode:
				4: id = "ramp"
				5: id = "terrace"
				6: id = "fix"
	_show_tool(id)


# 未実装の道具で、直前に使っていた高さのブラシが地図を変えないようにする。
func is_preview() -> bool:
	return editor != null and editor.mode == "height" and selected_id not in Catalog.WORKING


# 選択状態と設定欄をまとめて切り替える。
func _show_tool(id: String) -> void:
	selected_id = id
	for i in Catalog.GROUPS.size():
		if Catalog.GROUPS[i].has(id): _current[i] = id
		_update_group(i)
	_title.text = "道具の設定　／　" + str(Catalog.NAMES[id])
	editor._options.visible = id in Catalog.WORKING
	editor._quick_bar.get_parent().visible = id in Catalog.WORKING
	for child in _preview.get_children():
		_preview.remove_child(child)
		child.queue_free()
	if id in Catalog.SELECTION: _selection_options(id)
	elif id in Catalog.PAINT: _paint_options()
	elif id not in Catalog.WORKING: _preview.add_child(editor.make_note("この道具の操作は試作中です。"))


# 小さな欄をそろえ、設定名と値を同じ行に置く。
func _row(parent: VBoxContainer, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 102
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)


# 候補を見比べるための選択部品。値は地図に書き込まない。
func _choice(labels: Array) -> OptionButton:
	var box := OptionButton.new()
	for caption: String in labels: box.add_item(caption)
	return box


# 試作の数値欄に単位と範囲を表示する。
func _number(initial: float, low: float, high: float, unit: String = "") -> SpinBox:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.value = initial
	box.suffix = unit
	return box


# 選択の合成、輪郭、似ているマスの判定をこの順で出す。
func _selection_options(id: String) -> void:
	var choice := _choice(["新規作成または置き換え", "加算", "減算", "交差したところ"])
	choice.tooltip_text = "Shift：加算　Ctrl：減算　Shift＋Ctrl：交差"
	_row(_preview, "モード", choice)
	for text in ["アンチエイリアス", "境界をぼかす"]:
		var toggle := CheckBox.new()
		toggle.text = text
		_preview.add_child(toggle)
	_row(_preview, "ぼかす半径", _number(4, 0, 255, "マス"))
	if id in ["fuzzy", "by_color"]:
		_row(_preview, "しきい値", _number(10, 0, 255))
		_row(_preview, "比較するもの", _choice(["高さ", "地形"]))
		var diagonal := CheckBox.new()
		diagonal.text = "斜めもつながりとみなす"
		_preview.add_child(diagonal)


# 描く道具の合成と筆先の設定。ブラシの大きさは既存道具にだけ反映する。
func _paint_options() -> void:
	_row(_preview, "モード", _choice(Catalog.BLENDS))
	_row(_preview, "不透明度", _number(100, 0, 100, "%"))
	var brushes := _choice(Catalog.BRUSHES)
	brushes.name = "BrushShapeChoice"
	brushes.select(_brush_choice)
	brushes.item_selected.connect(_choose_brush)
	_row(_preview, "ブラシ", brushes)
	var size_box := _number(editor.brush * 2 + 1, 1, 17, "マス")
	size_box.name = "HeightBrushSize"
	if selected_id == "brush":
		size_box.step = 2
		size_box.value_changed.connect(func(v: float) -> void: editor._set_brush(int(v) / 2))
	_row(_preview, "サイズ", size_box)
	_row(_preview, "縦横比", _number(0, -20, 20))
	_row(_preview, "角度", _number(0, -180, 180, "°"))
	_row(_preview, "間隔", _number(10, 1, 1000, "%"))
	_row(_preview, "硬さ", _number(80, 0, 100, "%"))
	_row(_preview, "動的特性", _choice(["なし", "筆圧"]))
	_row(_preview, "フェード", _number(0, 0, 1000, "マス"))
	_row(_preview, "散布", _number(0, 0, 100, "%"))
	for text in ["手ぶれ補正", "ストローク中の重ね塗り"]:
		var check := CheckBox.new()
		check.text = text
		_preview.add_child(check)


# 丸い筆跡を大きさ・輪郭・濃さで区別できるよう、見本の画像を組み立てる。
func _tip_texture(index: int) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	var radii := [18.0, 18.0, 8.0, 17.0, 17.0, 12.0, 21.0, 18.0]
	for y in 48:
		for x in 48:
			var r := Vector2(x - 23.5, y - 23.5).length()
			var radius: float = radii[index]
			var alpha := 1.0 - smoothstep(radius - 1, radius + 1, r)
			match index:
				0: alpha = 1.0 - smoothstep(0, radius, r)
				3: alpha *= smoothstep(radius - 4, radius - 2, r)
				4: alpha *= maxf(smoothstep(radius - 4, radius - 2, r), 1.0 - smoothstep(1, 3, absf(r - 8)))
				7: alpha *= 0.45 * (1 - smoothstep(0, radius, r))
			img.set_pixel(x, y, Color(0.92, 0.94, 0.95, alpha))
	return ImageTexture.create_from_image(img)


# 左のブラシ欄と右の見本を同じ選択にする。
func _choose_brush(index: int) -> void:
	_brush_choice = index
	for i in _brush_buttons.size(): _brush_buttons[i].set_pressed_no_signal(i == index)
	var box := _preview.find_child("BrushShapeChoice", true, false) as OptionButton
	if box != null: box.select(index)


# 右の上に八種類の丸い筆先、下に高さ一枚のレイヤー見本を置く。
func _build_resources() -> void:
	resources.add_theme_constant_override("separation", 10)
	resources.add_child(_heading("ブラシ"))
	var brushes := GridContainer.new()
	brushes.name = "HeightBrushes"
	brushes.columns = 4
	resources.add_child(brushes)
	for i in Catalog.BRUSHES.size():
		var brush := Button.new()
		brush.custom_minimum_size = Vector2(66, 55)
		brush.icon = _tip_texture(i)
		brush.toggle_mode = true
		brush.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		brush.tooltip_text = Catalog.BRUSHES[i]
		brush.pressed.connect(_choose_brush.bind(i))
		brush.set_pressed_no_signal(i == 0)
		brushes.add_child(brush)
		_brush_buttons.append(brush)
	resources.add_child(HSeparator.new())
	var layers := VBoxContainer.new()
	layers.name = "HeightLayers"
	layers.add_theme_constant_override("separation", 8)
	resources.add_child(layers)
	layers.add_child(_heading("レイヤー"))
	var layer := Button.new()
	layer.text = "高さ"
	layer.alignment = HORIZONTAL_ALIGNMENT_LEFT
	layer.toggle_mode = true
	layer.set_pressed_no_signal(true)
	layer.pressed.connect(func() -> void: layer.set_pressed_no_signal(true))
	layers.add_child(layer)
	_row(layers, "モード", _choice(Catalog.BLENDS))
	_row(layers, "不透明度", _number(100, 0, 100, "%"))


# 既存の帯や [・] で大きさを変えた時も、同じ筆先の幅を左の欄に示す。
func sync_brush_size(diameter: int) -> void:
	if _preview == null or editor.mode != "height" or selected_id != "brush": return
	var size_box := _preview.find_child("HeightBrushSize", true, false) as SpinBox
	if size_box != null: size_box.set_value_no_signal(diameter)
