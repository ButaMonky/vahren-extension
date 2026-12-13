# 召喚の技の欄「召喚の設定」summon の部品（BATTLE-SUMMON-SKILLS §10、段階 S7 #1767）。
#   兵種を呼ぶ／人材を呼ぶの切り替え、名指しの兵種・人材の一覧（複数、並べ替え）、①〜⑨と grant の欄、⑨ A の限度数の行。
#   欄を直すたびに技の辞書を書き換え、edited を出す。呼ぶものの切り替えなど、技の画面の数の欄も変わるときは
#   layout_changed を出す（技の画面を作り直してもらう）。
#   summon の欄が無い今の召喚の技は、「召喚の設定を使う」を押すまで書き換えない（互換の決まり §1.1）。
#   ランダム・条件で選ぶ部品は作らない（Lua の find_persons・pick_random で書く。作者決定 2026-12-12）。
extends VBoxContainer

signal edited
signal layout_changed

const Skill := preload("res://scripts/combat_skill.gd")
const SQUADS := [["new", "別の部隊で勝手に戦う"], ["join", "使い手の部隊に入る"], ["new_player", "別の部隊でプレイヤーが指示"]]
const SIDES := [["ally", "使い手の味方"], ["enemy", "使い手の敵"], ["neutral", "中立（どちらも攻撃する）"]]
const PLACES := [["caster", "使い手のそば"], ["target", "狙った地点"], ["person", "指定の人材のそば"]]
const FOLLOWS := [["", "自由に動く"], ["caster", "使い手の周りから離れない"], ["person", "指定の人材の周りから離れない"]]
const LIMIT_WHATS := [["uses", "使った回数"], ["spawned", "出た数（合計）"], ["alive", "今いる数"]]
const LIMIT_SPANS := [["battle", "この戦闘の中だけ"], ["forever", "ずっと（戦闘をまたぐ）"]]
const LIMIT_BYS := [["skill", "この技ごと"], ["caster", "使い手ごと"], ["squad", "部隊ごと"], ["side", "陣営ごと"], ["field", "戦場全体"]]

var skill: Dictionary
var unit_defs: Dictionary
var persons: Array
var skills: Dictionary
var _problem: Label


# ★の初期値（§1.1）。新しく作る召喚の技に書く。
static func star() -> Dictionary:
	return {"squad": "new", "vanish_with_caster": true, "seconds": 0, "level": {"percent": 20}, "place": "caster", "side": "ally"}


func _init(p_skill: Dictionary, p_unit_defs: Dictionary, p_persons: Array, p_skills: Dictionary) -> void:
	skill = p_skill
	unit_defs = p_unit_defs
	persons = p_persons
	skills = p_skills
	name = &"SkillSummonPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_rebuild()


func _summon() -> Dictionary:
	return skill.summon


func calls_persons() -> bool:
	return skill.get("summon") is Dictionary and skill.summon.has("persons")


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var caption := Label.new()
	caption.name = &"SkillSummonCaption"
	caption.text = "召喚の設定"
	add_child(caption)
	if not skill.get("summon") is Dictionary:
		var about := Label.new()
		about.name = &"SkillSummonLegacy"
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.text = "今の作り：使い手のそばに、兵種の素の強さで出て、消えません。部隊・陣営・消えるとき・限度数などを決めるには、召喚の設定を使います。"
		add_child(about)
		var use := Button.new()
		use.name = &"SkillSummonUse"
		use.text = "召喚の設定を使う"
		use.pressed.connect(func():
			skill["summon"] = star()
			_changed(true))
		add_child(use)
		return
	add_child(_mode_row())
	add_child(_list_box(calls_persons()))
	var grid := GridContainer.new()
	grid.name = &"SkillSummonOptions"
	grid.columns = 2
	add_child(grid)
	_add_options(grid)
	add_child(_grant_box())
	add_child(_limits_box())
	_problem = Label.new()
	_problem.name = &"SkillSummonProblem"
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_problem)
	_check()


func _changed(layout := false) -> void:
	if layout:
		layout_changed.emit()
	else:
		_check()
	edited.emit()


func _check() -> void:
	if _problem != null:
		_problem.text = Skill.summon_problem(skill)


