# 描画と背景の高さを、海面との差と明るさで表示・入力する。
# 地形を塗るときは同じ二つのボタンで地形を選ぶ。
extends BoxContainer

var workbench
var terrain := false
var _buttons: Array[Button] = []
var _captions: Array[Label] = []


# 同じ部品の位置と表示を、高さモードと地形の道具で切り替える。
func setup(owner_ui) -> void:
	workbench = owner_ui
	name = "HeightSwatches"
	for i in 2:
		var pair := HBoxContainer.new()
		add_child(pair)
		var square := Button.new()
		square.name = ["ForegroundHeight", "BackgroundHeight"][i]
		square.custom_minimum_size = Vector2(46, 46)
		square.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		square.expand_icon = true
		square.pressed.connect(_edit.bind(i == 1))
		pair.add_child(square)
		_buttons.append(square)
		var caption := Label.new()
		pair.add_child(caption)
		_captions.append(caption)
	refresh()


# ボタン名・数値は必ず同じ順序で表示する。
func _caption(background: bool) -> String:
	return ("背景の" if background else "描画の") + ("地形" if terrain else "高さ")


# 海面の相対値と、明暗どちらでも読める文字色を更新する。
func refresh() -> void:
	if _buttons.size() != 2: return
	for i in 2:
		var square := _buttons[i]
		var caption := _caption(i == 1)
		_captions[i].text = caption
		if terrain:
			var ed = workbench.editor
			var id: String = workbench.background_terrain if i == 1 else ed.tools[ed._tool_numbers.tool_terrain].current
			square.text = ""
			square.icon = ImageTexture.create_from_image(ed.tileset.layer_tiles[ed.tileset.layer_of(id)][15])
			square.tooltip_text = caption + "：" + str(ed.data.terrains.get(id, {}).get("name", id))
			for state in ["normal", "hover", "pressed"]: square.remove_theme_stylebox_override(state)
		else:
			var absolute: int = workbench.background_height if i == 1 else workbench.foreground_height
			var g=workbench.editor.layer_stack.groups
			var mask_edit:bool=not g.editing.is_empty() or workbench.editor.selection_extras.quick()
			if mask_edit: absolute=g.background if i==1 else g.foreground
			var relative: int = absolute - workbench.sea_level()
			square.text = ("白" if absolute>=128 else "黒") if mask_edit else "%+d" % relative
			square.tooltip_text = "%s：%+d〔%d〕" % [caption, relative, absolute]
			square.icon = null
			var tone := absolute / 255.0
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(tone, tone, tone)
			fill.set_border_width_all(1)
			fill.border_color = Color("#a2a5aa")
			for state in ["normal", "hover", "pressed"]: square.add_theme_stylebox_override(state, fill)
			for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				square.add_theme_color_override(state, Color.BLACK if absolute >= 128 else Color.WHITE)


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
		for id: String in ed.terrain_ids():
			var def: Dictionary = ed.data.terrains[id]
			choice.add_item(str(def.get("name", id)))
			choice.set_item_metadata(choice.item_count - 1, id)
			if id == active: choice.select(choice.item_count - 1)
		row.add_child(choice)
		dialog.confirmed.connect(_confirm_terrain.bind(choice, background))
	else:
		var sea: int = workbench.sea_level()
		var absolute: int = workbench.background_height if background else workbench.foreground_height
		var label := Label.new()
		label.text = "海面との差"
		row.add_child(label)
		var number := preload("number_slider.gd").new()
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
	workbench.set_paint_height(int(number.value) + workbench.sea_level(), background)


# 地形の表示名に重複があっても固有のIDで選ぶ。
func _confirm_terrain(choice: OptionButton, background: bool) -> void:
	workbench.set_paint_terrain(choice.get_item_metadata(choice.selected), background)
