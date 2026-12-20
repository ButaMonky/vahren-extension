# 作品に同梱する効果の定義を編集する。戦闘では通常の効果と同じ計算を使う。
extends AcceptDialog

const EffectData := preload("res://scripts/effect_data.gd")
const Loader := preload("res://scripts/data_loader.gd")
const EffectPeriodLua := preload("res://scripts/effect_period_lua.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")

signal edited

var scenario: Dictionary = {}
var _active := ""
var _list: ItemList
var _form: GridContainer
var _id: LineEdit
var _new_name: LineEdit
var _remove_button: Button
var _confirm: ConfirmationDialog
var _status: Label
var _stock: Dictionary
const STOCK_PREFIX := "stock:"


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
	# 名前から始める。IDは保存用の英字の名前で、空なら名前から自動で決める。
	_new_name = LineEdit.new()
	_new_name.name = "ScenarioEffectNewName"
	_new_name.placeholder_text = "新しい効果の名前（例：灰霧）"
	_new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_name.text_submitted.connect(func(_text: String): _add_effect())
	_new_name.text_changed.connect(func(_text: String): _update_id_hint())
	top.add_child(_new_name)
	_id = LineEdit.new()
	_id.name = "ScenarioEffectId"
	_id.custom_minimum_size.x = 210
	_id.tooltip_text = "保存用のID。小文字の英字で始め、英字・数字・下線を使います。空なら自動で決めます。"
	top.add_child(_id)
	_id.text_submitted.connect(func(_text: String): _add_effect())
	var add := Button.new()
	add.name = "ScenarioEffectAdd"
	add.text = "効果を足す"
	add.tooltip_text = "名前とIDで新しい効果を作ります。"
	add.pressed.connect(_add_effect)
	top.add_child(add)
	_remove_button = Button.new()
	_remove_button.name = "ScenarioEffectRemove"
	_remove_button.text = "選んだ効果を消す"
	_remove_button.pressed.connect(_remove_effect)
	top.add_child(_remove_button)
	_confirm = ConfirmationDialog.new()
	_confirm.name = "ScenarioEffectRemoveConfirm"
	_confirm.title = "効果を消す"
	_confirm.ok_button_text = "消す"
	_confirm.cancel_button_text = "やめる"
	_confirm.confirmed.connect(_erase_active)
	add_child(_confirm)
	_status = Label.new()
	_status.name = "ScenarioEffectStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 折り返す文字の欄は、最初の幅が 0 だと高さを大きく見積もり、窓が画面の下まで伸びる（#842）。幅を決めておく。
	_status.custom_minimum_size.x = 700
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
	_update_id_hint()
	_refresh_list()
	_rebuild()


func _definitions() -> Dictionary:
	return scenario.get("effect_defs", {})


func _taken(id: String) -> bool:
	return _definitions().has(id) or _stock.has(id)


# 名前が英字ならそれを小文字のIDにし、日本語などなら effect_1, effect_2… の空いている番号にする。
func suggest_id(display_name: String) -> String:
	var base := ""
	for character in display_name.strip_edges().to_lower():
		var code := character.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			base += character
		elif character in [" ", "-", "_"] and not base.is_empty() and not base.ends_with("_"):
			base += "_"
	base = base.rstrip("_")
	if base.is_empty() or not EffectData.valid_effect_id(base):
		base = "effect"
		var number := 1
		while _taken("%s_%d" % [base, number]):
			number += 1
		return "%s_%d" % [base, number]
	if not _taken(base):
		return base
	var copy := 2
	while _taken("%s_%d" % [base, copy]):
		copy += 1
	return "%s_%d" % [base, copy]


func _update_id_hint() -> void:
	_id.placeholder_text = "ID（空なら %s）" % suggest_id(_new_name.text)


func _add_effect() -> void:
	var display_name := _new_name.text.strip_edges()
	var id := _id.text.strip_edges()
	if id.is_empty():
		if display_name.is_empty():
			_status.text = "新しい効果の名前を入力してください。"
			_new_name.grab_focus.call_deferred()
			return
		id = suggest_id(display_name)
	if not EffectData.valid_effect_id(id):
		_status.text = "IDは小文字の英字で始め、小文字の英字・数字・下線を使ってください。"
		return
	var definitions := _definitions()
	if definitions.has(id) or _stock.has(id):
		_status.text = "効果「%s」はすでにあります。" % id
		return
	var definition := EffectData.EFFECT_DEFAULTS.duplicate()
	definition.name = display_name if not display_name.is_empty() else id
	definition.duration_sec = 3.0
	definitions[id] = definition
	scenario["effect_defs"] = definitions
	_active = id
	_id.clear()
	_new_name.clear()
	_update_id_hint()
	_refresh_list()
	_rebuild()
	edited.emit()


