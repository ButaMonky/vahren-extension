# 描画と背景の高さを、海面との差と明るさで表示・入力する。
# 地形を塗るときは同じ二つのボタンで地形を選ぶ。
extends BoxContainer

const NumberSlider := preload("number_slider.gd")

var workbench
var terrain := false
var _buttons: Array[Button] = []
var _captions: Array[Label] = []
var _sliders: Array[NumberSlider] = []


# 同じ部品の位置と表示を、高さモードと地形の道具で切り替える。
func setup(owner_ui) -> void:
	workbench = owner_ui
	name = "HeightSwatches"
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(column)
	for i in 2:
		var pair := HBoxContainer.new()
		column.add_child(pair)
		var square := Button.new()
		square.name = ["ForegroundHeight", "BackgroundHeight"][i]
		square.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		square.expand_icon = true
		square.pressed.connect(_edit.bind(i == 1))
		pair.add_child(square)
		_buttons.append(square)
		var caption := Label.new()
		pair.add_child(caption)
		_captions.append(caption)
		var slider := NumberSlider.new()
		slider.name = ["ForegroundHeightSlider", "BackgroundHeightSlider"][i]
		slider.prefix = _caption(i == 1)
		slider.step = 1
		pair.add_child(slider)
		slider.value_changed.connect(_slide_height.bind(i == 1))
		_sliders.append(slider)
	refresh()


# ボタン名・数値は必ず同じ順序で表示する。
func _caption(background: bool) -> String:
	return ("背景の" if background else "描画の") + ("地形" if terrain else "高さ")


# 海面の相対値と、明暗どちらでも読める文字色を更新する。
func refresh() -> void:
	if _buttons.size() != 2: return
	for i in 2:
		var square := _buttons[i]
		square.custom_minimum_size = Vector2(46, 46 if terrain else 0)
		var caption := _caption(i == 1)
		_captions[i].text = caption
		_captions[i].visible = terrain
		_sliders[i].visible = not terrain
		if terrain:
			var ed = workbench.editor
			var id: String = workbench.background_terrain if i == 1 else ed.tools[ed._tool_numbers.tool_terrain].current
			square.text = ""
			square.icon = ImageTexture.create_from_image(ed.tileset.layer_tiles[ed.tileset.layer_of(id)][15])
			square.tooltip_text = caption + "：" + str(ed.data.terrains.get(id, {}).get("name", id))
			for state in ["normal", "hover", "pressed"]: square.remove_theme_stylebox_override(state)
		else:
			var mask_edit := _editing_mask()
			var absolute := _paint_value(i == 1)
			var sea := 0 if mask_edit else int(workbench.sea_level())
			var relative := absolute - sea
			var slider := _sliders[i]
			slider.set_block_signals(true)
			slider.min_value = -sea
			slider.max_value = 255 - sea
			slider.signed_value = not mask_edit
			slider.prefix = ("背景の濃さ" if i == 1 else "描画の濃さ") if mask_edit else caption
			slider.initial = (0 if i == 1 else 255) if mask_edit else (0 if i == 1 else 16)
			slider.set_value_no_signal(relative)
			slider.set_block_signals(false)
			slider.bar.queue_redraw()
			square.text = ("白" if absolute >= 128 else "黒") if mask_edit else "%+d" % relative
			square.tooltip_text = ("%s：%d" % [slider.prefix, absolute]) if mask_edit else ("%s：%+d〔%d〕" % [caption, relative, absolute])
			square.icon = null
			var tone := absolute / 255.0
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(tone, tone, tone)
			fill.set_border_width_all(1)
			fill.border_color = Color("#a2a5aa")
			for state in ["normal", "hover", "pressed"]: square.add_theme_stylebox_override(state, fill)
			for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				square.add_theme_color_override(state, Color.BLACK if absolute >= 128 else Color.WHITE)


