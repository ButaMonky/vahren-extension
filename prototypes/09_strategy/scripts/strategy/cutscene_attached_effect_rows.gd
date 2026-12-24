# 帯の既存設定に続けて、実機の順に効果ごとの見出しと設定を置く。
extends RefCounted

const Selection := preload("cutscene_effect_selection.gd")
const Attached := preload("cutscene_attached_effects.gd")
const Fields := Attached.Filters.Fields
const Options := preload("cutscene_filter_options.gd")
const AudioEffects := preload("cutscene_audio_effects.gd")
const Icon := preload("cutscene_heading_icon.gd")
const SliderRow := preload("cutscene_track_bar.gd")
const Caption := preload("cutscene_number_caption.gd")


static func build(board: Control, track: Dictionary) -> void:
	var panel: Control = board._inspector
	var stack := VBoxContainer.new()
	stack.name = &"StoryAttachedEffects"
	stack.add_theme_constant_override("separation", 2)
	board._fields.add_child(stack)
	# パーティクル等で既に補助欄を作り始めている場合、効果はその手前に置く。
	if panel.aux_start >= 0:
		board._fields.move_child(stack, panel.aux_start)
		panel.aux_start += 1
	for i in track.attached_effects.size():
		var item: Dictionary = track.attached_effects[i]
		var group := Attached.group(i)
		var header := HBoxContainer.new()
		header.name = "StoryEffectHeading_" + group
		header.add_theme_constant_override("separation", 0)
		header.set_meta(&"attached_effect", item)
		stack.add_child(header)
		panel.section(header, item.filter_name, group)
		var button: Button = panel.groups[group].button
		Selection.attach(board, button, item)
		button.set_drag_forwarding(_drag.bind(board, item, button), _accept.bind(board, item), _drop.bind(board, item))
		header.add_child(Icon.new("list", "プリセット"))
		header.add_child(Icon.new("cycle", ""))
		header.add_child(Icon.new("lock", ""))
		var toggle := Icon.new("visible", "フィルタ効果の有効・無効", _toggle.bind(board, item))
		toggle.set_pressed_no_signal(item.enabled)
		header.add_child(toggle)
		for key: String in Fields.ROWS[item.filter_name]:
			if item.filter_name == "色調補正" and key == "色空間":
				continue
			if item.filter_name == "色調補正" and key == "飽和する":
				Options.add_saturation(board, stack, item, group)
			elif Fields.NUMBERS.has(key):
				_number(board, stack, item, key, group)
			else:
				Options.add_option(board, stack, item, key, group)
			var row := stack.get_child(-1)
			row.set_meta(&"attached_effect", item)
		if item.filter_name in AudioEffects.FIXED_TITLES:
			var note := AudioEffects.note(item.filter_name)
			stack.add_child(note, true)
			panel.register_item(group, note)
			note.set_meta(&"attached_effect", item)


static func _toggle(board: Control, item: Dictionary) -> void:
	Attached.change(not item.enabled, board, item, "enabled")


static func _drag(_pos: Vector2, board: Control, item: Dictionary, button: Button) -> Variant:
	if Attached.index_of(board, item) < 0:
		return null
	var preview := Label.new()
	preview.text = item.filter_name
	button.set_drag_preview(preview)
	return {"attached_effect": item}


static func _accept(_pos: Vector2, data: Variant, board: Control, target: Dictionary) -> bool:
	if not data is Dictionary or not data.get("attached_effect") is Dictionary:
		return false
	return not is_same(target, data.attached_effect) and Attached.index_of(board, data.attached_effect) >= 0 and Attached.index_of(board, target) >= 0


static func _drop(pos: Vector2, data: Variant, board: Control, target: Dictionary) -> void:
	if _accept(pos, data, board, target):
		Attached.place(board, data.attached_effect, Attached.index_of(board, target))


static func _number(board: Control, rows: Control, item: Dictionary, key: String, group: String) -> void:
	var spec: Array = Fields.NUMBERS[key]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	rows.add_child(row)
	board._inspector.register_item(group, row)
	row.add_child(Control.new())
	var label := Caption.new()
	label.text = spec[0]
	label.key.hide()
	row.add_child(label)
	var slider := SliderRow.new()
	slider.name = "StoryPropertyValue_" + group + "_" + key
	slider.inspector_row = true
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 122
	slider.digits = step_decimals(spec[3])
	slider.min_value = spec[1]
	slider.max_value = spec[2]
	slider.step = spec[3]
	slider.value = item.properties[key]
	slider.value_changed.connect(_change_number.bind(slider, board, item, key))
	slider.bar.gui_input.connect(board._pointer_edit_input.bind(slider))
	board._watch_spin_edit(slider)
	row.add_child(slider)
	row.add_child(Control.new())


static func _change_number(value: float, slider: SpinBox, board: Control, item: Dictionary, key: String) -> void:
	Attached.change(value, board, item, key)
	if slider.value != float(item.properties[key]):
		slider.set_value_no_signal(float(item.properties[key]))
		slider.bar.queue_redraw()