# 技が参照中の効果を消すと出撃できなくなるので、削除する前に使っている技を示す。
# 使われていなくても、消す前に確認する（地図の効果範囲から使っている場合は効かなくなる）。
func _remove_effect() -> void:
	if _active.is_empty():
		return
	var used_by := _skill_for_effect(_active)
	if not used_by.is_empty():
		_status.text = "技「%s」で使われています。技の効果を外すと削除できます。" % used_by
		return
	var definition: Dictionary = _definitions().get(_active, {})
	_confirm.dialog_text = "効果「%s（%s）」を消しますか？\n地図の効果範囲でこの効果を使っている場合は、その範囲が効かなくなります。\nこの画面では元に戻せません。" % [
		String(definition.get("name", _active)), _active]
	_confirm.popup_centered()


func _erase_active() -> void:
	if _active.is_empty():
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
	var skills: Dictionary = scenario.get("battle_skills", {})
	for key: String in skills:
		var skill: Dictionary = skills[key]
		if skill.get("on_hit_effect", "") == id:
			return String(skill.get("name", key))
	# 既存の命中時効果を優先し、常に効く技の明示された状態IDも保護する。
	for key: String in skills:
		var skill: Dictionary = skills[key]
		var statuses: Variant = skill.get("statuses")
		if skill.get("kind") != "passive" or not statuses is Array:
			continue
		for row: Variant in statuses:
			if row is Dictionary and row.get("id") is String and row.id == id:
				return String(skill.get("name", key))
	return ""


func _refresh_list() -> void:
	var definitions := _definitions()
	var ids := definitions.keys()
	ids.sort()
	_list.clear()
	if _active.is_empty() and not ids.is_empty():
		_active = String(ids[0])
	if _active.is_empty() and not _stock.is_empty():
		_active = STOCK_PREFIX + String(_stock.keys()[0])
	for id: String in ids:
		var index := _list.add_item("%s（%s）" % [definitions[id].get("name", id), id])
		_list.set_item_metadata(index, id)
		if id == _active:
			_list.select(index)
	# 内蔵の効果も見せる（読むだけ。複製して作れる、#842）。
	var header := _list.add_item("― 内蔵の効果（読むだけ）―")
	_list.set_item_disabled(header, true)
	_list.set_item_selectable(header, false)
	_list.set_item_metadata(header, "")
	for id: String in _stock:
		var index := _list.add_item("%s（%s）" % [_stock[id].get("name", id), id])
		_list.set_item_metadata(index, STOCK_PREFIX + id)
		_list.set_item_custom_fg_color(index, Color("#a9b4c2"))
		if STOCK_PREFIX + id == _active:
			_list.select(index)


func _select_effect(index: int) -> void:
	var picked := String(_list.get_item_metadata(index))
	if picked.is_empty():
		return
	_active = picked
	_rebuild()


