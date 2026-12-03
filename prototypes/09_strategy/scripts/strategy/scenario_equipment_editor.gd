# 作品だけで使う装備を作り、人材が最初から使う装備を枠ごとに選ぶ。
extends AcceptDialog

const Equipment := preload("scenario_equipment.gd")
const Loader := preload("res://scripts/data_loader.gd")

signal edited

var scenario: Dictionary
var selected_equipment := ""
var selected_person := ""

var _id_field: LineEdit
var _new_name: LineEdit
var _confirm: ConfirmationDialog
var _new_slot: OptionButton
var _list: ItemList
var _status: Label
var _remove: Button
var _fields: VBoxContainer
var _people: OptionButton
var _clear_invalid: Button
var _slot_pickers := {}
var _slot_summaries := {}
var _resistance_groups := {}


func _ready() -> void:
	title = "装備と初期装備"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(1100, 720)
	layout.add_theme_constant_override("separation", 12)
	add_child(layout)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	layout.add_child(body)
	_build_catalog(body)
	body.add_child(VSeparator.new())
	_build_loadouts(body)
	_status = _label(layout, "")
	_status.name = "ScenarioEquipmentStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resistance_groups = _known_resistances()
	_refresh_inventory()
	_refresh_fields()
	_refresh_people()


func _build_catalog(body: HBoxContainer) -> void:
	var catalog := VBoxContainer.new()
	catalog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog.add_theme_constant_override("separation", 8)
	body.add_child(catalog)
	_label(catalog, "作品の装備", 18)
	var create := HBoxContainer.new()
	catalog.add_child(create)
	# 名前から作る。IDは保存用の英字の名前で、空なら名前と枠から自動で決める。
	_new_name = LineEdit.new()
	_new_name.name = "ScenarioEquipmentNewName"
	_new_name.placeholder_text = "新しい装備の名前（例：鉄の槍）"
	_new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_name.text_submitted.connect(func(_text: String): _add_equipment())
	_new_name.text_changed.connect(func(_text: String): _update_id_hint())
	create.add_child(_new_name)
	_id_field = LineEdit.new()
	_id_field.name = "ScenarioEquipmentId"
	_id_field.custom_minimum_size.x = 190
	_id_field.tooltip_text = "保存用のID。小文字の英字で始め、英字・数字・下線を使います。空なら自動で決めます。"
	_id_field.text_submitted.connect(func(_text: String): _add_equipment())
	create.add_child(_id_field)
	_new_slot = OptionButton.new()
	_new_slot.name = "ScenarioEquipmentSlot"
	_new_slot.tooltip_text = "この装備を使う枠を選びます。作成後は固定です。"
	for slot: String in Equipment.SLOTS:
		_option(_new_slot, Equipment.SLOTS[slot], slot)
	_new_slot.item_selected.connect(func(_index: int): _update_id_hint())
	create.add_child(_new_slot)
	_button(create, "装備を足す", "ScenarioEquipmentAdd", _add_equipment)
	var edit := HBoxContainer.new()
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.add_theme_constant_override("separation", 12)
	catalog.add_child(edit)
	_list = ItemList.new()
	_list.name = "ScenarioEquipmentList"
	_list.custom_minimum_size = Vector2(270, 330)
	_list.item_selected.connect(_select_equipment)
	edit.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.name = "ScenarioEquipmentFieldsScroll"
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	edit.add_child(scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 8)
	scroll.add_child(_fields)
	_remove = Button.new()
	_remove.name = "ScenarioEquipmentRemove"
	_remove.text = "削除…"
	_remove.tooltip_text = "選んだ装備を消します。消す前に確認します。"
	_remove.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_remove.pressed.connect(_remove_equipment)
	catalog.add_child(_remove)
	_confirm = ConfirmationDialog.new()
	_confirm.name = "ScenarioEquipmentRemoveConfirm"
	_confirm.title = "装備を消す"
	_confirm.ok_button_text = "消す"
	_confirm.cancel_button_text = "やめる"
	_confirm.confirmed.connect(_erase_selected)
	add_child(_confirm)
	_update_id_hint.call_deferred()


