extends AcceptDialog

const Assets := preload("scenario_assets.gd")
const Rig := preload("res://scripts/motion_rig.gd")

signal portraits_changed

var people: Array = []
var _person: OptionButton
var _expression: OptionButton
var _preview: TextureRect
var _source: Label
var _status: Label
var _new_expression: LineEdit
var _remove: Button


func _ready() -> void:
	title = "人材の顔"
	ok_button_text = "閉じる"
	canceled.connect(queue_free)
	confirmed.connect(queue_free)
	var fields := VBoxContainer.new()
	fields.custom_minimum_size.x = 520
	add_child(fields)
	_label(fields, "人材")
	_person = OptionButton.new()
	_person.name = &"PersonPortraitPerson"
	for person: Dictionary in people:
		_person.add_item("%s（%s）" % [person.get("name", person.id), person.id])
		_person.set_item_metadata(_person.item_count - 1, person.id)
	_person.item_selected.connect(func(_index: int): _refresh("default"))
	fields.add_child(_person)
	_label(fields, "表情")
	_expression = OptionButton.new()
	_expression.name = &"PersonPortraitExpression"
	_expression.item_selected.connect(func(_index: int): _show_selected())
	fields.add_child(_expression)
	_preview = TextureRect.new()
	_preview.name = &"PersonPortraitPreview"
	_preview.custom_minimum_size = Vector2(180, 180)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fields.add_child(_preview)
	_source = _label(fields, "")
	_source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var actions := HBoxContainer.new()
	fields.add_child(actions)
	_button(actions, "PNGを選ぶ…", func(): _choose(_selected_expression()))
	_remove = _button(actions, "この絵の登録を外す", _remove_selected)
	var add := HBoxContainer.new()
	fields.add_child(add)
	_new_expression = LineEdit.new()
	_new_expression.name = &"PersonPortraitNewExpression"
	_new_expression.placeholder_text = "新しい表情の名前"
	_new_expression.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(_new_expression)
	_button(add, "表情を追加…", _add_expression)
	_status = _label(fields, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_person.select(0)
	_refresh("default")


func _portraits() -> Dictionary:
	return people[_person.selected].get("portraits", {})


func _selected_expression() -> String:
	return String(_expression.get_selected_metadata())


func _refresh(selected: String) -> void:
	_expression.clear()
	_expression.add_item("基本")
	_expression.set_item_metadata(0, "default")
	var names := _portraits().keys()
	names.sort()
	for key: String in names:
		if key == "default":
			continue
		_expression.add_item(key)
		_expression.set_item_metadata(_expression.item_count - 1, key)
	_expression.select(0)
	for i in _expression.item_count:
		if _expression.get_item_metadata(i) == selected:
			_expression.select(i)
			break
	_show_selected()


func _show_selected() -> void:
	var path := String(_portraits().get(_selected_expression(), ""))
	_preview.texture = null if path.is_empty() else Rig.read_image("res://data/strategy/scenario.json", path)
	_source.text = "絵は未設定" if path.is_empty() else path.get_file()
	_source.tooltip_text = path
	_remove.disabled = path.is_empty()
	_status.text = "" if path.is_empty() or _preview.texture != null else "この画像を開けません。PNGを選び直してください。"


func _add_expression() -> void:
	var key := _new_expression.text.strip_edges()
	if key.is_empty():
		_status.text = "表情の名前を入力してください。"
	elif key == "default" or key == "基本" or _portraits().has(key):
		_status.text = "同じ名前の表情があります。表情を選んで絵を差し替えてください。"
	else:
		_choose(key)


func _choose(key: String) -> void:
	var person: Dictionary = people[_person.selected]
	var chooser := FileDialog.new()
	chooser.title = "人材の顔のPNGを選ぶ"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.filters = PackedStringArray(["*.png ; PNG画像"])
	var current := String(_portraits().get(key, ""))
	chooser.current_dir = ProjectSettings.globalize_path("res://library/") if current.is_empty() \
		else ProjectSettings.globalize_path(current).get_base_dir()
	chooser.file_selected.connect(func(path: String):
		chooser.queue_free()
		var problem := Assets.new().replacement_problem("image", path)
		if not problem.is_empty():
			_status.text = problem
			return
		var portraits: Dictionary = person.get("portraits", {})
		portraits[key] = ProjectSettings.localize_path(path)
		person.portraits = portraits
		portraits_changed.emit()
		_new_expression.clear()
		_refresh(key))
	chooser.canceled.connect(chooser.queue_free)
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


func _remove_selected() -> void:
	var portraits := _portraits()
	if portraits.erase(_selected_expression()):
		if portraits.is_empty():
			people[_person.selected].erase("portraits")
		portraits_changed.emit()
	_refresh("default")


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Container, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
