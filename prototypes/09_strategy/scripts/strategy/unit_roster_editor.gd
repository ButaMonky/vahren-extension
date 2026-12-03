# 作品だけの兵種を作り、戦略シナリオの隊長と配下に割り当てる。
extends AcceptDialog

const DataLoader := preload("res://scripts/data_loader.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const Document := preload("scenario_authoring.gd")
const STATS := [
	["hp", "UnitHp", "体力", 1.0],
	["atk", "UnitAttack", "攻撃", 1.0],
	["def", "UnitDefense", "守り", 1.0],
	["speed", "UnitSpeed", "移動の速さ（マス/秒）", 0.05],
	["range", "UnitRange", "射程（マス）", 0.05],
	["cooldown", "UnitCooldown", "攻撃の間隔（秒）", 0.05],
	["radius", "UnitRadius", "足元の半径（マス）", 0.05],
]

signal edited

var scenario: Dictionary

var _catalog := {}
var _move_types := {}
var _unit_id := ""
var _person_id := ""
var _defs: OptionButton
var _unit_search: LineEdit
var _unit_scope: OptionButton
var _unit_results: Label
var _duplicate_button: Button
var _delete_button: Button
var _fields: VBoxContainer
var _people: OptionButton
var _person_search: LineEdit
var _people_results: Label
var _sort_names: CheckButton
var _leader: OptionButton
var _troop: OptionButton
var _notice: Label
var _remove_reason: Label


func _ready() -> void:
	title = "兵種と配属"
	wrap_controls = false
	size = Vector2i(820, 720)
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	_catalog = DataLoader.units_for(scenario)
	_move_types = EffectData.move_types(DataLoader.load_json("res://data/move_types.json"))
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 760
	add_child(layout)
	_sort_names = CheckButton.new()
	_sort_names.name = "RosterSortNames"
	_sort_names.text = "名前順"
	_sort_names.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_sort_names.tooltip_text = "兵種と人材を名前順に並べます。解除すると登録順に戻ります。"
	_sort_names.toggled.connect(func(_enabled: bool): _refresh_lists(_defs.selected >= 0))
	layout.add_child(_sort_names)
	var body := HBoxContainer.new()
	layout.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var section := _label(left, "兵種")
	section.add_theme_font_size_override("font_size", 18)
	var filters := HBoxContainer.new()
	left.add_child(filters)
	_unit_search = _search_field(filters, &"UnitRosterSearch", "兵種名・IDで検索")
	_unit_search.text_changed.connect(func(_text: String): _filter_units())
	_unit_scope = OptionButton.new()
	_unit_scope.name = "UnitRosterScope"
	for option: String in ["すべての兵種", "作品の兵種", "内蔵の兵種"]:
		_unit_scope.add_item(option)
	_unit_scope.item_selected.connect(func(_index: int): _filter_units())
	filters.add_child(_unit_scope)
	_defs = OptionButton.new()
	_defs.name = "UnitRosterKind"
	_defs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_defs.fit_to_longest_item = false
	left.add_child(_defs)
	_defs.item_selected.connect(_choose_unit)
	_unit_results = _label(left, "該当する兵種がありません。")
	var actions := HBoxContainer.new()
	left.add_child(actions)
	_duplicate_button = _button(actions, "複製して作る", &"UnitRosterDuplicate", _duplicate_unit)
	_delete_button = _button(actions, "削除…", &"UnitRosterDelete", _request_delete)
	_remove_reason = _label(left, "")
	_remove_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.name = "RosterFieldsScroll"
	scroll.custom_minimum_size.y = 420
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fields)
	body.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 280
	body.add_child(right)
	var roster := _label(right, "配属")
	roster.add_theme_font_size_override("font_size", 18)
	_person_search = _search_field(right, &"RosterPersonSearch", "人材名・IDで検索")
	_person_search.text_changed.connect(func(_text: String): _refresh_people())
	_people = _picker(right, "人材", &"RosterPerson")
	_people.fit_to_longest_item = false
	_people.item_selected.connect(func(_index: int): _refresh_assignments())
	_people_results = _label(right, "該当する人材がありません。")
	_leader = _picker(right, "隊長の兵種", &"RosterLeader")
	_leader.item_selected.connect(_assign.bind("leader", _leader))
	_troop = _picker(right, "配下の兵種", &"RosterTroop")
	_troop.item_selected.connect(_assign.bind("troop", _troop))
	_notice = _label(layout, "")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var people: Array = scenario.get("persons", [])
	if not people.is_empty():
		_person_id = String(people[0].id)
	else:
		_notice.text = "配属できる人材がありません。"
	if not _catalog.is_empty():
		_unit_id = String(_catalog.keys()[0])
	_refresh_lists()
	_rebuild_fields()