# ---------- 呼ぶもの（①） ----------
func _mode_row() -> Control:
	var line := HBoxContainer.new()
	var label := Label.new()
	label.text = "呼ぶもの"
	line.add_child(label)
	var mode := OptionButton.new()
	mode.name = &"SkillSummonMode"
	mode.add_item("兵種を呼ぶ")
	mode.add_item("人材を呼ぶ（写し）")
	mode.select(1 if calls_persons() else 0)
	mode.disabled = persons.is_empty() and not calls_persons()
	if mode.disabled:
		mode.tooltip_text = "作品に人材がいないので、人材は呼べません。"
	mode.item_selected.connect(func(index: int): _switch_mode(index == 1))
	line.add_child(mode)
	return line


func _switch_mode(to_persons: bool) -> void:
	var value := _summon()
	if to_persons == calls_persons():
		return
	if to_persons:
		if persons.is_empty():
			return
		value["persons"] = String(persons[0].id)
		value.erase("level")
		skill.erase("unit")
		skill.erase("count")
		skill.alive_cap = maxi(1, int(skill.get("alive_cap", 1)))
	else:
		value.erase("persons")
		value["level"] = {"percent": 20}
		var choices := unit_choices()
		skill.unit = "soldier" if "soldier" in choices else (choices[0] if not choices.is_empty() else "")
		skill.count = 1
		skill.alive_cap = maxi(1, int(skill.get("alive_cap", 1)))
	_changed(true)


# 兵種の選び先（名前の順）。
func unit_choices() -> Array[String]:
	var out: Array[String] = []
	for id: String in unit_defs:
		if Skill.summon_unit_exists(id, unit_defs):
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		return String(unit_defs[a].name).naturalnocasecmp_to(String(unit_defs[b].name)) < 0)
	return out


func _person_name(id: String) -> String:
	for person: Variant in persons:
		if person is Dictionary and String(person.get("id", "")) == id:
			return "%s（%s）" % [String(person.get("name", id)), id]
	return "%s（作品にいない人材）" % id


func _unit_name(id: String) -> String:
	var def: Variant = unit_defs.get(id)
	return "%s（%s）" % [String(def.name), id] if def is Dictionary and def.get("name") is String else "%s（無い兵種）" % id


# 今の並び（1件でも配列で返す）。
func _ids(for_persons: bool) -> Array:
	return Skill.summon_person_ids(skill) if for_persons else Skill.summon_unit_ids(skill)


# 1件なら文字、2件以上なら配列で書く（今の保存の形と同じ）。
func _store(for_persons: bool, ids: Array) -> void:
	var value: Variant = ids[0] if ids.size() == 1 else ids.duplicate()
	if for_persons:
		_summon()["persons"] = value
		skill.alive_cap = maxi(int(skill.get("alive_cap", 1)), ids.size())
	else:
		skill.unit = value


func _list_box(for_persons: bool) -> Control:
	var box := VBoxContainer.new()
	box.name = &"SkillSummonList"
	var ids := _ids(for_persons)
	for i in ids.size():
		var line := HBoxContainer.new()
		line.name = "SkillSummonItem%d" % i
		var label := Label.new()
		label.text = "%d. %s" % [i + 1, _person_name(ids[i]) if for_persons else _unit_name(ids[i])]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		line.add_child(_small("SkillSummonItemUp", "↑", i == 0, _move.bind(for_persons, i, -1)))
		line.add_child(_small("SkillSummonItemDown", "↓", i == ids.size() - 1, _move.bind(for_persons, i, 1)))
		line.add_child(_small("SkillSummonItemRemove", "✕", ids.size() <= 1, _remove.bind(for_persons, i)))
		box.add_child(line)
	var add_line := HBoxContainer.new()
	var pick := OptionButton.new()
	pick.name = &"SkillSummonAddPick"
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if for_persons:
		for person: Variant in persons:
			if person is Dictionary and person.get("id") is String:
				pick.add_item(_person_name(person.id))
				pick.set_item_metadata(pick.item_count - 1, person.id)
	else:
		for id in unit_choices():
			pick.add_item(_unit_name(id))
			pick.set_item_metadata(pick.item_count - 1, id)
	add_line.add_child(pick)
	var full := ids.size() >= Skill.SUMMON_UNIT_LIST_MAX
	var add := _small("SkillSummonAdd", "＋ 足す", full or pick.item_count == 0, func():
		if pick.selected < 0:
			return
		var now := _ids(for_persons)
		now.append(String(pick.get_item_metadata(pick.selected)))
		_store(for_persons, now)
		_changed(true))
	if full:
		add.tooltip_text = "並べられるのは %d 件までです。" % Skill.SUMMON_UNIT_LIST_MAX
	add_line.add_child(add)
	box.add_child(add_line)
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = ("並べた人材を1人ずつ、並べた順に呼びます（重ねて並べると同じ人を2人呼びます）。" if for_persons
		else "並べた兵種を全部、並べた順に、それぞれ「一度に呼ぶ数」ずつ呼びます。ランダムに選ぶ技は Lua の pick_random で書きます。")
	box.add_child(note)
	return box


