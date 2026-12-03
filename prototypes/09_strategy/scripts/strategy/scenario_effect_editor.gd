# 作品に同梱する効果の定義を編集する。戦闘では通常の効果と同じ計算を使う。
extends AcceptDialog

const EffectData := preload("res://scripts/effect_data.gd")
const Loader := preload("res://scripts/data_loader.gd")

signal edited

var scenario: Dictionary = {}
var _active := ""
var _list: ItemList
var _form: GridContainer
var _id: LineEdit
var _remove_button: Button
var _status: Label
var _stock: Dictionary


func _ready() -> void:
	title = "効果を作る"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(740, 520)
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	_id = LineEdit.new()
	_id.name = "ScenarioEffectId"
	_id.placeholder_text = "効果のID（例：ash_cloud）"
	_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_id)
	_id.text_submitted.connect(func(_text: String): _add_effect())
	var add := Button.new()
	add.name = "ScenarioEffectAdd"
	add.text = "効果を足す"
	add.pressed.connect(_add_effect)
	top.add_child(add)
	_remove_button = Button.new()
	_remove_button.name = "ScenarioEffectRemove"
	_remove_button.text = "選んだ効果を消す"
	_remove_button.pressed.connect(_remove_effect)
	top.add_child(_remove_button)
	_status = Label.new()
	_status.name = "ScenarioEffectStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	_list = ItemList.new()
	_list.name = "ScenarioEffectList"
	_list.custom_minimum_size.x = 185
	_list.item_selected.connect(_select_effect)
	split.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_form = GridContainer.new()
	_form.columns = 2
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override("h_separation", 12)
	_form.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_form)
	_stock = Loader.effects_for({})
	_refresh_list()
	_rebuild()


func _definitions() -> Dictionary:
	return scenario.get("effect_defs", {})


func _add_effect() -> void:
	var id := _id.text.strip_edges()
	if not EffectData.valid_effect_id(id):
		_status.text = "IDは小文字の英字で始め、小文字の英字・数字・下線を使ってください。"
		return
	var definitions := _definitions()
	if definitions.has(id) or _stock.has(id):
		_status.text = "効果「%s」はすでにあります。" % id
		return
	var definition := EffectData.EFFECT_DEFAULTS.duplicate()
	definition.name = id
	definition.duration_sec = 3.0
	definitions[id] = definition
	scenario["effect_defs"] = definitions
	_active = id
	_id.clear()
	_refresh_list()
	_rebuild()
	edited.emit()


# 技が参照中の効果を消すと出撃できなくなるので、削除する前に使っている技を示す。
func _remove_effect() -> void:
	if _active.is_empty():
		return
	var used_by := _skill_for_effect(_active)
	if not used_by.is_empty():
		_status.text = "技「%s」で使われています。技の効果を外すと削除できます。" % used_by
		return
	var definitions := _definitions()
	definitions.erase(_active)
	if definitions.is_empty():
		scenario.erase("effect_defs")
	_active = ""
	_refresh_list()
	_rebuild()
	edited.emit()


func _skill_for_effect(id: String) -> String:
	for key: String in scenario.get("battle_skills", {}):
		var skill: Dictionary = scenario.battle_skills[key]
		if skill.get("on_hit_effect", "") == id:
			return String(skill.get("name", key))
	return ""


func _refresh_list() -> void:
	var definitions := _definitions()
	var ids := definitions.keys()
	ids.sort()
	_list.clear()
	if _active.is_empty() and not ids.is_empty():
		_active = String(ids[0])
	for id: String in ids:
		var index := _list.add_item("%s（%s）" % [definitions[id].get("name", id), id])
		_list.set_item_metadata(index, id)
		if id == _active:
			_list.select(index)


func _select_effect(index: int) -> void:
	_active = String(_list.get_item_metadata(index))
	_rebuild()


func _rebuild() -> void:
	for child: Node in _form.get_children():
		_form.remove_child(child)
		child.queue_free()
	_remove_button.disabled = _active.is_empty()
	_status.text = "作品と一緒に保存します。命中時に付ける効果は続く秒を 0 より大きくしてください。"
	if _active.is_empty():
		return
	var id := _active
	var definition: Dictionary = EffectData.effects_v2({id: _definitions()[id]})[id]
	_add_text("name", "名前", definition.name)
	_add_text("resist", "耐性の種類（任意）", definition.resist, "例：fire。同じ種類の耐性が効きます。")
	var color := ColorPickerButton.new()
	color.name = "ScenarioEffect_color"
	color.edit_alpha = false
	color.color = Color.from_string(definition.color, Color.WHITE)
	color.custom_minimum_size.y = 28
	color.popup_closed.connect(func(): _set_field("#" + color.color.to_html(false), "color", id))
	_add_row("表示色", color)
	var stack := OptionButton.new()
	stack.name = "ScenarioEffect_stack"
	for text: String in EffectData.STACK_NAMES:
		stack.add_item(text)
	stack.select(EffectData.STACKS.find(definition.stack))
	stack.item_selected.connect(func(index: int): _set_field(EffectData.STACKS[index], "stack", id))
	_add_row("重なり方", stack)
	for key: String in EffectData.NUMBERS:
		var settings: Array = EffectData.NUMBERS[key]
		var input := SpinBox.new()
		input.name = "ScenarioEffect_" + key
		input.min_value = settings[1]
		input.max_value = settings[2]
		input.step = settings[3]
		input.value = definition[key]
		input.value_changed.connect(_write_number.bind(input, key, id))
		_add_row(settings[0], input)
	var fly := CheckBox.new()
	fly.name = "ScenarioEffect_fly_immune"
	fly.text = "地形や効果範囲から受けるときは無効"
	fly.button_pressed = definition.fly_immune
	fly.toggled.connect(_set_field.bind("fly_immune", id))
	_add_row("飛行ユニット", fly)


func _add_text(key: String, label: String, value: String, hint := "") -> void:
	var id := _active
	var input := LineEdit.new()
	input.name = "ScenarioEffect_" + key
	input.text = value
	input.placeholder_text = hint
	input.text_submitted.connect(_write_text.bind(input, key, id))
	input.focus_exited.connect(func(): _write_text(input.text, input, key, id))
	_add_row(label, input)


func _write_text(value: String, input: LineEdit, key: String, id: String) -> void:
	var clean := value.strip_edges()
	if clean.is_empty() and key == "name":
		_status.text = "名前を入力してください。"
		input.text = String(_definitions().get(id, {}).get("name", id))
		return
	input.text = clean
	_set_field(clean, key, id)


func _write_number(value: float, input: SpinBox, key: String, id: String) -> void:
	if key == "duration_sec" and is_zero_approx(value):
		var used_by := _skill_for_effect(id)
		if not used_by.is_empty():
			input.set_value_no_signal(float(_definitions()[id].get(key, 0.0)))
			_status.text = "技「%s」で使われています。続く秒を0にする前に、技の効果を外してください。" % used_by
			return
	_set_field(value, key, id)


func _set_field(value: Variant, key: String, id: String) -> void:
	var definition: Dictionary = _definitions().get(id, {})
	var saved: Variant = int(value) if key == "max_stacks" else value
	var default: Variant = EffectData.EFFECT_DEFAULTS[key]
	if definition.is_empty() or definition.get(key, default) == saved:
		return
	definition[key] = saved
	if key == "name":
		_refresh_list()
	edited.emit()


func _add_row(label: String, input: Control) -> void:
	var title_label := Label.new()
	title_label.text = label
	title_label.custom_minimum_size.x = 205
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.add_child(title_label)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_child(input)