func _build_loadouts(body: HBoxContainer) -> void:
	var assignment := VBoxContainer.new()
	assignment.custom_minimum_size.x = 314
	assignment.add_theme_constant_override("separation", 7)
	body.add_child(assignment)
	_label(assignment, "人材の初期装備", 18)
	var description := _label(assignment, "戦闘の開始時に隊長本人が使う装備です。")
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_people = OptionButton.new()
	_people.name = "ScenarioEquipmentPerson"
	_people.tooltip_text = "装備を割り当てる人材"
	_people.item_selected.connect(_select_person)
	assignment.add_child(_people)
	for slot: String in Equipment.SLOTS:
		_label(assignment, String(Equipment.SLOTS[slot]))
		var picker := OptionButton.new()
		picker.name = "ScenarioEquipmentEquip_" + slot
		picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		picker.fit_to_longest_item = false
		picker.item_selected.connect(_assign.bind(slot))
		assignment.add_child(picker)
		_slot_pickers[slot] = picker
		var summary := _label(assignment, "", 14)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		summary.custom_minimum_size.y = 32
		_slot_summaries[slot] = summary
	_clear_invalid = _button(assignment, "無効な装備の指定を外す", "ScenarioEquipmentClearInvalid", _remove_invalid_assignments)
	_clear_invalid.hide()


func _definitions() -> Dictionary:
	return scenario.get("equipment_defs", {})


func _assignment_of(person: Dictionary) -> Dictionary:
	var loadout: Variant = person.get("equipment", {})
	return loadout if loadout is Dictionary else {}


func _taken(id: String) -> bool:
	return _definitions().has(id)


# 名前が英字ならそれを小文字のIDにし、日本語などなら枠の名前＋空いている番号（weapon_1 など）にする。
func suggest_id(display_name: String, slot: String) -> String:
	var base := ""
	for character in display_name.strip_edges().to_lower():
		var code := character.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			base += character
		elif character in [" ", "-", "_"] and not base.is_empty() and not base.ends_with("_"):
			base += "_"
	base = base.rstrip("_")
	if base.is_empty() or not Equipment.valid_id(base):
		var number := 1
		while _taken("%s_%d" % [slot, number]):
			number += 1
		return "%s_%d" % [slot, number]
	if not _taken(base):
		return base
	var copy := 2
	while _taken("%s_%d" % [base, copy]):
		copy += 1
	return "%s_%d" % [base, copy]


func _update_id_hint() -> void:
	if _new_slot.selected < 0:
		return
	_id_field.placeholder_text = "ID（空なら %s）" % suggest_id(_new_name.text, String(_new_slot.get_selected_metadata()))


# IDの重複や使えない文字は、装備を作る前に知らせる。
func _add_equipment() -> void:
	var display_name := _new_name.text.strip_edges()
	var id := _id_field.text.strip_edges()
	var slot: String = _new_slot.get_selected_metadata()
	if id.is_empty():
		if display_name.is_empty():
			_status.text = "新しい装備の名前を入力してください。"
			return
		id = suggest_id(display_name, slot)
	if not Equipment.valid_id(id):
		_status.text = "IDは小文字の英字で始め、小文字の英字・数字・下線を使ってください。"
		return
	var definitions := _definitions()
	if definitions.has(id):
		_status.text = "装備「%s」はすでにあります。" % id
		return
	definitions[id] = Equipment.defaults(id, slot)
	if not display_name.is_empty():
		definitions[id].name = display_name
	scenario.equipment_defs = definitions
	selected_equipment = id
	_id_field.clear()
	_new_name.clear()
	_update_id_hint()
	_refresh_inventory()
	_refresh_fields()
	_refresh_loadouts()
	_status.text = "装備を追加しました。"
	edited.emit()