func _move(for_persons: bool, index: int, step: int) -> void:
	var ids := _ids(for_persons)
	var other := index + step
	if other < 0 or other >= ids.size():
		return
	var held: Variant = ids[index]
	ids[index] = ids[other]
	ids[other] = held
	_store(for_persons, ids)
	_changed(true)


func _remove(for_persons: bool, index: int) -> void:
	var ids := _ids(for_persons)
	if ids.size() <= 1:
		return
	ids.remove_at(index)
	_store(for_persons, ids)
	_changed(true)


# ---------- ②〜⑥・⑧ ----------
func _add_options(grid: GridContainer) -> void:
	var value := _summon()
	var side := _choice(grid, "SkillSummonSide", "陣営", SIDES, String(value.get("side", "ally")))
	var squad := _choice(grid, "SkillSummonSquad", "部隊", SQUADS, String(value.get("squad", "new")))
	squad.disabled = String(value.get("side", "ally")) != "ally"
	squad.tooltip_text = "使い手の部隊に入る・プレイヤーが指示するのは、陣営が使い手の味方のときだけです。" if squad.disabled else ""
	side.item_selected.connect(func(index: int):
		value["side"] = SIDES[index][0]
		if value.side != "ally":
			value["squad"] = "new"
		_changed(true))
	squad.item_selected.connect(func(index: int):
		value["squad"] = SQUADS[index][0]
		_changed())
	var place := _choice(grid, "SkillSummonPlace", "出る場所", PLACES, String(value.get("place", "caster")))
	place.item_selected.connect(func(index: int):
		value["place"] = PLACES[index][0]
		if value.place == "person":
			value["place_person"] = _first_person()
		else:
			value.erase("place_person")
		_changed(true))
	if String(value.get("place", "caster")) == "person":
		var who := _person_choice(grid, "SkillSummonPlacePerson", "そばに出る人材", String(value.get("place_person", "")))
		who.item_selected.connect(func(index: int):
			value["place_person"] = String(who.get_item_metadata(index))
			_changed())
	var follow: Variant = value.get("follow")
	var follow_to := String(follow.get("to", "")) if follow is Dictionary else ""
	var range_pick := _choice(grid, "SkillSummonFollow", "動ける範囲", FOLLOWS, follow_to)
	range_pick.item_selected.connect(func(index: int):
		var to: String = FOLLOWS[index][0]
		if to.is_empty():
			value.erase("follow")
		else:
			var next := {"to": to, "radius": float(follow.get("radius", 3.0)) if follow is Dictionary else 3.0}
			if to == "person":
				next["person"] = String(follow.get("person", _first_person())) if follow is Dictionary else _first_person()
			value["follow"] = next
		_changed(true))
	if follow is Dictionary:
		var radius := _number(grid, "SkillSummonFollowRadius", "離れない範囲（マス）", 1.0, Skill.SUMMON_FOLLOW_RADIUS_MAX, 0.5,
			float(follow.get("radius", 3.0)))
		radius.value_changed.connect(func(v: float):
			follow["radius"] = v
			_changed())
		if follow_to == "person":
			var leader := _person_choice(grid, "SkillSummonFollowPerson", "離れない相手の人材", String(follow.get("person", "")))
			leader.item_selected.connect(func(index: int):
				follow["person"] = String(leader.get_item_metadata(index))
				_changed())
	var vanish_label := Label.new()
	vanish_label.text = "使い手が倒れたら"
	grid.add_child(vanish_label)
	var vanish := CheckBox.new()
	vanish.name = &"SkillSummonVanish"
	vanish.text = "一緒に消える"
	vanish.button_pressed = bool(value.get("vanish_with_caster", true))
	vanish.toggled.connect(func(on: bool):
		value["vanish_with_caster"] = on
		_changed())
	grid.add_child(vanish)
	var seconds := _number(grid, "SkillSummonSeconds", "消えるまで（秒。0 は消えない）", 0.0, Skill.SUMMON_SECONDS_MAX, 1.0,
		float(value.get("seconds", 0)))
	seconds.value_changed.connect(func(v: float):
		value["seconds"] = int(v)
		_changed())
	if calls_persons():
		return
	var level: Dictionary = value.get("level", {"percent": 20})
	var fixed := level.has("fixed")
	var level_mode := _choice(grid, "SkillSummonLevelMode", "強さ",
		[["percent", "使い手のレベルの％"], ["fixed", "決まったレベル"]], "fixed" if fixed else "percent")
	level_mode.item_selected.connect(func(index: int):
		value["level"] = {"fixed": 1} if index == 1 else {"percent": 20}
		_changed(true))
	var level_value := _number(grid, "SkillSummonLevelValue", "レベル" if fixed else "使い手のレベルの何％",
		1.0, 99.0 if fixed else 1000.0, 1.0, float(level.get("fixed", level.get("percent", 20))))
	level_value.value_changed.connect(func(v: float):
		value["level"] = {"fixed": int(v)} if fixed else {"percent": int(v)}
		_changed())