# 選んだ兵種を表示・編集する。
func _choose_unit(index: int) -> void:
	_unit_id = String(_defs.get_item_metadata(index))
	_notice.text = ""
	_refresh_units()
	_rebuild_fields()


# 元の絵・足元の点・能力を引き継ぎ、別の作品内IDにする。
func _duplicate_unit() -> void:
	if _defs.selected < 0 or not _catalog.has(_unit_id):
		return
	var copy: Dictionary = _record().duplicate(true)
	var next := 1
	while _catalog.has("custom_%d" % next):
		next += 1
	_unit_id = "custom_%d" % next
	copy.name = "%sの複製" % String(copy.get("name", "兵種"))
	copy.ranged = bool(copy.get("ranged", false))
	var custom: Dictionary = scenario.get("unit_defs", {})
	custom[_unit_id] = copy
	scenario["unit_defs"] = custom
	_catalog[_unit_id] = copy
	edited.emit()
	_unit_search.text = ""
	if _unit_scope.selected == 2:
		_unit_scope.select(1)
	_refresh_lists()
	_rebuild_fields()
	_notice.text = "作品の兵種を作りました。"


# 元の兵種は閲覧だけにして、作品内の複製に変更を記録する。
func _rebuild_fields() -> void:
	for child: Node in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	_update_delete()
	_duplicate_button.disabled = _defs.selected < 0 or not _catalog.has(_unit_id)
	if _duplicate_button.disabled:
		return
	var unit := _record()
	var writable := _can_edit()
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	_label(grid, "名前")
	var field := LineEdit.new()
	field.name = "UnitName"
	field.text = String(unit.get("name", _unit_id))
	field.editable = writable
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	if writable:
		field.text_changed.connect(func(text: String):
			unit.name = text
			_refresh_lists(true)
			edited.emit())
	for spec: Array in STATS:
		_label(grid, spec[2])
		var spin := SpinBox.new()
		spin.name = spec[1]
		var bounds: Array = Document.UNIT_FIELDS[spec[0]]
		spin.min_value = bounds[0]
		spin.max_value = bounds[1]
		spin.step = spec[3]
		spin.value = float(unit.get(spec[0], bounds[0]))
		spin.editable = writable
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.tooltip_text = String(spec[2])
		if writable:
			spin.value_changed.connect(_write_stat.bind(unit, String(spec[0])))
		grid.add_child(spin)
	var move := _picker(grid, "動き方", &"UnitMove")
	var move_names := {}
	for id: String in _move_types:
		move_names[id] = _move_types[id].name
	_set_items(move, move_names, String(unit.get("move", "")))
	move.disabled = not writable or move.item_count == 0
	if writable:
		move.item_selected.connect(func(index: int):
			unit.move = String(move.get_item_metadata(index))
			edited.emit())
	_label(grid, "攻撃")
	var ranged := CheckButton.new()
	ranged.name = "UnitRanged"
	ranged.text = "遠距離"
	ranged.button_pressed = bool(unit.get("ranged", false))
	ranged.disabled = not writable
	if writable:
		ranged.toggled.connect(func(on: bool):
			unit.ranged = on
			edited.emit())
	grid.add_child(ranged)
	_add_resistances(unit, writable)
	var motion := String(unit.get("motion", ""))
	_label(_fields, "動き　" + (motion.get_file() if not motion.is_empty() else "兵種の画像を使う"))
	var art := HBoxContainer.new()
	_fields.add_child(art)
	_button(art, "ボーン・動きのファイルを選ぶ…", &"UnitMotionChoose", _choose_motion.bind(unit)).disabled = not writable
	_button(art, "動きの指定を外す", &"UnitMotionClear", _clear_motion.bind(unit)).disabled = not writable or motion.is_empty()


