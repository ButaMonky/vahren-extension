# 補助の技（ally_buff、#1383 成長⑤c）の右側の欄と、下見の簡単な絵。
#   対象は4種から選ぶ。4種に当てはまらない手書きの target は「詳細（データで設定）」と出し、
#   対象の欄を選び直すまで中身を書き換えない。
extends RefCounted

const Skill := preload("res://scripts/combat_skill.gd")

const DETAIL := -1
const AROUND_ALL := 0
const AROUND_ONE := 1
const NAMED := 2
const EVERYONE := 3
const CHOICES := ["範囲内の味方全員", "範囲内の味方1人（まだかかっていない人を近い順）", "人材を名指し", "範囲に関係なく味方全員"]
const DETAIL_LABEL := "詳細（データで設定）"
const STATUS_NONE := "なし（Luaだけ）"


# 4種のどれか（自分にもかけるかは別の欄なので比べない）。当てはまらなければ DETAIL。
static func classify(target: Variant) -> int:
	if target == null:
		return AROUND_ALL
	if not target is Dictionary:
		return DETAIL
	var rest: Dictionary = target.duplicate(true)
	if rest.get("include_self") is bool:
		rest.erase("include_self")
	var keys := rest.keys()
	keys.sort()
	if rest == {"shape": "circle"}:
		return AROUND_ALL
	if rest == {"shape": "all"}:
		return EVERYONE
	if keys == ["count", "pick", "shape", "skip_affected"] and rest.shape == "circle" and rest.pick == "nearest" \
			and rest.skip_affected is bool and rest.skip_affected and _is_one(rest.count):
		return AROUND_ONE
	if keys == ["persons", "shape"] and rest.shape == "all" and rest.persons is Array and rest.persons.size() == 1 \
			and rest.persons[0] is String and not String(rest.persons[0]).strip_edges().is_empty():
		return NAMED
	return DETAIL