func _first_person() -> String:
	for person: Variant in persons:
		if person is Dictionary and person.get("id") is String:
			return person.id
	return ""


# ---------- grant（呼んだ全員に戦闘中だけ付ける常に効く技） ----------
func _grant_box() -> Control:
	var value := _summon()
	var box := VBoxContainer.new()
	box.name = &"SkillSummonGrant"
	var head := Label.new()
	head.text = "呼んだ全員に付ける技（戦闘中だけ。召喚物には常に効く技だけ付けられます）"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(head)
	var granted: Array = value.get("grant", [])
	for i in granted.size():
		var line := HBoxContainer.new()
		line.name = "SkillSummonGrantItem%d" % i
		var label := Label.new()
		var def: Variant = skills.get(granted[i])
		label.text = "%s（%s）" % [String(def.get("name", granted[i])), granted[i]] if def is Dictionary else "%s（無い技）" % granted[i]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		line.add_child(_small("SkillSummonGrantRemove", "✕", false, func():
			granted.remove_at(i)
			if granted.is_empty():
				value.erase("grant")
			_changed(true)))
		box.add_child(line)
	var add_line := HBoxContainer.new()
	var pick := OptionButton.new()
	pick.name = &"SkillSummonGrantPick"
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id: String in skills:
		var def: Variant = skills[id]
		if def is Dictionary and def.get("kind") == "passive" and not granted.has(id):
			pick.add_item("%s（%s）" % [String(def.get("name", id)), id])
			pick.set_item_metadata(pick.item_count - 1, id)
	add_line.add_child(pick)
	var full := granted.size() >= Skill.SUMMON_GRANT_MAX
	var add := _small("SkillSummonGrantAdd", "＋ 付ける", full or pick.item_count == 0, func():
		if pick.selected < 0:
			return
		var list: Array = value.get("grant", [])
		list.append(String(pick.get_item_metadata(pick.selected)))
		value["grant"] = list
		_changed(true))
	add.tooltip_text = ("付ける技は %d 件までです。" % Skill.SUMMON_GRANT_MAX) if full \
		else ("作品に常に効く技がありません。" if pick.item_count == 0 and granted.is_empty() else "")
	add_line.add_child(add)
	box.add_child(add_line)
	return box