func _rebuild() -> void:
	for child: Node in _form.get_children():
		_form.remove_child(child)
		child.queue_free()
	_remove_button.disabled = _active.is_empty() or _active.begins_with(STOCK_PREFIX)
	_status.text = "作品と一緒に保存します。命中時に付ける効果は続く秒を 0 より大きくしてください。"
	if _active.is_empty():
		return
	if _active.begins_with(STOCK_PREFIX):
		_show_stock(_active.trim_prefix(STOCK_PREFIX))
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
	color.tooltip_text = "押すと色を選べます。状態にかかったユニットの印や文字の色です。"
	color.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var code := Label.new()
	code.name = "ScenarioEffect_color_code"
	code.text = "#" + color.color.to_html(false)
	code.custom_minimum_size.x = 90
	color.color_changed.connect(func(value: Color): code.text = "#" + value.to_html(false))
	color.popup_closed.connect(func(): _set_field("#" + color.color.to_html(false), "color", id))
	var color_row := HBoxContainer.new()
	color_row.add_child(color)
	color_row.add_child(code)
	var pick := Button.new()
	pick.name = "ScenarioEffect_color_pick"
	pick.text = "選ぶ…"
	pick.pressed.connect(func(): color.get_popup().popup_centered())
	color_row.add_child(pick)
	_add_row("表示色", color_row)
	var stack := OptionButton.new()
	stack.name = "ScenarioEffect_stack"
	for text: String in EffectData.STACK_NAMES:
		stack.add_item(text)
	stack.select(EffectData.STACKS.find(definition.stack))
	stack.item_selected.connect(func(index: int): _set_field(EffectData.STACKS[index], "stack", id))
	_add_row("重なり方", stack)
	for key: String in EffectData.NUMBERS:
		if key == "hp_per_period":
			_add_hp_row(definition, id)
			continue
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
	# 踏みとどまる（#1539 段階 H5b）：倒れる代わりに体力1で残り、この状態が1重減る。外したら欄ごと消す。
	var endure := CheckBox.new()
	endure.name = "ScenarioEffect_endure"
	endure.text = "倒れる代わりに体力1で残る（1重減る）"
	endure.button_pressed = definition.get("endure", false) == true
	endure.toggled.connect(_set_field.bind("endure", id))
	_add_row("踏みとどまる", endure)
	# 狙われない・召喚の上限を足す（BATTLE-SUMMON-SKILLS §3・§1.4 C、段階 S7b #1770）。外したら欄ごと消す。
	var hidden := CheckBox.new()
	hidden.name = "ScenarioEffect_untargetable"
	hidden.text = "敵の狙いと技の的から外れる"
	hidden.button_pressed = definition.get("untargetable", false) == true
	hidden.toggled.connect(_set_field.bind("untargetable", id))
	_add_row("狙われない", hidden)
	_add_summon_limit_rows(id)
	var period := Button.new()
	period.name = &"ScenarioEffectPeriodLua"
	period.text = "Luaを書く…" if String(definition.period_lua).is_empty() else "Luaを編集…"
	period.pressed.connect(_open_period_lua.bind(id))
	_add_row("周期のLua", period)


const SUMMON_LIMIT_WHATS := [["", "どれでも"], ["uses", "使った回数"], ["spawned", "出た数（合計）"], ["alive", "今いる数"]]
const SUMMON_LIMIT_ROWS_MAX := 4


# 召喚の上限を足す（§1.4 C）：[{"add", "what"?, "skill"?}] の行を、足す・直す・消す。空になったら欄ごと消す。
func _add_summon_limit_rows(id: String) -> void:
	var rows: Array = _summon_limit_list(id)
	var box := VBoxContainer.new()
	box.name = "ScenarioEffectSummonLimit"
	for i in rows.size():
		var row: Dictionary = rows[i]
		var line := HBoxContainer.new()
		line.name = "ScenarioEffectSummonLimit%d" % i
		var add := SpinBox.new()
		add.name = "ScenarioEffectSummonLimitAdd"
		add.min_value = -99
		add.max_value = 99
		add.step = 1
		add.prefix = "＋" if float(row.get("add", 1)) >= 0.0 else ""
		add.value = float(row.get("add", 1))
		add.tooltip_text = "限度数に足す数です。負の数で減らします。"
		add.value_changed.connect(func(value: float):
			row.add = int(value)
			add.prefix = "＋" if value >= 0.0 else ""
			_write_summon_limits(id, rows))
		line.add_child(add)
		var what := OptionButton.new()
		what.name = "ScenarioEffectSummonLimitWhat"
		for pair: Array in SUMMON_LIMIT_WHATS:
			what.add_item(pair[1])
			what.set_item_metadata(what.item_count - 1, pair[0])
			if pair[0] == String(row.get("what", "")):
				what.select(what.item_count - 1)
		what.item_selected.connect(func(index: int):
			_set_or_erase(row, "what", String(what.get_item_metadata(index)))
			_write_summon_limits(id, rows))
		line.add_child(what)
		var skill := OptionButton.new()
		skill.name = "ScenarioEffectSummonLimitSkill"
		skill.add_item("どの召喚の技でも")
		skill.set_item_metadata(0, "")
		var skills: Dictionary = scenario.get("battle_skills", {})
		var ids := skills.keys()
		ids.sort()
		for key: Variant in ids:
			if String((skills[key] as Dictionary).get("kind", "")) != "summon_wave" and String(key) != String(row.get("skill", "")):
				continue
			skill.add_item("%s（%s）" % [(skills[key] as Dictionary).get("name", key), key])
			skill.set_item_metadata(skill.item_count - 1, String(key))
			if String(key) == String(row.get("skill", "")):
				skill.select(skill.item_count - 1)
		skill.item_selected.connect(func(index: int):
			_set_or_erase(row, "skill", String(skill.get_item_metadata(index)))
			_write_summon_limits(id, rows))
		line.add_child(skill)
		var remove := Button.new()
		remove.name = "ScenarioEffectSummonLimitRemove"
		remove.text = "消す"
		remove.pressed.connect(func():
			rows.remove_at(i)
			_write_summon_limits(id, rows)
			_rebuild.call_deferred())
		line.add_child(remove)
		box.add_child(line)
	var more := Button.new()
	more.name = "ScenarioEffectSummonLimitMore"
	more.text = "＋ 召喚の上限を足す"
	more.tooltip_text = "この状態にかかっている間、召喚の技の限度数を増やしたり減らしたりします（%d 行まで）。" % SUMMON_LIMIT_ROWS_MAX
	more.disabled = rows.size() >= SUMMON_LIMIT_ROWS_MAX
	more.pressed.connect(func():
		rows.append({"add": 1})
		_write_summon_limits(id, rows)
		_rebuild.call_deferred())
	box.add_child(more)
	_add_row("召喚の上限を足す", box)