# 実際に使う状態効果の分類と、以前の兵種にだけ残っている分類を並べる。
func _add_resistances(unit: Dictionary, writable: bool) -> void:
	var section := VBoxContainer.new()
	section.name = "RosterResistances"
	_fields.add_child(section)
	_label(section, "状態への耐性")
	_label(section, "0% 通常 ／ 50% 半減 ／ 100% 無効 ／ 負の値は弱点")
	var saved: Variant = unit.get("resist", {})
	var stored: Dictionary = saved if saved is Dictionary else {}
	var groups := {}
	for effect: Dictionary in DataLoader.effects_for(scenario).values():
		var category := String(effect.get("resist", ""))
		if category.is_empty():
			continue
		var names: PackedStringArray = groups.get(category, PackedStringArray())
		var title := String(effect.get("name", category))
		if not names.has(title):
			names.append(title)
		groups[category] = names
	for category: Variant in stored:
		if category is String and not groups.has(category):
			groups[category] = PackedStringArray()
	if groups.is_empty():
		_label(section, "耐性を設定できる状態効果がありません。")
		return
	var rows := GridContainer.new()
	rows.columns = 2
	section.add_child(rows)
	var ordered := groups.keys()
	ordered.sort()
	for id: String in ordered:
		var names: PackedStringArray = groups[id]
		var title := id if names.is_empty() else "%s（%s）" % ["・".join(names), id]
		if title.is_empty():
			title = "名前の無い分類"
		var label := _label(rows, title)
		label.tooltip_text = title
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var cell := VBoxContainer.new()
		rows.add_child(cell)
		var percent := SpinBox.new()
		percent.name = "RosterResistance_" + id.validate_node_name()
		percent.set_meta("resistance_id", id)
		percent.min_value = -100.0
		percent.max_value = 100.0
		percent.step = 0.01
		percent.suffix = "%"
		percent.editable = writable
		percent.tooltip_text = "この分類の状態効果の強さを調整します。"
		percent.custom_minimum_size.x = 104
		cell.add_child(percent)

		var value: Variant = stored.get(id, 0.0)
		var valid := (value is int or value is float) and is_finite(float(value))
		var saved_percent := float(value) * 100.0 if valid else 0.0
		percent.value = saved_percent if is_finite(saved_percent) else 0.0
		var legacy_note: Label = null
		if stored.has(id) and (not valid or not is_equal_approx(saved_percent, percent.value)):
			var text := "%s%%" % str(saved_percent) if valid else str(value)
			legacy_note = _label(cell, "保存済み %s" % text)
			legacy_note.tooltip_text = "入力したときだけ、保存済みの値を置き換えます。"
		if writable:
			percent.value_changed.connect(_write_resistance.bind(unit, id, legacy_note))


# 開くだけでは書き換えず、変更した分類だけを保存する。
func _write_resistance(percent: float, unit: Dictionary, id: String, legacy_note: Label) -> void:
	var saved: Variant = unit.get("resist", {})
	var stored: Dictionary = saved.duplicate() if saved is Dictionary else {}
	if is_zero_approx(percent):
		if not stored.erase(id):
			return
	else:
		stored[id] = clampf(percent, -100.0, 100.0) / 100.0
	if stored.is_empty():
		unit.erase("resist")
	else:
		unit["resist"] = stored
	if legacy_note != null:
		legacy_note.hide()
	edited.emit()


func _write_stat(value: float, unit: Dictionary, key: String) -> void:
	unit[key] = value
	edited.emit()


# 既存の動きと同じ形式を確かめてから、兵種共通の動きに指定する。
func _choose_motion(unit: Dictionary) -> void:
	if not _can_edit():
		return
	var dialog := FileDialog.new()
	dialog.title = "兵種の動きのファイルを選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; ボーン・動き"])
	var motion := String(unit.get("motion", ""))
	if not motion.is_empty():
		dialog.current_dir = ProjectSettings.globalize_path(motion).get_base_dir()
	dialog.file_selected.connect(func(path: String):
		if MotionRig.load_file(path).is_empty():
			_notice.text = "「ボーン・動き」で保存したJSONを選んでください。"
		else:
			unit.motion = ProjectSettings.localize_path(path)
			_notice.text = "兵種に動きを付けました。"
			edited.emit()
			_rebuild_fields()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _clear_motion(unit: Dictionary) -> void:
	if _can_edit() and unit.erase("motion"):
		edited.emit()
		_rebuild_fields()
		_notice.text = "兵種の画像で表示します。"


# 兵種名を見せ、重複した名前だけIDを添える。
func _names() -> Dictionary:
	var names := {}
	for id: String in _catalog:
		var unit_name := String(_unit_for(id).get("name", id)).strip_edges()
		names[id] = unit_name if not unit_name.is_empty() else id
	return _disambiguate(names)


func _refresh_lists(keep_editing := false) -> void:
	_refresh_units(keep_editing)
	_refresh_people()


func _filter_units() -> void:
	var was_visible := _defs.selected >= 0
	_refresh_units()
	if was_visible != (_defs.selected >= 0):
		_rebuild_fields()


func _refresh_units(keep_editing := false) -> void:
	var query := _unit_search.text.strip_edges()
	var custom: Dictionary = scenario.get("unit_defs", {})
	var visible := {}
	var names := _names()
	for id: String in names:
		var matches_scope := _unit_scope.selected == 0 or custom.has(id) == (_unit_scope.selected == 1)
		if matches_scope and ((keep_editing and id == _unit_id) or _matches(id, names[id], query)):
			visible[id] = names[id]
	_set_items(_defs, _ordered(visible), _unit_id)
	_defs.disabled = visible.is_empty()
	_unit_results.visible = visible.is_empty()


func _refresh_people() -> void:
	var query := _person_search.text.strip_edges()
	var names := {}
	for person: Dictionary in scenario.get("persons", []):
		var person_name := String(person.get("name", person.id)).strip_edges()
		names[person.id] = person_name if not person_name.is_empty() else person.id
	_disambiguate(names)
	var visible := {}
	for id: String in names:
		if _matches(id, names[id], query):
			visible[id] = names[id]
	_set_items(_people, _ordered(visible), _person_id)
	_people.disabled = visible.is_empty()
	_people_results.visible = visible.is_empty()
	_refresh_assignments()


func _matches(id: String, label: String, query: String) -> bool:
	return query.is_empty() or id.containsn(query) or label.containsn(query)


func _disambiguate(names: Dictionary) -> Dictionary:
	var counts := {}
	for label: String in names.values():
		counts[label] = int(counts.get(label, 0)) + 1
	for id: String in names:
		if counts[names[id]] > 1:
			names[id] = "%s（%s）" % [names[id], id]
	return names


func _ordered(names: Dictionary) -> Dictionary:
	if not _sort_names.button_pressed:
		return names
	var ids := names.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var diff := String(names[a]).naturalnocasecmp_to(names[b])
		return diff < 0 if diff != 0 else a < b)
	var ordered := {}
	for id: String in ids:
		ordered[id] = names[id]
	return ordered


