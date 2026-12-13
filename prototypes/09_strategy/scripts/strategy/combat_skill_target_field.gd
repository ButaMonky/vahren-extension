# 範囲の技（area_burst）・回復の技（ally_heal）の「対象の選び方」（target、#1792 ①・#1836）の欄。
#   補助の技の欄（combat_skill_target_panel.gd）と同じく「選ぶ欄＋当てはまらない手書きは『詳細（データで設定）』」の作り。
#   「今までどおり」は target を書かない（#1792 より前と同じ当たり方・回復の仕方）。
#   「指定する」で欄を出し、既定と同じ値は書かない（基準・形・選び方・人数・役割・自分）。
#   画面で扱うのは 基準・基準の名前・形（円／全体）・半径・選び方・人数・役割・体力の割合・自分（回復だけ）。
#   扇・線・区域の形、人材や兵種の絞り込み、状態の絞り込みなどは「詳細」として、選び直すまで中身を書き換えない。
extends RefCounted

const Skill := preload("res://scripts/combat_skill.gd")
const TargetPanel := preload("combat_skill_target_panel.gd")

const KINDS := ["area_burst", "ally_heal"]
const UNSET := 0
const SET := 1
const DETAIL := 2
const MODE_CHOICES := ["今までどおり（指定しない）", "指定する"]
const DETAIL_LABEL := "詳細（データで設定）"
# [基準, 画面の名前]。範囲の技だけ impact（着弾した地点）が使える。
const BASES := {
	"area_burst": [["impact", "着弾した地点"], ["self", "使う人"], ["person", "人材"], ["mark", "目印（地点・区域・名前の付いた物）"]],
	"ally_heal": [["self", "使う人"], ["person", "人材"], ["mark", "目印（地点・区域・名前の付いた物）"]],
}
const SHAPES := [["circle", "円"], ["all", "全体（距離に関係なく）"]]
const PICKS := [["all", "全員"], ["nearest", "基準から近い順"], ["hp_low", "体力の割合が低い順"],
	["hurt", "減った体力が多い順"], ["random", "くじ（ランダム）"]]
const ROLE_LABELS := {"leader": "隊長", "troop": "兵", "building": "建物"}
# 画面の欄で扱えるキー。ほかのキーがあれば「詳細」。
const FIELD_KEYS := ["base", "base_person", "base_mark", "shape", "radius", "roles", "include_self", "pick", "count", "hp_below"]


# 種類ごとの役割の既定（書かないときの役割）。
static func default_roles(kind: String) -> Array:
	return ["leader", "troop", "building"] if kind == "area_burst" else ["leader", "troop"]


# 画面に出す役割の欄（回復の技は建物を回復しないので出さない）。
static func role_choices(kind: String) -> Array:
	return default_roles(kind)


# target が無ければ UNSET、画面の欄で表せれば SET、表せなければ DETAIL。
static func classify(skill: Dictionary) -> int:
	if not skill.has("target"):
		return UNSET
	var target: Variant = skill.target
	if not target is Dictionary:
		return DETAIL
	var kind := String(skill.get("kind", ""))
	for key: Variant in target:
		if not key is String or not FIELD_KEYS.has(key):
			return DETAIL
	if kind != "ally_heal" and target.has("include_self"):
		return DETAIL
	var base: Variant = target.get("base", Skill.target_defaults(kind).base)
	if not _ids(BASES.get(kind, [])).has(base):
		return DETAIL
	if target.has("base_person") and (base != "person" or not target.base_person is String):
		return DETAIL
	if target.has("base_mark") and (base != "mark" or not target.base_mark is String):
		return DETAIL
	if not _ids(SHAPES).has(target.get("shape", "circle")):
		return DETAIL
	if not _ids(PICKS).has(target.get("pick", "all")):
		return DETAIL
	for key: String in ["radius", "count", "hp_below"]:
		if target.has(key) and not (target[key] is int or target[key] is float):
			return DETAIL
	if target.has("include_self") and not target.include_self is bool:
		return DETAIL
	if target.has("roles"):
		var roles: Variant = target.roles
		if not roles is Array or roles.is_empty():
			return DETAIL
		for role: Variant in roles:
			if not role_choices(kind).has(role):
				return DETAIL
	return SET