func _summon_limit_list(id: String) -> Array:
	var value: Variant = _definitions().get(id, {}).get("summon_limit", [])
	return (value as Array).duplicate(true) if value is Array else []


func _set_or_erase(row: Dictionary, key: String, value: String) -> void:
	if value.is_empty():
		row.erase(key)
	else:
		row[key] = value


func _write_summon_limits(id: String, rows: Array) -> void:
	var definition: Dictionary = _definitions().get(id, {})
	if definition.is_empty():
		return
	if rows.is_empty():
		definition.erase("summon_limit")
	else:
		definition["summon_limit"] = rows.duplicate(true)
	edited.emit()


# 内蔵の効果を読むだけで見せ、［複製して作る］で作品の効果として写す。
func _show_stock(id: String) -> void:
	var definition: Dictionary = _stock.get(id, {})
	_status.text = "内蔵の効果は読むだけです。［複製して作る］で、この作品の効果として写して直せます。"
	var copy := Button.new()
	copy.name = &"ScenarioEffectCopyStock"
	copy.text = "複製して作る"
	copy.tooltip_text = "この効果の値を写した、新しい作品の効果を作ります。"
	copy.pressed.connect(copy_stock.bind(id))
	_add_row("内蔵の効果「%s」" % definition.get("name", id), copy)
	for key: String in ["name", "resist", "color", "stack"]:
		_add_row(key, _read_only(str(definition.get(key, ""))))
	for key: String in EffectData.NUMBERS:
		var settings: Array = EffectData.NUMBERS[key]
		_add_row(settings[0], _read_only(str(definition.get(key, ""))))


func _read_only(text: String) -> Label:
	var label := Label.new()
	label.text = text if not text.is_empty() else "（なし）"
	label.modulate = Color(0.8, 0.84, 0.9)
	return label


# 内蔵の効果を写して、作品の効果として足す。名前は「〜の写し」、IDは空いている名前。
func copy_stock(id: String) -> String:
	var source: Dictionary = _stock.get(id, {})
	if source.is_empty():
		return ""
	var new_id := suggest_id(id)
	var definition := source.duplicate(true)
	definition.name = "%sの写し" % source.get("name", id)
	var definitions := _definitions()
	definitions[new_id] = definition
	scenario["effect_defs"] = definitions
	_active = new_id
	_refresh_list()
	_rebuild()
	_status.text = "内蔵の「%s」を写して「%s（%s）」を作りました。" % [source.get("name", id), definition.name, new_id]
	edited.emit()
	return new_id