# 選んでいる人材を表示し、使用中の装備は参照を残したままにする。
func _remove_equipment() -> void:
	var definitions := _definitions()
	var id := selected_equipment
	if not definitions.has(id):
		return
	for person: Dictionary in scenario.get("persons", []):
		if id in _assignment_of(person).values():
			var wearer := String(person.get("name", person.get("id", "")))
			_status.text = "人材「%s」が使っています。初期装備から外してから削除してください。" % wearer
			return
	_confirm.dialog_text = "装備「%s」を消しますか？\nこの画面では元に戻せません。" % _equipment_label(id, definitions[id])
	_confirm.popup_centered()


func _erase_selected() -> void:
	var definitions := _definitions()
	var id := selected_equipment
	if not definitions.has(id):
		return
	definitions.erase(id)
	if definitions.is_empty():
		scenario.erase("equipment_defs")
	selected_equipment = ""
	_refresh_inventory()
	_refresh_fields()
	_refresh_loadouts()
	_status.text = "装備を削除しました。"
	edited.emit()


func _refresh_inventory() -> void:
	var definitions := _definitions()
	var ids := definitions.keys()
	# 枠（武器・防具・装飾品）ごとにまとめ、その中は名前順に並べる。
	var slots := Equipment.SLOTS.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var slot_a := slots.find(definitions[a].get("slot", ""))
		var slot_b := slots.find(definitions[b].get("slot", ""))
		if slot_a != slot_b:
			return slot_a < slot_b
		return String(definitions[a].get("name", a)).naturalnocasecmp_to(String(definitions[b].get("name", b))) < 0)
	if not definitions.has(selected_equipment):
		selected_equipment = String(ids[0]) if not ids.is_empty() else ""
	_list.clear()
	for id: String in ids:
		var definition: Dictionary = definitions[id]
		var slot_name := String(Equipment.SLOTS.get(definition.get("slot", ""), ""))
		var index := _list.add_item("［%s］%s" % [slot_name, String(definition.get("name", id))])
		_list.set_item_metadata(index, id)
		_list.set_item_tooltip(index, _equipment_label(id, definition))
		if id == selected_equipment:
			_list.select(index)
			_list.ensure_current_is_visible()
	_remove.disabled = selected_equipment.is_empty()


func _select_equipment(index: int) -> void:
	selected_equipment = String(_list.get_item_metadata(index))
	_status.text = ""
	_refresh_fields()


func _equipment_label(id: String, definition: Dictionary) -> String:
	var display_name := String(definition.get("name", id))
	return "%s（%s）" % [display_name, id] if display_name != id else id