# 一人ずつ、現在の隊長と配下の指定を保ったまま列挙する。
func _refresh_assignments() -> void:
	var person := _person()
	if not person.is_empty():
		_person_id = String(person.id)
	var names := _ordered(_names())
	_set_items(_leader, names, String(person.get("leader", "")))
	_set_items(_troop, names, String(person.get("troop", "")))
	_leader.disabled = person.is_empty()
	_troop.disabled = person.is_empty()
	_update_delete()


func _assign(index: int, role: String, picker: OptionButton) -> void:
	var person := _person()
	if person.is_empty():
		return
	person[role] = String(picker.get_item_metadata(index))
	edited.emit()
	_update_delete()
	_notice.text = "配属を変更しました。"


func _person() -> Dictionary:
	if _people.selected < 0:
		return {}
	var id: String = _people.get_item_metadata(_people.selected)
	for person: Dictionary in scenario.get("persons", []):
		if person.id == id:
			return person
	return {}


func _can_edit() -> bool:
	return scenario.get("unit_defs", {}).has(_unit_id)


func _unit_for(id: String) -> Dictionary:
	return scenario.get("unit_defs", {}).get(id, _catalog.get(id, {}))


func _record() -> Dictionary:
	return _unit_for(_unit_id)


# 隊長・配下や召喚の参照が一つでもあれば削除できない。
func _in_use(id: String) -> String:
	for person: Dictionary in scenario.get("persons", []):
		if person.get("leader") == id or person.get("troop") == id:
			return "「%s」に配属されています。" % String(person.get("name", person.id))
	var skills: Dictionary = scenario.get("battle_skills", {})
	for skill: Dictionary in skills.values():
		if skill.get("kind") == "summon_wave" and skill.get("unit") == id:
			return "「%s」の召喚先です。" % String(skill.get("name", "召喚"))
	return ""


func _update_delete() -> void:
	var reason := ""
	if _defs.selected >= 0:
		reason = _in_use(_unit_id) if _can_edit() else "内蔵の兵種は複製して編集します。"
	_delete_button.disabled = _defs.selected < 0 or not reason.is_empty()
	_remove_reason.text = reason
	_remove_reason.visible = not reason.is_empty()


func _request_delete() -> void:
	if _defs.selected < 0 or not _can_edit() or not _in_use(_unit_id).is_empty():
		return
	var id := _unit_id
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "兵種「%s」をこの作品から削除しますか？" % _record().name
	dialog.confirmed.connect(func():
		if _in_use(id).is_empty() and scenario.unit_defs.erase(id):
			_catalog.erase(id)
			_unit_id = String(_catalog.keys()[0]) if not _catalog.is_empty() else ""
			edited.emit()
			_refresh_lists()
			_rebuild_fields()
			_notice.text = "作品の兵種を削除しました。"
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Container, text: String, node_name: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _picker(parent: Container, text: String, node_name: StringName) -> OptionButton:
	_label(parent, text)
	var picker := OptionButton.new()
	picker.name = node_name
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(picker)
	return picker


func _search_field(parent: Container, node_name: StringName, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = node_name
	field.placeholder_text = hint
	field.clear_button_enabled = true
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


# 名前と保存されるIDを分け、存在しない値を選んだ状態に見せない。
func _set_items(picker: OptionButton, names: Dictionary, current: String) -> void:
	picker.clear()
	var selected := -1
	for id: String in names:
		picker.add_item(names[id])
		var index := picker.item_count - 1
		picker.set_item_metadata(index, id)
		if id == current:
			selected = index
	picker.select(selected)