func _open_period_lua(id: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "周期のLua"
	dialog.dialog_hide_on_ok = false
	dialog.ok_button_text = "保存"
	dialog.get_ok_button().name = &"ScenarioEffectPeriodSave"
	dialog.add_cancel_button("キャンセル")
	dialog.canceled.connect(dialog.queue_free)
	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(720, 365)
	dialog.add_child(body)
	var help := Label.new()
	help.text = "heal(量) / damage(量) のどちらかと、apply_status(効果ID) を各1回使えます。\n状態の効果IDは、続く時間が0より大きいものを指定します。"
	body.add_child(help)
	var reading := Label.new()
	reading.text = "hp() / max_hp() / effect_stacks() / battle_tick()"
	body.add_child(reading)
	var edit := CodeEdit.new()
	edit.name = &"ScenarioEffectPeriodSource"
	edit.gutters_draw_line_numbers = true
	edit.text = _definitions()[id].get("period_lua", "")
	edit.placeholder_text = "if hp() < max_hp() then heal(3) end"
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(edit)
	preload("lua_author_reference.gd").add_source_button(body, edit, "period")
	var sample := HBoxContainer.new()
	body.add_child(sample)
	var entries := [
		_period_sample(sample, "体力", 60, 0, 100000),
		_period_sample(sample, "最大体力", 100, 1, 100000),
		_period_sample(sample, "重なり", 1, 1, 100),
		_period_sample(sample, "刻み", 30, 0, 1000000),
	]
	var result := Label.new()
	result.name = &"ScenarioEffectPeriodResult"
	result.clip_text = true
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var catalog := Loader.effects_for(scenario)
	var statuses := {}
	for status: String in CombatSkill.on_hit_effect_ids(catalog):
		statuses[status] = catalog[status].get("name", status)
	var run := Button.new()
	run.name = &"ScenarioEffectPeriodTry"
	run.text = "試す"
	run.pressed.connect(func():
		if entries[0].value > entries[1].value:
			result.text = "下見の体力は最大体力以下にしてください。"
			result.tooltip_text = result.text
			return
		var runner := EffectPeriodLua.new()
		var problem := runner.compile(0, edit.text)
		if not problem.is_empty():
			result.text = problem
		else:
			var trial := runner.evaluate(0, entries[0].value, entries[1].value, int(entries[2].value), int(entries[3].value), statuses)
			result.text = _period_trial_text(trial, statuses)
		result.tooltip_text = result.text)
	sample.add_child(run)
	body.add_child(result)
	edit.text_changed.connect(func():
		result.text = ""
		result.tooltip_text = "")
	dialog.confirmed.connect(func():
		if not edit.text.is_empty():
			var problem := EffectPeriodLua.new().compile(0, edit.text)
			if not problem.is_empty():
				result.text = problem
				result.tooltip_text = problem
				return
		_set_field(edit.text, "period_lua", id)
		dialog.queue_free()
		_rebuild())
	add_child(dialog)
	dialog.popup_centered()


# 下見は耐性を加える前の要求を、状態の表示名と保存用IDで示す。
func _period_trial_text(trial: Dictionary, statuses: Dictionary) -> String:
	if not String(trial.problem).is_empty():
		return trial.problem
	var change := float(trial.amount)
	var sign_text := "+" if change > 0.0 else ""
	var summary := "体力 %s%.2f" % [sign_text, change]
	var status: String = trial.get("status", "")
	if not status.is_empty():
		summary += "　状態「%s」 （%s）" % [statuses[status], status]
	return summary


func _period_sample(parent: Container, title_text: String, value: float, minimum: float, maximum: float) -> SpinBox:
	var label := Label.new()
	label.text = title_text
	parent.add_child(label)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value = value
	parent.add_child(field)
	return field


# 保存は今までどおり hp_per_period（負＝ダメージ）。画面では「ダメージ／回復」と正の数で入れる。
const HP_KINDS := ["変化なし", "ダメージ", "回復"]


func _add_hp_row(definition: Dictionary, id: String) -> void:
	var value := float(definition.hp_per_period)
	var kind := OptionButton.new()
	kind.name = "ScenarioEffect_hp_kind"
	for text: String in HP_KINDS:
		kind.add_item(text)
	kind.select(0 if is_zero_approx(value) else (1 if value < 0.0 else 2))
	var amount := SpinBox.new()
	amount.name = "ScenarioEffect_hp_amount"
	var limit: Array = EffectData.NUMBERS.hp_per_period
	amount.min_value = 0.0
	amount.max_value = maxf(absf(limit[1]), absf(limit[2]))
	amount.step = limit[3]
	amount.value = absf(value)
	amount.editable = kind.selected != 0
	amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	amount.tooltip_text = "間隔ごと・1重あたりに減る（ダメージ）か増える（回復）体力の量。"
	var write := func() -> void:
		amount.editable = kind.selected != 0
		var signed := 0.0
		if kind.selected == 1:
			signed = -amount.value
		elif kind.selected == 2:
			signed = amount.value
		_set_field(signed, "hp_per_period", id)
	kind.item_selected.connect(func(_index: int): write.call())
	amount.value_changed.connect(func(_value: float): write.call())
	var row := HBoxContainer.new()
	row.add_child(kind)
	row.add_child(amount)
	_add_row("間隔ごとの体力（1重あたり）", row)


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
	var default: Variant = EffectData.EFFECT_DEFAULTS.get(key, false)
	if definition.is_empty() or definition.get(key, default) == saved:
		return
	if (key == "endure" or key == "untargetable") and saved == false:
		definition.erase(key)
	else:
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