# レイヤーマスクとクイックマスクでは海面を使わず、黒から白の濃さを選ぶ。
func _editing_mask() -> bool:
	return not workbench.editor.layer_stack.groups.editing.is_empty() or workbench.editor.selection_extras.quick()


# 四角・スライダー・入力窓が同じ描画値を共有する。
func _paint_value(background: bool) -> int:
	if _editing_mask():
		var groups = workbench.editor.layer_stack.groups
		return groups.background if background else groups.foreground
	return workbench.background_height if background else workbench.foreground_height


# スライダーの表示値を、道具が使う絶対値に戻す。
func _slide_height(relative: float, background: bool) -> void:
	var sea := 0 if _editing_mask() else int(workbench.sea_level())
	workbench.set_paint_height(roundi(relative) + sea, background)


# 背景の値も同じ手順で変更する。キャンセルでは確定前の値を残す。
func _edit(background: bool) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = _caption(background)
	var row := HBoxContainer.new()
	dialog.add_child(row)
	if terrain:
		var ed = workbench.editor
		var choice := OptionButton.new()
		choice.name = "TerrainChoice"
		var active: String = workbench.background_terrain if background else ed.tools[ed._tool_numbers.tool_terrain].current
		var filters := VBoxContainer.new()
		row.add_child(filters)
		var category := OptionButton.new()
		category.name = "TerrainChoiceCategory"
		category.add_item("すべての分類")
		var groups: Array[String] = []
		for id in ed.terrain_ids():
			var group := str(ed.data.terrains[id].get("category", "元の地形"))
			if group not in groups:
				groups.append(group)
				category.add_item(group)
		filters.add_child(category)
		var search := LineEdit.new()
		search.name = "TerrainChoiceSearch"
		search.placeholder_text = "名前・IDで検索"
		filters.add_child(search)
		filters.add_child(choice)
		filters.custom_minimum_size.x = 310
		var refill := func():
			var keep: String = str(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else active
			choice.clear()
			for id in ed.terrain_ids():
				var item: Dictionary = ed.data.terrains[id]
				var label := str(item.get("name", id))
				if category.selected > 0 and category.text != str(item.get("category", "元の地形")): continue
				if not search.text.is_empty() and not (label+" "+id).containsn(search.text): continue
				var tile: Image = ed.tileset.layer_tiles[ed.tileset.layer_of(id)][15]
				choice.add_icon_item(ImageTexture.create_from_image(tile), label)
				choice.set_item_metadata(choice.item_count-1, id)
				if id == keep: choice.select(choice.item_count-1)
			dialog.get_ok_button().disabled = choice.item_count == 0
		category.item_selected.connect(func(_index): refill.call())
		search.text_changed.connect(func(_text): refill.call())
		refill.call()
		dialog.confirmed.connect(_confirm_terrain.bind(choice, background))
	else:
		var sea := 0 if _editing_mask() else int(workbench.sea_level())
		var absolute := _paint_value(background)
		var label := Label.new()
		label.text = "濃さ" if _editing_mask() else "海面との差"
		row.add_child(label)
		var number := NumberSlider.new()
		number.signed_value = not _editing_mask()
		number.name = "RelativeHeight"
		number.min_value = -sea
		number.max_value = 255 - sea
		number.value = absolute - sea
		number.select_all_on_focus = true
		row.add_child(number)
		dialog.confirmed.connect(_confirm_height.bind(number, background))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	workbench.editor._ui.add_child(dialog)
	dialog.popup_centered()
	if not terrain:
		var number := row.get_node("RelativeHeight") as SpinBox
		number.get_line_edit().grab_focus()


# 相対表示を絶対高度に直してから従来の高さ道具と共有する。
func _confirm_height(number: SpinBox, background: bool) -> void:
	number.apply()
	_slide_height(number.value, background)


# 地形の表示名に重複があっても固有のIDで選ぶ。
func _confirm_terrain(choice: OptionButton, background: bool) -> void:
	workbench.set_paint_terrain(choice.get_item_metadata(choice.selected), background)
