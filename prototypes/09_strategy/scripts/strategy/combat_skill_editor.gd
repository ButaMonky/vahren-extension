# 戦略シナリオに技を保存し、選んだ人材の攻撃として使う。
extends AcceptDialog

const Skill := preload("res://scripts/combat_skill.gd")

signal edited

var scenario: Dictionary
var _skills: OptionButton
var _people: OptionButton
var _notice: Label
var _settings: VBoxContainer
var _active := ""


class StrikePreview extends Control:
	var skill: Dictionary
	var time := 0.0
	var active: bool:
		get: return time >= skill.hit_start and time <= skill.hit_end

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171e28"))
		var origin := Vector2(44, size.y * 0.5)
		var scale := (size.x - 88.0) / maxf(6.0, float(skill.reach) + float(skill.radius))
		var target := origin + Vector2(float(skill.reach) * scale, 0)
		draw_line(origin, target, Color("#819bb6"), 2.0)
		draw_circle(origin, 7.0, Color("#70a8e2"))
		draw_circle(target, clampf(float(skill.radius) * scale, 4, size.y * 0.4),
			Color("#e89d59") if active else Color("#394b62"))
		draw_circle(target, 3.0, Color.WHITE)
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"攻撃者　・　最大射程の固定点　・　" + ("判定中" if active else ("溜め" if time < skill.hit_start else "硬直")))


func _ready() -> void:
	title = "戦闘の技を作る"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 570
	add_child(layout)
	_skills = OptionButton.new()
	layout.add_child(_skills)
	_skills.item_selected.connect(func(i: int): _show_skill(String(_skills.get_item_metadata(i))))
	_button(layout, "槍突きを追加", _add_spear)
	_settings = VBoxContainer.new()
	layout.add_child(_settings)
	var row := HBoxContainer.new()
	layout.add_child(row)
	_people = OptionButton.new()
	_people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for person: Dictionary in scenario.persons:
		_people.add_item(String(person.get("name", person.id)))
	row.add_child(_people)
	_people.item_selected.connect(func(_i: int): _status())
	_button(row, "選んだ人材に割り当てる", _assign)
	_button(row, "割り当てを外す", _clear)
	_notice = Label.new()
	layout.add_child(_notice)
	_reload()


func _reload() -> void:
	_skills.clear()
	var skills: Dictionary = scenario.get("battle_skills", {})
	for id: String in skills:
		_skills.add_item(skills[id].name)
		_skills.set_item_metadata(_skills.item_count - 1, id)
	if not skills.has(_active):
		_active = skills.keys()[0] if not skills.is_empty() else ""
	if not _active.is_empty():
		_skills.select(skills.keys().find(_active))
	_show_skill(_active)


func _add_spear() -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	var number := 1
	while skills.has("spear_%d" % number):
		number += 1
	_active = "spear_%d" % number
	skills[_active] = Skill.spear("槍突き %d" % number)
	scenario["battle_skills"] = skills
	edited.emit()
	_reload()


func _show_skill(id: String) -> void:
	_active = id
	for child in _settings.get_children():
		_settings.remove_child(child)
		child.queue_free()
	_status()
	if id.is_empty():
		return
	var skill: Dictionary = scenario.battle_skills[id]
	var name_field := LineEdit.new()
	name_field.name = "SkillName"
	name_field.placeholder_text = "技の名前"
	name_field.text = skill.name
	name_field.text_changed.connect(func(value: String):
		skill.name = value
		_skills.set_item_text(_skills.selected, value)
		edited.emit())
	_settings.add_child(name_field)
	var grid := GridContainer.new()
	grid.columns = 2
	_settings.add_child(grid)
	var numbers := {}
	for spec: Array in [
		["reach", "SkillReach", "射程（マス）", 0.05, 20.0],
		["radius", "SkillRadius", "当たりの半径（マス）", 0.05, 8.0],
		["hit_start", "SkillHitStart", "判定開始（秒）", 0.0, 10.0],
		["hit_end", "SkillHitEnd", "判定終了（秒）", 0.01, 10.0],
		["duration", "SkillDuration", "動作の長さ（秒）", 0.01, 10.0],
	]:
		var label := Label.new()
		label.text = spec[2]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.min_value = spec[3]
		field.max_value = spec[4]
		field.step = 0.01
		field.value = skill[spec[0]]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(field)
		numbers[spec[0]] = field
	var preview := StrikePreview.new()
	preview.name = "SkillPreview"
	preview.skill = skill
	preview.custom_minimum_size.y = 104
	_settings.add_child(preview)
	var seek := HSlider.new()
	seek.name = "SkillPreviewTime"
	seek.max_value = skill.duration
	seek.step = 0.01
	seek.tooltip_text = "再生位置を前後に動かす"
	seek.value_changed.connect(func(at: float):
		preview.time = at
		preview.queue_redraw())
	_settings.add_child(seek)
	_limits(numbers, skill)
	for key: String in numbers:
		numbers[key].value_changed.connect(func(value: float):
			skill[key] = value
			_limits(numbers, skill)
			seek.max_value = skill.duration
			preview.queue_redraw()
			edited.emit())


func _limits(fields: Dictionary, skill: Dictionary) -> void:
	fields.hit_start.max_value = maxf(0.0, float(skill.hit_end) - 0.01)
	fields.hit_end.min_value = float(skill.hit_start) + 0.01
	fields.hit_end.max_value = skill.duration
	fields.duration.min_value = skill.hit_end


func _assign() -> void:
	if _people.selected < 0 or _active.is_empty():
		return
	scenario.persons[_people.selected]["battle_skill"] = _active
	edited.emit()
	_status()


func _clear() -> void:
	if _people.selected >= 0 and scenario.persons[_people.selected].erase("battle_skill"):
		edited.emit()
	_status()


func _status() -> void:
	if _people.selected < 0:
		_notice.text = "人材を作ってから技を割り当てます。"
		return
	var id: String = scenario.persons[_people.selected].get("battle_skill", "")
	var skill: Dictionary = scenario.get("battle_skills", {}).get(id, {})
	_notice.text = "現在の攻撃：%s" % skill.get("name", "兵種の既定")


func _button(parent: Container, label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
