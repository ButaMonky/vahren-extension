# 保存したPNGを見ながら、物の配置設定を調整する窓。
extends AcceptDialog

const Preview := preload("object_import_preview.gd")

var _save: Callable
var _items: Array
var _drafts := {}
var _id := ""
var _preview: Preview
var _status := Label.new()
var _numbers: Array[SpinBox] = []
var _passable := CheckBox.new()
var _loading := false


# 画像と見積もりの保存が終わったあとに開く。
func open(fresh: Array, definitions: Dictionary, source_world: String, save: Callable) -> void:
	name = "ObjectImportAdjust"
	title = "取り込んだ物の設定"
	exclusive = true
	dialog_hide_on_ok = false
	get_ok_button().text = "調整を保存"
	add_cancel_button("見積もりのまま閉じる").name = "KeepEstimate"
	_save = save
	_items = fresh
	var layout := VBoxContainer.new()
	add_child(layout)
	var world_label := Label.new()
	world_label.name = "ImportWorld"
	world_label.text = "保存先の世界：%s" % source_world
	world_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	world_label.tooltip_text = source_world
	layout.add_child(world_label)
	var choice := OptionButton.new()
	choice.name = "ImportedObjects"
	choice.fit_to_longest_item = false
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for asset: Array in fresh:
		var id: String = asset[0]
		var asset_name: String = definitions[id].name
		var caption := asset_name if asset_name == id else "%s（%s）" % [asset_name, id]
		choice.add_item(caption)
		choice.get_popup().set_item_tooltip(choice.item_count - 1, caption)
		_drafts[id] = {"initial": definitions[id].duplicate(true), "changes": {}}
	layout.add_child(choice)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	_preview = Preview.new()
	body.add_child(_preview)
	var inputs := GridContainer.new()
	inputs.columns = 2
	inputs.custom_minimum_size.x = 235
	body.add_child(inputs)
	_add_number(inputs, "足元・左から（px）", "FootX", 0, 1)
	_add_number(inputs, "足元・上から（px）", "FootY", 0, 1)
	_add_number(inputs, "横幅（マス）", "OccupiedWidth", 1, 8)
	_add_number(inputs, "奥行き（マス）", "OccupiedDepth", 1, 8)
	_add_number(inputs, "上の面の高さ", "ObjectHeight", 0, 120)
	_passable.name = "Passable"
	_passable.text = "地面を歩いて通れる"
	layout.add_child(_passable)
	_passable.toggled.connect(_change.bind(5))
	_status.name = "SaveStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_status)
	choice.item_selected.connect(_select)
	_select(0)
	confirmed.connect(_confirm)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	popup_centered(Vector2i(720, 400))


# 数値欄を作り、変更を下見に反映する。
func _add_number(parent: GridContainer, caption: String, field_name: String, lower: int, upper: int) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var field := SpinBox.new()
	field.name = field_name
	field.min_value = lower
	field.max_value = upper
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.value_changed.connect(_change.bind(_numbers.size()))
	_numbers.append(field)
	parent.add_child(field)


# 切り替え前に書きかけの数値も取り込み、素材ごとの下書きを保つ。
func _select(index: int) -> void:
	if not _id.is_empty():
		for field in _numbers:
			field.apply()
	_id = _items[index][0]
	var image: Image = _items[index][1]
	var settings := _settings()
	_loading = true
	_numbers[0].max_value = image.get_width()
	_numbers[1].max_value = image.get_height()
	_numbers[0].value = float(settings.foot[0])
	_numbers[1].value = float(settings.foot[1])
	var span := Vector2i.ONE
	for cell: Array in settings.cells:
		span = span.max(Vector2i(int(cell[0]) + 1, int(cell[1]) + 1))
	_numbers[2].value = span.x
	_numbers[3].value = span.y
	_numbers[4].value = float(settings.get("height", 0))
	# SpinBoxの編集欄にも即時反映し、直後の「調整を保存」で前の素材の文字列を読み直さない。
	for field in _numbers:
		field.get_line_edit().text = str(int(field.value))
	_passable.button_pressed = bool(settings.passable)
	_loading = false
	_preview.show_import(ImageTexture.create_from_image(image), settings)


# 下見では、保存済みの見積もりに編集中の差分を重ねる。
func _settings() -> Dictionary:
	var draft: Dictionary = _drafts[_id]
	var settings: Dictionary = draft.initial.duplicate()
	settings.merge(draft.changes, true)
	return settings


# 占有範囲を変えたら置く点をその中央に合わせる。
func _change(_value: Variant, index: int) -> void:
	if _loading:
		return
	var changes: Dictionary = _drafts[_id].changes
	match index:
		0, 1:
			changes.foot = [int(_numbers[0].value), int(_numbers[1].value)]
		2, 3:
			var width := int(_numbers[2].value)
			var depth := int(_numbers[3].value)
			var cells: Array = []
			for y in depth:
				for x in width:
					cells.append([x, y])
			changes.merge({"cells": cells, "anchor": [width / 2.0, depth / 2.0]}, true)
		4:
			changes.height = int(_numbers[4].value)
		5:
			changes.passable = _passable.button_pressed
	_preview.update_settings(_settings())


# 保存失敗時は入力を残し、同じ窓から再試行できる。
func _confirm() -> void:
	for field in _numbers:
		field.apply()
	var problem: String = _save.call(_drafts)
	if problem.is_empty():
		queue_free()
	else:
		_status.text = problem