static func _is_one(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == 1.0


# 選んだ種類の target を作る。自分にかけない指定は残す。
static func target_for(choice: int, person: String, include_self: bool) -> Dictionary:
	var made := {}
	match choice:
		AROUND_ALL: made = {"shape": "circle"}
		AROUND_ONE: made = {"shape": "circle", "skip_affected": true, "pick": "nearest", "count": 1}
		NAMED: made = {"shape": "all", "persons": [person]}
		EVERYONE: made = {"shape": "all"}
	if not include_self:
		made["include_self"] = false
	return made


# 下見に出す人材と状態の名前。
static func preview_labels(persons: Array, effect_catalog: Dictionary) -> Dictionary:
	var effects := {}
	for id: Variant in effect_catalog:
		if effect_catalog[id] is Dictionary:
			effects[id] = String(effect_catalog[id].get("name", id))
	return {"persons": person_labels(persons), "effects": effects}


# 同じ名前の人材は ID を添えて見分ける。
static func person_labels(persons: Array) -> Dictionary:
	var counts := {}
	for person: Dictionary in persons:
		var label := String(person.get("name", person.id))
		counts[label] = int(counts.get(label, 0)) + 1
	var labels := {}
	for person: Dictionary in persons:
		var label := String(person.get("name", person.id))
		labels[String(person.id)] = "%s（%s）" % [label, person.id] if counts[label] > 1 else label
	return labels


# 2列の表（grid）に補助の技の欄を足す。値を変えるたびに changed を呼ぶ。
static func add_to(grid: GridContainer, skill: Dictionary, persons: Array, effect_catalog: Dictionary,
		effect_choices: Array[String], changed: Callable) -> void:
	var labels := person_labels(persons)
	var kind := classify(skill.get("target"))

	var target := OptionButton.new()
	target.name = "SkillBuffTarget"
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.fit_to_longest_item = false
	target.clip_text = true
	target.tooltip_text = "だれに状態をかけるかを選びます。"
	for i in CHOICES.size():
		target.add_item(CHOICES[i], i)
	if persons.is_empty():
		target.set_item_disabled(NAMED, true)
	if kind == DETAIL:
		target.add_item(DETAIL_LABEL, CHOICES.size())
		target.set_item_disabled(CHOICES.size(), true)
		target.select(CHOICES.size())
		target.tooltip_text = "扇・目印・Luaで選ぶなどの対象です。データで直します。\nここで選び直すと、4種のどれかに置き換わります。"
	else:
		target.select(kind)
	_row(grid, "対象", target)

	var radius := SpinBox.new()
	radius.name = "SkillBuffRadius"
	radius.min_value = 0.05
	radius.max_value = 20.0
	radius.step = 0.01
	radius.value = float(skill.get("reach", 6.0))
	radius.tooltip_text = "使う人から、このマス数の円の中にいる味方が対象です。"
	var radius_label := _row(grid, "範囲（マス）", radius)

	var person := OptionButton.new()
	person.name = "SkillBuffPerson"
	person.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	person.fit_to_longest_item = false
	person.clip_text = true
	person.tooltip_text = "この人材の隊長だけにかけます。"
	var named_id := ""
	if kind == NAMED:
		named_id = String(skill.target.persons[0])
	for entry: Dictionary in persons:
		person.add_item(labels[String(entry.id)])
		person.set_item_metadata(person.item_count - 1, String(entry.id))
		if String(entry.id) == named_id:
			person.select(person.item_count - 1)
	if not named_id.is_empty() and not labels.has(named_id):
		person.add_item("%s（作品にいない）" % named_id)
		person.set_item_metadata(person.item_count - 1, named_id)
		person.set_item_disabled(person.item_count - 1, true)
		person.select(person.item_count - 1)
	var person_label := _row(grid, "人材", person)

	var status := OptionButton.new()
	status.name = "SkillBuffStatus"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.tooltip_text = "かける状態です。続く時間のある状態から選べます。"
	var current := String(skill.get("status", ""))
	status.add_item(STATUS_NONE)
	status.set_item_metadata(0, "")
	for id: String in effect_choices:
		status.add_item(String(effect_catalog[id].get("name", id)))
		status.set_item_metadata(status.item_count - 1, id)
		if id == current:
			status.select(status.item_count - 1)
	if not current.is_empty() and current not in effect_choices:
		status.add_item("%s（見つからないか、時間が未設定）" % current)
		status.set_item_metadata(status.item_count - 1, current)
		status.set_item_disabled(status.item_count - 1, true)
		status.select(status.item_count - 1)
	_row(grid, "かける状態", status)

	var stacks := SpinBox.new()
	stacks.name = "SkillBuffStacks"
	stacks.min_value = 1
	stacks.max_value = Skill.BUFF_STACKS_MAX
	stacks.step = 1
	stacks.value = int(skill.get("stacks", 1))
	stacks.tooltip_text = "1回にかける重ね数です。"
	_row(grid, "重ね数", stacks)

	var cooldown := SpinBox.new()
	cooldown.name = "SkillBuffCooldown"
	cooldown.min_value = Skill.BUFF_COOLDOWN_MIN
	cooldown.max_value = Skill.BUFF_COOLDOWN_MAX
	cooldown.step = 0.1
	cooldown.value = float(skill.get("cooldown", 10.0))
	cooldown.tooltip_text = "一度使ってから、次に使えるまでの秒です。"
	_row(grid, "待ち時間（秒）", cooldown)

	var self_check := CheckBox.new()
	self_check.name = "SkillBuffSelf"
	self_check.text = "自分にもかける"
	var current_target: Variant = skill.get("target")
	self_check.button_pressed = not (current_target is Dictionary and current_target.get("include_self", true) == false)
	grid.add_child(self_check)
	grid.add_child(Control.new())

	var problem := Label.new()
	problem.name = "SkillBuffProblem"
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problem.custom_minimum_size.x = 200
	problem.add_theme_color_override("font_color", Color("#f0b46a"))
	grid.add_child(problem)
	grid.add_child(Control.new())

	var refresh := func():
		var now := classify(skill.get("target"))
		var around := now == AROUND_ALL or now == AROUND_ONE
		radius.visible = around
		radius_label.visible = around
		person.visible = now == NAMED
		person_label.visible = now == NAMED
		self_check.disabled = now == DETAIL
		problem.text = problem_text(skill, effect_catalog)
	refresh.call()

	target.item_selected.connect(func(index: int):
		var choice := target.get_item_id(index)
		if choice >= CHOICES.size():
			return
		var who := ""
		if choice == NAMED:
			if person.selected < 0 or person.is_item_disabled(person.selected):
				person.select(0)
			who = String(person.get_item_metadata(person.selected))
		skill["target"] = target_for(choice, who, self_check.button_pressed)
		refresh.call()
		changed.call())
	radius.value_changed.connect(func(value: float):
		skill["reach"] = value
		changed.call())
	person.item_selected.connect(func(index: int):
		if classify(skill.get("target")) != NAMED:
			return
		skill.target.persons = [String(person.get_item_metadata(index))]
		changed.call())
	status.item_selected.connect(func(index: int):
		var id := String(status.get_item_metadata(index))
		if id.is_empty():
			skill.erase("status")
		else:
			skill["status"] = id
		refresh.call()
		changed.call())
	stacks.value_changed.connect(func(value: float):
		if int(value) <= 1:
			skill.erase("stacks")
		else:
			skill["stacks"] = int(value)
		changed.call())
	cooldown.value_changed.connect(func(value: float):
		skill["cooldown"] = value
		changed.call())
	self_check.toggled.connect(func(pressed: bool):
		var now := classify(skill.get("target"))
		if now == DETAIL:
			return
		var old_target: Variant = skill.get("target")
		var made: Dictionary = (old_target as Dictionary).duplicate(true) if old_target is Dictionary else {"shape": "circle"}
		if pressed:
			made.erase("include_self")
		else:
			made["include_self"] = false
		skill["target"] = made
		refresh.call()
		changed.call())


static func _row(grid: GridContainer, caption: String, field: Control) -> Label:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	return label


# 保存はできるが戦闘で使えない設定を、やさしい言葉で1つだけ返す。
static func problem_text(skill: Dictionary, effect_catalog: Dictionary) -> String:
	if String(skill.get("status", "")).is_empty() and not skill.has("on_hit_lua"):
		return "かける状態を選ぶか、かけたときのLuaを書いてください。"
	if skill.has("target"):
		var reason := Skill.target_problem(skill.target, skill, effect_catalog)
		if not reason.is_empty():
			return "対象の指定に誤りがあります：" + reason
	return ""


# 下見：範囲の2つは円、全体は「全体」の文字、名指しは人材名だけ。粒子はまだ無い。
#   labels は {"persons": 人材ID→名前, "effects": 状態ID→名前}。
static func draw_preview(canvas: Control, skill: Dictionary, labels: Dictionary) -> void:
	var font := canvas.get_theme_default_font()
	var size := canvas.size
	var kind := classify(skill.get("target"))
	var target: Variant = skill.get("target")
	var with_self: bool = not (target is Dictionary and target.get("include_self", true) == false)
	var caster := Vector2(size.x * 0.5, size.y * 0.5)
	var ally := Color("#73dca1")
	var dim := Color("#49576b")
	var lit := Color("#ffd482")
	match kind:
		AROUND_ALL, AROUND_ONE:
			var reach := float(skill.get("reach", 6.0))
			var ring := minf(size.y * 0.36, size.x * 0.3)
			canvas.draw_circle(caster, ring, Color("#2a3a4d"))
			canvas.draw_arc(caster, ring, 0.0, TAU, 64, Color("#819bb6"), 2.0, true)
			var others := [Vector2(-0.4, -0.35), Vector2(0.55, 0.2), Vector2(-0.2, 0.6), Vector2(1.35, -0.3)]
			var nearest := 0
			for i in others.size():
				var at: Vector2 = caster + others[i] * ring
				var inside: bool = (others[i] as Vector2).length() <= 1.0
				var hit := inside and (kind == AROUND_ALL or i == nearest)
				canvas.draw_circle(at, 6.0, ally if inside else dim, true, -1.0, true)
				if hit:
					canvas.draw_circle(at, 11.0, lit, false, 2.0, true)
			canvas.draw_circle(caster, 7.0, Color("#70a8e2"), true, -1.0, true)
			if with_self and kind == AROUND_ALL:
				canvas.draw_circle(caster, 12.0, lit, false, 2.0, true)
			var line := "範囲 %.2f マスの中の味方全員" % reach if kind == AROUND_ALL \
				else "範囲 %.2f マスの中で、まだかかっていない一番近い1人" % reach
			canvas.draw_string(font, Vector2(12, 19), line)
		EVERYONE:
			canvas.draw_string(font, Vector2(0, size.y * 0.5 + 12), "全体", HORIZONTAL_ALIGNMENT_CENTER, size.x, 34)
			canvas.draw_string(font, Vector2(12, 19), "距離に関係なく、味方全員")
		NAMED:
			var id := String(target.persons[0])
			var who := String(labels.get("persons", {}).get(id, id + "（作品にいない）"))
			canvas.draw_circle(caster + Vector2(0, -14), 8.0, ally, true, -1.0, true)
			canvas.draw_circle(caster + Vector2(0, -14), 13.0, lit, false, 2.0, true)
			canvas.draw_string(font, Vector2(0, caster.y + 22), who, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20)
			canvas.draw_string(font, Vector2(12, 19), "名指しの人材だけ")
		_:
			canvas.draw_string(font, Vector2(12, 19), DETAIL_LABEL)
			canvas.draw_string(font, Vector2(12, 40), "この対象は下見できません。")
	var status := String(skill.get("status", ""))
	var tail := "かける状態：" + (String(labels.get("effects", {}).get(status, status)) if not status.is_empty() else STATUS_NONE)
	canvas.draw_string(font, Vector2(12, size.y - 9), tail)
