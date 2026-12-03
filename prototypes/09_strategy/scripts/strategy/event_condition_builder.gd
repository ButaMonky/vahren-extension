# 戦略イベントの条件を、Lua を書かずに選んで作る部品（#534）。
# 保存はこれまでどおり Lua の文字列。選んで作った条件は決まった形の Lua になり、開き直すと選んだ形に戻る。
extends VBoxContainer

signal changed(lua: String)

const SUBJECTS := {
	"faction_id": "遊んでいる勢力",
	"choice_value": "直前の選択肢で選んだ値",
	"battle_result": "直前の戦闘の結果",
}
const OPERATORS := {"==": "である", "~=": "ではない"}
const BATTLE := {"win": "勝ち", "lose": "負け"}
const PATTERN := "^\\s*return\\s+(faction_id|choice_value|battle_result)\\(\\)\\s*(==|~=)\\s*'((?:[^'\\\\]|\\\\.)*)'\\s*$"

var scenario := {}
var event := {}
var lua := "return true"

var _mode: OptionButton
var _builder: VBoxContainer
var _subject: OptionButton
var _operator: OptionButton
var _value: OptionButton
var _preview: Label
var _code: TextEdit


# 決まった形の Lua なら {subject, operator, value} を返す。それ以外は空。
static func parse(source: String) -> Dictionary:
	var regex := RegEx.create_from_string(PATTERN)
	var found := regex.search(source)
	if found == null:
		return {}
	var value := found.get_string(3).replace("\\'", "'").replace("\\\\", "\\")
	return {"subject": found.get_string(1), "operator": found.get_string(2), "value": value}


static func compose(condition: Dictionary) -> String:
	var value := String(condition.get("value", "")).replace("\\", "\\\\").replace("'", "\\'")
	return "return %s() %s '%s'" % [condition.subject, condition.operator, value]


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var mode_row := HBoxContainer.new()
	var mode_label := Label.new()
	mode_label.text = "条件の作り方"
	mode_row.add_child(mode_label)
	_mode = OptionButton.new()
	_mode.name = "EventConditionMode"
	_mode.add_item("選んで作る")
	_mode.add_item("Lua で書く")
	_mode.tooltip_text = "よく使う条件は選ぶだけで作れます。細かい条件は Lua で書きます。"
	_mode.item_selected.connect(_switch_mode)
	mode_row.add_child(_mode)
	add_child(mode_row)
	_builder = VBoxContainer.new()
	_builder.name = "EventConditionBuilder"
	add_child(_builder)
	var row := HBoxContainer.new()
	_builder.add_child(row)
	_subject = _options("EventConditionSubject", SUBJECTS)
	_subject.item_selected.connect(func(_i: int):
		_fill_values("")
		_write_from_builder())
	row.add_child(_subject)
	var particle := Label.new()
	particle.text = "が"
	row.add_child(particle)
	_value = OptionButton.new()
	_value.name = "EventConditionValue"
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value.item_selected.connect(func(_i: int): _write_from_builder())
	row.add_child(_value)
	_operator = _options("EventConditionOperator", OPERATORS)
	_operator.item_selected.connect(func(_i: int): _write_from_builder())
	row.add_child(_operator)
	_preview = Label.new()
	_preview.name = "EventConditionPreview"
	_preview.add_theme_font_size_override("font_size", 13)
	_preview.modulate = Color(1, 1, 1, 0.6)
	_preview.tooltip_text = "保存される Lua。「Lua で書く」に切り替えると直接直せます。"
	_builder.add_child(_preview)
	_code = TextEdit.new()
	_code.name = "EventConditionCode"
	_code.custom_minimum_size.y = 108
	_code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code.placeholder_text = "例：return faction_id() == 'blue'"
	_code.text_changed.connect(func():
		lua = _code.text
		changed.emit(lua))
	add_child(_code)
	var parsed := parse(lua)
	if parsed.is_empty():
		_mode.select(1)
		_subject.select(0)
		_fill_values("")
	else:
		_mode.select(0)
		_select(_subject, parsed.subject)
		_select(_operator, parsed.operator)
		_fill_values(parsed.value)
	_code.text = lua
	_show_mode()
	_update_preview()


func _switch_mode(index: int) -> void:
	if index == 0:
		var parsed := parse(_code.text)
		if not parsed.is_empty():
			_select(_subject, parsed.subject)
			_select(_operator, parsed.operator)
			_fill_values(parsed.value)
		_write_from_builder()
	_show_mode()


func _show_mode() -> void:
	_builder.visible = _mode.selected == 0
	_code.visible = _mode.selected == 1


func _write_from_builder() -> void:
	if _value.selected < 0:
		return
	lua = compose({"subject": _subject.get_selected_metadata(), "operator": _operator.get_selected_metadata(),
		"value": String(_value.get_selected_metadata())})
	_code.text = lua
	_update_preview()
	changed.emit(lua)


func _update_preview() -> void:
	_preview.text = "保存される条件：" + lua


# 選べる値は、勢力の一覧・このイベントの選択肢の値・勝ち負け。今の値が一覧になければ足しておく。
func _fill_values(current: String) -> void:
	_value.clear()
	var values := {}
	match String(_subject.get_selected_metadata()):
		"faction_id":
			for faction: Dictionary in scenario.get("factions", []):
				values[String(faction.id)] = String(faction.get("name", faction.id))
		"choice_value":
			for node: Dictionary in event.get("nodes", []):
				if node.get("kind") == "choice":
					for option: Dictionary in node.get("options", []):
						var key := String(option.get("value", ""))
						if not key.is_empty():
							values[key] = "%s（%s）" % [String(option.get("label", key)), key]
		"battle_result":
			values = BATTLE.duplicate()
	if not current.is_empty() and not values.has(current):
		values[current] = current
	for key: String in values:
		_value.add_item(values[key])
		_value.set_item_metadata(_value.item_count - 1, key)
	if _value.item_count > 0:
		var index := values.keys().find(current)
		_value.select(maxi(index, 0))
	_value.disabled = _value.item_count == 0
	_value.tooltip_text = "選べる値がありません（勢力や選択肢を先に作ってください）" if _value.disabled else ""


func _options(node_name: String, items: Dictionary) -> OptionButton:
	var button := OptionButton.new()
	button.name = node_name
	for key: String in items:
		button.add_item(items[key])
		button.set_item_metadata(button.item_count - 1, key)
	return button


func _select(button: OptionButton, key: String) -> void:
	for i in button.item_count:
		if button.get_item_metadata(i) == key:
			button.select(i)
			return