static func _ids(rows: Array) -> Array:
	return rows.map(func(row: Array) -> String: return row[0])


# 2列の表（grid）に対象の欄を足す。値を変えるたびに changed を呼ぶ。
static func add_to(grid: GridContainer, skill: Dictionary, persons: Array, effect_catalog: Dictionary,
		changed: Callable) -> void:
	var kind := String(skill.get("kind", ""))
	var defaults := Skill.target_defaults(kind)
	var labels := TargetPanel.person_labels(persons)
	var heal := kind == "ally_heal"
	var rows: Array[Control] = []

	var mode := OptionButton.new()
	mode.name = "SkillTargetMode"
	mode.fit_to_longest_item = false
	mode.clip_text = true
	for i in MODE_CHOICES.size():
		mode.add_item(MODE_CHOICES[i], i)
	mode.add_item(DETAIL_LABEL, DETAIL)
	mode.set_item_disabled(DETAIL, true)
	mode.tooltip_text = ("回復する相手の選び方です。「今までどおり」は射程の中で一番傷の深い味方1人です。" if heal
		else "範囲で当てる相手の選び方です。「今までどおり」は着弾した地点の周りの敵（建物も）全員です。")
	_row(grid, "対象の選び方", mode)

	var base := OptionButton.new()
	base.name = "SkillTargetBase"
	base.fit_to_longest_item = false
	base.clip_text = true
	base.tooltip_text = "どこを中心に選ぶかです。"
	for row: Array in BASES[kind]:
		base.add_item(row[1])
		base.set_item_metadata(base.item_count - 1, row[0])
	rows.append_array(_row(grid, "基準", base))

	var person := OptionButton.new()
	person.name = "SkillTargetBasePerson"
	person.fit_to_longest_item = false
	person.clip_text = true
	person.tooltip_text = "この人材の隊長を中心に選びます。"
	for entry: Dictionary in persons:
		person.add_item(labels[String(entry.id)])
		person.set_item_metadata(person.item_count - 1, String(entry.id))
	var person_rows := _row(grid, "基準の人材", person)

	var mark := LineEdit.new()
	mark.name = "SkillTargetBaseMark"
	mark.placeholder_text = "地点・区域・物の名前"
	mark.tooltip_text = "戦場の地図にある地点・区域、または名前（イベント名）の付いた物の名前です。"
	var mark_rows := _row(grid, "目印の名前", mark)

	var shape := OptionButton.new()
	shape.name = "SkillTargetShape"
	shape.tooltip_text = "円：基準から半径の中。全体：距離に関係なく全員。"
	for row: Array in SHAPES:
		shape.add_item(row[1])
		shape.set_item_metadata(shape.item_count - 1, row[0])
	rows.append_array(_row(grid, "形", shape))

	var radius := SpinBox.new()
	radius.name = "SkillTargetRadius"
	radius.min_value = 0.0
	radius.max_value = 64.0
	radius.step = 0.01
	radius.tooltip_text = ("0 は既定（技の射程）。0.05〜64 マスで決めます。" if heal
		else "0 は既定（範囲の半径）。0.05〜64 マスで決めます。")
	var radius_rows := _row(grid, "半径（マス、0 は既定）", radius)

	var pick := OptionButton.new()
	pick.name = "SkillTargetPick"
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.tooltip_text = "候補の中からどう選ぶかです。全員以外は「人数」まで選びます。"
	for row: Array in PICKS:
		pick.add_item(row[1])
		pick.set_item_metadata(pick.item_count - 1, row[0])
	rows.append_array(_row(grid, "選び方", pick))

	var count := SpinBox.new()
	count.name = "SkillTargetCount"
	count.min_value = 1
	count.max_value = Skill.TARGET_COUNT_MAX
	count.step = 1
	count.tooltip_text = "何人まで選ぶかです。"
	var count_rows := _row(grid, "人数", count)

	var role_box := HBoxContainer.new()
	role_box.name = "SkillTargetRoles"
	var role_checks := {}
	for role: String in role_choices(kind):
		var check := CheckBox.new()
		check.name = "SkillTargetRole_" + role
		check.text = ROLE_LABELS[role]
		role_box.add_child(check)
		role_checks[role] = check
	role_box.tooltip_text = "選ぶ相手の役割です。召喚したものは兵に入ります。1つ以上選びます。"
	rows.append_array(_row(grid, "役割", role_box))

	var hp_below := SpinBox.new()
	hp_below.name = "SkillTargetHpBelow"
	hp_below.min_value = 0.0
	hp_below.max_value = 100.0
	hp_below.step = 1.0
	hp_below.tooltip_text = "体力が最大のこの％以下の人だけを選びます。0 は使いません。"
	rows.append_array(_row(grid, "体力の割合（％以下、0 は使わない）", hp_below))

	var self_check := CheckBox.new()
	self_check.name = "SkillTargetSelf"
	self_check.text = "自分も選ぶ"
	self_check.tooltip_text = "使う人自身も回復の相手に入れます。"
	if heal:
		grid.add_child(self_check)
		var spacer := Control.new()
		grid.add_child(spacer)
		rows.append(self_check)
		rows.append(spacer)

	# 下見の絵は対象の指定を読まない（今までの選び方で描く）ことを知らせる。
	var note := Label.new()
	note.name = "SkillTargetPreviewNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 200
	note.text = "下見の絵は今までの選び方のままです。対象の指定は戦闘で効きます。"
	grid.add_child(note)
	var note_spacer := Control.new()
	grid.add_child(note_spacer)

	var problem := Label.new()
	problem.name = "SkillTargetProblem"
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problem.custom_minimum_size.x = 200
	problem.add_theme_color_override("font_color", Color("#f0b46a"))
	grid.add_child(problem)
	grid.add_child(Control.new())

	# 欄を今の target に合わせる（値を変えたときの信号は出さない）。
	var busy := [false]
	var refresh := func():
		busy[0] = true
		var now := classify(skill)
		mode.select(now)
		var target: Dictionary = skill.target if now == SET else {}
		var at_base := String(target.get("base", defaults.base))
		_select_meta(base, at_base)
		var named := String(target.get("base_person", ""))
		if person.item_count > 0 and person.get_item_metadata(person.item_count - 1) is String \
				and person.is_item_disabled(person.item_count - 1):
			person.remove_item(person.item_count - 1)
		if not named.is_empty() and not labels.has(named):
			person.add_item("%s（作品にいない）" % named)
			person.set_item_metadata(person.item_count - 1, named)
			person.set_item_disabled(person.item_count - 1, true)
		_select_meta(person, named)
		mark.text = String(target.get("base_mark", ""))
		var at_shape := String(target.get("shape", "circle"))
		_select_meta(shape, at_shape)
		radius.value = float(target.get("radius", 0.0))
		var at_pick := String(target.get("pick", "all"))
		_select_meta(pick, at_pick)
		count.value = float(target.get("count", 1))
		var roles: Array = target.get("roles", default_roles(kind))
		for role: String in role_checks:
			role_checks[role].button_pressed = roles.has(role)
		hp_below.value = float(target.get("hp_below", 0.0))
		self_check.button_pressed = target.get("include_self", true) != false
		for control: Control in rows:
			control.visible = now == SET
		note.visible = now != UNSET
		note_spacer.visible = note.visible
		for control: Control in person_rows:
			control.visible = now == SET and at_base == "person"
		for control: Control in mark_rows:
			control.visible = now == SET and at_base == "mark"
		for control: Control in radius_rows:
			control.visible = now == SET and at_shape == "circle"
		for control: Control in count_rows:
			control.visible = now == SET and at_pick != "all"
		if persons.is_empty():
			base.set_item_disabled(_meta_index(base, "person"), true)
		problem.text = ""
		if skill.has("target"):
			var reason := Skill.target_problem(skill.target, skill, effect_catalog)
			if not reason.is_empty():
				problem.text = "対象の指定に誤りがあります：" + reason
		if now == DETAIL:
			mode.tooltip_text = "扇・線・区域の形や、人材・兵種・状態で絞る対象です。データで直します。\nここで選び直すと、欄で作り直すか、指定を外します。"
		busy[0] = false
	refresh.call()

	# 欄の値を target に書く。既定と同じ値は書かない。
	var edit := func(key: String, value: Variant, default_value: Variant):
		if busy[0] or classify(skill) != SET:
			return
		var target: Dictionary = skill.target
		if value == default_value:
			target.erase(key)
		else:
			target[key] = value
		refresh.call()
		changed.call()

	mode.item_selected.connect(func(index: int):
		if busy[0]:
			return
		var choice := mode.get_item_id(index)
		if choice == UNSET:
			skill.erase("target")
		elif choice == SET:
			skill["target"] = {}
		refresh.call()
		changed.call())
	base.item_selected.connect(func(index: int):
		if busy[0] or classify(skill) != SET:
			return
		var target: Dictionary = skill.target
		var chosen := String(base.get_item_metadata(index))
		target.erase("base_person")
		target.erase("base_mark")
		if chosen == defaults.base:
			target.erase("base")
		else:
			target["base"] = chosen
		if chosen == "person":
			target["base_person"] = String(person.get_item_metadata(0)) if person.item_count > 0 else ""
		elif chosen == "mark":
			target["base_mark"] = mark.text.strip_edges()
		refresh.call()
		changed.call())
	person.item_selected.connect(func(index: int):
		edit.call("base_person", String(person.get_item_metadata(index)), null))
	mark.text_changed.connect(func(text: String):
		if busy[0] or classify(skill) != SET:
			return
		skill.target["base_mark"] = text.strip_edges()
		problem.text = ""
		var reason := Skill.target_problem(skill.target, skill, effect_catalog)
		if not reason.is_empty():
			problem.text = "対象の指定に誤りがあります：" + reason
		changed.call())
	shape.item_selected.connect(func(index: int):
		var chosen := String(shape.get_item_metadata(index))
		if chosen == "all" and classify(skill) == SET:
			skill.target.erase("radius")
		edit.call("shape", chosen, "circle"))
	radius.value_changed.connect(func(value: float):
		edit.call("radius", value, 0.0))
	pick.item_selected.connect(func(index: int):
		var chosen := String(pick.get_item_metadata(index))
		if chosen == "all" and classify(skill) == SET:
			skill.target.erase("count")
		edit.call("pick", chosen, "all"))
	count.value_changed.connect(func(value: float):
		edit.call("count", int(value), 1))
	for role: String in role_checks:
		role_checks[role].toggled.connect(func(_pressed: bool):
			if busy[0] or classify(skill) != SET:
				return
			var chosen: Array = []
			for each: String in role_checks:
				if role_checks[each].button_pressed:
					chosen.append(each)
			if chosen.is_empty():
				# 役割は1つ以上。最後の1つは外せない。
				refresh.call()
				return
			edit.call("roles", chosen, default_roles(kind)))
	hp_below.value_changed.connect(func(value: float):
		edit.call("hp_below", value, 0.0))
	self_check.toggled.connect(func(pressed: bool):
		edit.call("include_self", pressed, true))


static func _row(grid: GridContainer, caption: String, field: Control) -> Array[Control]:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	return [label, field]


static func _meta_index(options: OptionButton, value: String) -> int:
	for i in options.item_count:
		if options.get_item_metadata(i) == value:
			return i
	return -1


static func _select_meta(options: OptionButton, value: String) -> void:
	var index := _meta_index(options, value)
	options.select(index)