# ---------- ⑨ A 限度数の行 ----------
func _limits_box() -> Control:
	var value := _summon()
	var box := VBoxContainer.new()
	box.name = &"SkillSummonLimits"
	var head := Label.new()
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = "限度数（全部の行を満たすときだけ召喚できます。「同時に場に残る上限」は1行目として数えます。" \
		+ "「ずっと」は戦闘をまたいで人材・勢力・作品全体ごとに数え、人材でない使い手には効きません）"
	box.add_child(head)
	var rows: Array = value.get("limits", [])
	for i in rows.size():
		box.add_child(_limit_row(rows, i))
	var add := _small("SkillSummonLimitAdd", "＋ 限度数を足す", rows.size() >= Skill.SUMMON_LIMIT_ROWS, func():
		var list: Array = value.get("limits", [])
		list.append({"what": "uses", "by": "caster", "max": 3})
		value["limits"] = list
		_changed(true))
	if rows.size() >= Skill.SUMMON_LIMIT_ROWS:
		add.tooltip_text = "限度数は %d 行までです。" % Skill.SUMMON_LIMIT_ROWS
	box.add_child(add)
	return box


func _limit_row(rows: Array, index: int) -> Control:
	var row: Dictionary = rows[index]
	var line := HBoxContainer.new()
	line.name = "SkillSummonLimit%d" % index
	var what := _options("SkillSummonLimitWhat", LIMIT_WHATS, String(row.get("what", "uses")))
	what.item_selected.connect(func(i: int):
		row["what"] = LIMIT_WHATS[i][0]
		# 今いる数は戦闘ごとなので、ずっとと組めない（段階 S6b）。
		if row.what == "alive":
			row.erase("span")
		_changed(true))
	line.add_child(what)
	var by := _options("SkillSummonLimitBy", LIMIT_BYS, String(row.get("by", "caster")))
	by.item_selected.connect(func(i: int):
		row["by"] = LIMIT_BYS[i][0]
		_changed())
	line.add_child(by)
	var span := _options("SkillSummonLimitSpan", LIMIT_SPANS, String(row.get("span", "battle")))
	span.disabled = row.get("what") == "alive"
	span.tooltip_text = "今いる数は戦闘ごとに数えます。" if span.disabled else "ずっと：戦闘をまたいで数え続けます（戦略の保存に残ります）。"
	span.item_selected.connect(func(i: int):
		if LIMIT_SPANS[i][0] == "forever":
			row["span"] = "forever"
		else:
			row.erase("span")
		_changed())
	line.add_child(span)
	if row.get("max") is Dictionary:
		var stat := Label.new()
		stat.name = &"SkillSummonLimitStat"
		stat.text = "上限：能力 %s の %d%%（データで直します）" % [String(row.max.get("stat", "")), int(row.max.get("percent", 100))]
		line.add_child(stat)
	else:
		var cap := SpinBox.new()
		cap.name = &"SkillSummonLimitMax"
		cap.min_value = 0
		cap.max_value = Skill.SUMMON_LIMIT_MAX
		cap.step = 1
		cap.prefix = "上限"
		cap.value = float(row.get("max", 0))
		cap.value_changed.connect(func(v: float):
			row["max"] = int(v)
			_changed())
		line.add_child(cap)
	line.add_child(_small("SkillSummonLimitRemove", "✕", false, func():
		rows.remove_at(index)
		if rows.is_empty():
			_summon().erase("limits")
		_changed(true)))
	return line


# ---------- 小さな部品 ----------
func _small(node_name: String, text: String, disabled: bool, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.disabled = disabled
	button.pressed.connect(action)
	return button


func _options(node_name: String, items: Array, current: String) -> OptionButton:
	var options := OptionButton.new()
	options.name = node_name
	for item: Array in items:
		options.add_item(item[1])
		options.set_item_metadata(options.item_count - 1, item[0])
		if item[0] == current:
			options.select(options.item_count - 1)
	return options


func _choice(grid: GridContainer, node_name: String, caption: String, items: Array, current: String) -> OptionButton:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	var options := _options(node_name, items, current)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(options)
	return options


func _person_choice(grid: GridContainer, node_name: String, caption: String, current: String) -> OptionButton:
	var items: Array = []
	for person: Variant in persons:
		if person is Dictionary and person.get("id") is String:
			items.append([person.id, _person_name(person.id)])
	if not current.is_empty() and not items.any(func(item: Array) -> bool: return item[0] == current):
		items.append([current, _person_name(current)])
	return _choice(grid, node_name, caption, items, current)


func _number(grid: GridContainer, node_name: String, caption: String, low: float, high: float, step: float,
		current: float) -> SpinBox:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	var field := SpinBox.new()
	field.name = node_name
	field.min_value = low
	field.max_value = high
	field.step = step
	field.value = current
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	return field
