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

const STRIKE_FIELDS := [
	["reach", "SkillReach", "射程（マス）", 0.05, 20.0],
	["radius", "SkillRadius", "当たりの半径（マス）", 0.05, 8.0],
	["hit_start", "SkillHitStart", "判定開始（秒）", 0.0, 10.0],
	["hit_end", "SkillHitEnd", "判定終了（秒）", 0.01, 10.0],
	["duration", "SkillDuration", "動作の長さ（秒）", 0.01, 10.0],
]
const HOMING_FIELDS := [
	["reach", "SkillReach", "発射できる射程（マス）", 0.05, 20.0],
	["speed", "SkillShotSpeed", "弾の速さ（マス/秒）", 0.1, 120.0],
	["distance", "SkillShotDistance", "弾が飛べる総距離（マス）", 0.1, 120.0],
]
const AREA_FIELDS := [
	["reach", "SkillReach", "対象を決める射程（マス）", 0.05, 20.0],
	["radius", "SkillRadius", "円の半径（マス）", 0.05, 8.0],
	["windup", "SkillWindup", "発動までの溜め（秒）", 0.01, 10.0],
]
const PREVIEW_TICK_RATE := 30.0

class SkillPreview extends Control:
	var skill: Dictionary
	var time := 0.0
	var active: bool:
		get:
			if skill.kind == "area_burst":
				return floori(time * PREVIEW_TICK_RATE + 0.0001) == area_impact_frame(float(skill.windup))
			return skill.kind == "fixed_strike" and time >= skill.hit_start and time <= skill.hit_end

	# 小数の誤差で発動が遅れないよう、戦闘側と同じ境目で数える。
	static func area_impact_frame(seconds: float) -> int:
		return maxi(1, ceili(seconds * PREVIEW_TICK_RATE - 1e-7))

	# 狙った点と半径は、溜めから発動まで同じ場所に残す。
	func _draw_area(origin: Vector2) -> void:
		var reach := float(skill.reach)
		var radius := float(skill.radius)
		var scale := minf((size.x - 88.0) / (maxf(reach, radius) + radius), (size.y - 34.0) / (2.0 * radius))
		origin.x = maxf(origin.x, 16.0 + (radius - reach) * scale)
		var target := origin + Vector2(reach * scale, 0.0)
		var waiting := floori(time * PREVIEW_TICK_RATE + 0.0001) < area_impact_frame(float(skill.windup))
		var ring := Color("#ffc17c") if waiting or active else Color("#718195")
		draw_dashed_line(origin, target, Color("#718195"), 1.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		draw_circle(target, radius * scale, Color(ring, 0.48 if active else 0.14), true, -1.0, true)
		draw_circle(target, radius * scale, ring, false, 2.0, true)
		draw_line(target - Vector2(4, 0), target + Vector2(4, 0), ring, 1.0)
		draw_line(target - Vector2(0, 4), target + Vector2(0, 4), ring, 1.0)
		var label := "円内の敵に命中" if active else ("中心を固定して溜める" if waiting else "判定終了")
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"%.2f 秒　%s" % [time, label])

	# 静止した相手への下見。実戦では相手が動くたびに弾の向きが変わる。
	func _draw_homing(origin: Vector2) -> void:
		var reach := float(skill.reach)
		var distance := float(skill.distance)
		var step := (size.x - 88.0) / maxf(4.0, maxf(reach, distance))
		var target := origin + Vector2(reach * step, 0)
		var limit := origin + Vector2(distance * step, 0)
		# 戦闘で普段使う毎秒30刻みで、下見の弾も1コマずつ進む。
		var frames := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var traveled := float(frames) * float(skill.speed) / PREVIEW_TICK_RATE
		var contact := maxf(0.0, reach - 0.35)
		draw_dashed_line(origin, limit, Color("#526579"), 2.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		draw_circle(target, 7.0, Color("#e89d59"), false, 2.0)
		draw_line(limit + Vector2(0, -11), limit + Vector2(0, 11), Color("#70839a"), 2.0)
		var status := "発射" if time == 0.0 else "飛行中"
		if frames > 0 and traveled >= contact and contact <= distance:
			status = "命中"
			draw_circle(origin + Vector2(contact * step, 0), 4.0, Color("#ffe59b"))
		elif traveled >= distance:
			status = "飛距離を使い切り消失"
		else:
			draw_circle(origin + Vector2(traveled * step, 0), 4.0, Color("#a9fff1"))
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"静止した相手で下見　%.2f 秒　%s" % [time, status])

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171e28"))
		var origin := Vector2(44, size.y * 0.5)
		match skill.kind:
			"homing_shot":
				_draw_homing(origin)
				return
			"area_burst":
				_draw_area(origin)
				return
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
	var add_row := HBoxContainer.new()
	layout.add_child(add_row)
	_button(add_row, "槍突きを追加", _add_skill.bind("spear", "槍突き", Skill.spear))
	_button(add_row, "追尾弾を追加", _add_skill.bind("homing", "追尾弾", Skill.homing_shot))
	_button(add_row, "範囲技を追加", _add_skill.bind("area", "範囲技", Skill.area_burst))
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


# 作った技に、ほかの技と重ならない参照用の名前を付ける。
func _add_skill(prefix: String, label: String, make: Callable) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	var number := 1
	while skills.has("%s_%d" % [prefix, number]):
		number += 1
	_active = "%s_%d" % [prefix, number]
	skills[_active] = make.call("%s %d" % [label, number])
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
	var strike: bool = skill.kind == "fixed_strike"
	var fields := STRIKE_FIELDS
	match skill.kind:
		"homing_shot": fields = HOMING_FIELDS
		"area_burst": fields = AREA_FIELDS
	for spec: Array in fields:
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
	var preview := SkillPreview.new()
	preview.name = "SkillPreview"
	preview.skill = skill
	preview.custom_minimum_size.y = 104
	_settings.add_child(preview)
	var seek := HSlider.new()
	seek.name = "SkillPreviewTime"
	seek.max_value = _preview_duration(skill)
	seek.step = 0.01
	seek.tooltip_text = "再生位置を前後に動かす"
	seek.value_changed.connect(func(at: float):
		preview.time = at
		preview.queue_redraw())
	_settings.add_child(seek)
	if strike:
		_limits(numbers, skill)
	for key: String in numbers:
		numbers[key].value_changed.connect(func(value: float):
			skill[key] = value
			if strike:
				_limits(numbers, skill)
			seek.max_value = _preview_duration(skill)
			preview.time = seek.value
			preview.queue_redraw()
			edited.emit())


# 弾が消えた後の下見まで時間を進められるようにする。
func _preview_duration(skill: Dictionary) -> float:
	if skill.kind == "homing_shot":
		return minf(float(skill.reach), float(skill.distance)) / float(skill.speed) + 0.1
	if skill.kind == "area_burst":
		return float(SkillPreview.area_impact_frame(float(skill.windup))) / PREVIEW_TICK_RATE + 0.25
	return skill.duration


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
	var selected: Dictionary = scenario.get("battle_skills", {}).get(_active, {})
	var method := Skill.native_method(String(selected.get("kind", "")))
	if not method.is_empty() and not ClassDB.class_has_method("BattleNative", method):
		_notice.text += "\nこの環境の戦闘機能ではこの技を試せません。"


func _button(parent: Container, label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