# 装備の枠は表示だけにし、能力と耐性は選んだ一件に保存する。
func _refresh_fields() -> void:
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	var id := selected_equipment
	var definition: Dictionary = _definitions().get(id, {})
	if definition.is_empty():
		_label(_fields, "装備を足すと、ここで能力と耐性を編集できます。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var basics := _grid()
	_label(basics, "名前")
	var display_name := LineEdit.new()
	display_name.name = "ScenarioEquipmentName"
	display_name.text = String(definition.name)
	display_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display_name.text_submitted.connect(func(_text: String): _write_name(display_name, id))
	display_name.focus_exited.connect(_write_name.bind(display_name, id))
	basics.add_child(display_name)
	_label(basics, "装備の枠")
	_label(basics, String(Equipment.SLOTS.get(definition.slot, definition.slot)))
	_label(_fields, "能力の補正", 17)
	var bonuses := _grid()
	var amounts: Dictionary = definition.get("bonuses", {})
	for key: String in Equipment.BONUSES:
		var spec: Array = Equipment.BONUSES[key]
		_number(bonuses, spec[0], "ScenarioEquipmentBonus_" + key, float(amounts.get(key, 0.0)),
			float(spec[2]), float(spec[1]), "", _write_bonus.bind(definition, key))
	_add_resistance_fields(definition)


func _write_name(field: LineEdit, id: String) -> void:
	var definition: Dictionary = _definitions().get(id, {})
	if definition.is_empty():
		return
	var value := field.text.strip_edges()
	if value.is_empty():
		field.text = String(definition.name)
		_status.text = "装備の名前を入力してください。"
		return
	field.text = value
	if value == definition.name:
		return
	definition.name = value
	_refresh_inventory()
	_refresh_loadouts()
	_status.text = ""
	edited.emit()


func _known_resistances() -> Dictionary:
	var groups := {}
	for effect: Dictionary in Loader.effects_for(scenario).values():
		var id := String(effect.get("resist", ""))
		if id.is_empty():
			continue
		var names: PackedStringArray = groups.get(id, PackedStringArray())
		var caption := String(effect.get("name", id))
		if not names.has(caption):
			names.append(caption)
		groups[id] = names
	return groups


# 現在の効果で使う分類と、過去に保存した分類の両方を表示する。
func _add_resistance_fields(definition: Dictionary) -> void:
	_label(_fields, "状態への耐性", 17)
	var guide := _label(_fields, "正なら軽くなり、負なら強く受けます。", 14)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var stored: Dictionary = definition.get("resist", {})
	var groups := _resistance_groups.duplicate()
	for id: String in stored:
		if not groups.has(id):
			groups[id] = PackedStringArray()
	var ids := groups.keys()
	ids.sort()
	var rows := _grid()
	for id: String in ids:
		var names: PackedStringArray = groups[id]
		var caption := id if names.is_empty() else "%s（%s）" % ["・".join(names), id]
		var input := _number(rows, caption, "ScenarioEquipmentResist_" + id.validate_node_name(),
			float(stored.get(id, 0.0)) * 100.0, 100.0, 0.01, "%", _write_resistance.bind(definition, id))
		input.set_meta("resistance_id", id)


func _write_bonus(value: float, definition: Dictionary, key: String) -> void:
	_write_amount(definition, "bonuses", key, value)


func _write_resistance(percent: float, definition: Dictionary, key: String) -> void:
	_write_amount(definition, "resist", key, percent / 100.0)


func _write_amount(definition: Dictionary, section: String, key: String, value: float) -> void:
	var values: Dictionary = definition.get(section, {})
	if is_zero_approx(value):
		if not values.erase(key):
			return
	elif value == values.get(key, 0.0):
		return
	else:
		values[key] = value
	definition[section] = values
	_refresh_summaries()
	edited.emit()


func _person() -> Dictionary:
	for person: Dictionary in scenario.get("persons", []):
		if person.id == selected_person:
			return person
	return {}


func _refresh_people() -> void:
	_people.clear()
	var match_index := -1
	for person: Dictionary in scenario.get("persons", []):
		var id: String = person.id
		var index := _option(_people, "%s（%s）" % [person.get("name", id), id], id)
		if id == selected_person:
			match_index = index
	if _people.item_count == 0:
		_option(_people, "人材がいません", "")
		_people.disabled = true
	_people.select(maxi(match_index, 0))
	_select_person(_people.selected)


func _select_person(index: int) -> void:
	selected_person = String(_people.get_item_metadata(index))
	_refresh_loadouts()


# 選んだ枠に付けられる装備だけを一覧へ出す。
func _refresh_loadouts() -> void:
	var person := _person()
	var equipped := _assignment_of(person)
	var definitions := _definitions()
	var ids := definitions.keys()
	ids.sort()
	for slot: String in Equipment.SLOTS:
		var picker: OptionButton = _slot_pickers[slot]
		picker.clear()
		_option(picker, "装備なし", "")
		var current := str(equipped.get(slot, ""))
		var choice := 0
		for id: String in ids:
			var definition: Dictionary = definitions[id]
			if definition.slot != slot:
				continue
			var index := _option(picker, _equipment_label(id, definition), id)
			if id == current:
				choice = index
		if not current.is_empty() and choice == 0:
			choice = _option(picker, "指定を確認　%s" % current, current)
			picker.set_item_disabled(choice, true)
		picker.select(choice)
		picker.disabled = person.is_empty()
	_clear_invalid.visible = not person.is_empty() and not Equipment.loadout_problem(person.get("equipment", {}), definitions).is_empty()
	_refresh_summaries()


func _assign(index: int, slot: String) -> void:
	var person := _person()
	if person.is_empty():
		return
	var picker: OptionButton = _slot_pickers[slot]
	var id: String = picker.get_item_metadata(index)
	var equipped := _assignment_of(person)
	if id == equipped.get(slot, ""):
		return
	if id.is_empty():
		equipped.erase(slot)
		if equipped.is_empty():
			person.erase("equipment")
	else:
		var definition: Dictionary = _definitions().get(id, {})
		if definition.get("slot") != slot:
			return
		equipped[slot] = id
		person.equipment = equipped
	_status.text = ""
	_refresh_summaries()
	edited.emit()


# 手書きの草稿に混じった未知の枠や無効な参照だけを外す。
func _remove_invalid_assignments() -> void:
	var person := _person()
	if person.is_empty():
		return
	var equipped := _assignment_of(person)
	var definitions := _definitions()
	for slot: Variant in equipped.keys():
		if not Equipment.loadout_problem({slot: equipped[slot]}, definitions).is_empty():
			equipped.erase(slot)
	if equipped.is_empty():
		person.erase("equipment")
	_refresh_loadouts()
	_status.text = "無効な装備の指定を外しました。"
	edited.emit()


func _refresh_summaries() -> void:
	var equipped := _assignment_of(_person())
	var definitions := _definitions()
	for slot: String in Equipment.SLOTS:
		var id := str(equipped.get(slot, ""))
		var label: Label = _slot_summaries[slot]
		label.text = _summary(definitions[id]) if definitions.has(id) else ""


func _summary(definition: Dictionary) -> String:
	var descriptions := PackedStringArray()
	var bonuses: Dictionary = definition.get("bonuses", {})
	for key: String in Equipment.BONUSES:
		if not is_zero_approx(float(bonuses.get(key, 0.0))):
			descriptions.append("%s %s" % [Equipment.BONUSES[key][0], _signed(float(bonuses[key]))])
	var resist: Dictionary = definition.get("resist", {})
	var ids := resist.keys()
	ids.sort()
	for id: String in ids:
		var value := float(resist[id])
		if not is_zero_approx(value):
			var names: PackedStringArray = _resistance_groups.get(id, PackedStringArray())
			descriptions.append("%s %s%%" % [id if names.is_empty() else "・".join(names), _signed(value * 100.0)])
	return "、".join(descriptions) if not descriptions.is_empty() else "補正なし"


func _signed(value: float) -> String:
	return ("+" if value > 0 else "") + String.num(value, 2)


func _option(picker: OptionButton, caption: String, id: String) -> int:
	picker.add_item(caption)
	var index := picker.item_count - 1
	picker.set_item_metadata(index, id)
	return index


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	_fields.add_child(grid)
	return grid


func _number(grid: GridContainer, caption: String, node_name: String, initial: float,
		limit: float, increment: float, unit: String, action: Callable) -> SpinBox:
	var text := _label(grid, caption)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.tooltip_text = caption
	var field := SpinBox.new()
	field.name = node_name
	field.min_value = -limit
	field.max_value = limit
	field.step = increment
	field.suffix = unit
	field.custom_minimum_size.x = 110
	field.value = initial
	field.value_changed.connect(action)
	grid.add_child(field)
	return field


func _label(parent: Container, caption: String, font_size := 16) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Container, caption: String, node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.name = node_name
	button.pressed.connect(action)
	parent.add_child(button)
	return button
