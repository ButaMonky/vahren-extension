# 戦略作品に人材を追加し、開始時の所属・配置・兵数を決める。
# 作った人材は、ほかの窓（勢力・兵種）と同じく、打ったその場で作品に入る（#846）。
# 窓の中の「元に戻す／やり直す」（Ctrl+Z／Ctrl+Y）で戻せる。
# 新しい人材だけは、IDと名前を決めて「追加」を押すまで下書きのまま。
extends AcceptDialog

signal edited
signal combat_skill_requested(person_id: String, skill_id: String)

const Author := preload("scenario_authoring.gd")
const Core := preload("core.gd")
const Loader := preload("res://scripts/data_loader.gd")
const STARTER_UNIT := "soldier"

var document: Author

var _core := Core.new()
var _draft := {}
var _loaded_draft := {}
var _pending_dialog: ConfirmationDialog
var _index := -1
var _list: ItemList
var _search: LineEdit
var _name_order: CheckButton
var _filter_message: Label
var _add: Button
var _duplicate: Button
var _discard: Button
var _restore_index := -1   # 下書きをやめたときに戻る人材
var _apply_button: Button
var _combat_skill_button: Button
var _form: GridContainer
var _id: LineEdit
var _name_field: LineEdit
var _faction: OptionButton
var _base: OptionButton
var _troops: SpinBox
var _level: SpinBox
var _cost: SpinBox
var _money: SpinBox
var _merits: SpinBox
var _trust: SpinBox
var _cost_label: Label
var _notice: Label
var _skill_checks := {}
var _undo_button: Button
var _redo_button: Button
# 窓の中の履歴。{"id", "changes": {項目: [前, 後]}, "merge": 続けて打った時にまとめる項目} か {"kind": "add", "person", "index"}
var _undo: Array = []
var _redo: Array = []
const HISTORY_LIMIT := 100


func _ready() -> void:
	title = "人材"
	ok_button_text = "閉じる"
	dialog_hide_on_ok = false
	confirmed.connect(_request_close)
	# 枠の×とEscは標準の窓が非表示にした後、下書きを確認する。
	canceled.connect(_close_from_window)
	_core.rules = Loader.load_json("res://data/strategy/rules.json")
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 690
	add_child(layout)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	layout.add_child(columns)
	var roster := VBoxContainer.new()
	roster.custom_minimum_size.x = 235
	columns.add_child(roster)
	_label(roster, "作った人材")
	_search = LineEdit.new()
	_search.name = &"StrategyPersonSearch"
	_search.placeholder_text = "表示名・IDで検索"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_value: String): _refresh_list())
	roster.add_child(_search)
	_name_order = CheckButton.new()
	_name_order.name = &"StrategyPersonSort"
	_name_order.text = "名前順"
	_name_order.toggled.connect(func(_enabled: bool): _refresh_list())
	roster.add_child(_name_order)
	_list = ItemList.new()
	_list.name = "StrategyPersonList"
	_list.custom_minimum_size.y = 190
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_select_person)
	roster.add_child(_list)
	_filter_message = _label(roster, "")
	_filter_message.name = &"StrategyPersonFilterMessage"
	_filter_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_filter_message.custom_minimum_size.y = 42
	var adders := HBoxContainer.new()
	roster.add_child(adders)
	_add = _button(adders, "人材を追加", &"StrategyPersonAdd", _leave_draft.bind(_begin_draft))
	_duplicate = _button(adders, "複製して追加", &"StrategyPersonDuplicate", _leave_draft.bind(_begin_duplicate))
	_duplicate.tooltip_text = "選んでいる人材の所属・配置・兵種・装備・技を引き継いだ下書きを、別のIDで作ります。"
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(details)
	_form = GridContainer.new()
	_form.columns = 2
	_form.add_theme_constant_override("h_separation", 12)
	details.add_child(_form)
	_id = _line("ID", &"StrategyPersonId", "id")
	_id.tooltip_text = "他の場所から人材を指すための名前です。追加した後は固定します。"
	_name_field = _line("表示名", &"StrategyPersonName", "name")
	_label(_form, "所属勢力")
	_faction = _picker(&"StrategyPersonFaction")
	_faction.item_selected.connect(_choose_faction)
	_label(_form, "初期配置拠点")
	_base = _picker(&"StrategyPersonBase")
	_base.item_selected.connect(_choose_base)
	_base.tooltip_text = "在野の人材は、配置先の拠点を持つ勢力が登用できます。"
	_label(_form, "初期レベル")
	_level = _number(&"StrategyPersonLevel", "level", 1.0)
	_level.max_value = Core.MAX_AUTHORED_PERSON_LEVEL
	_level.tooltip_text = "配下の定員と戦略上の戦力に反映されます。章のLuaから変更できます。"
	_level.value_changed.connect(func(_value: float): _update_troop_limit())
	_label(_form, "最初の兵数")
	_troops = _number(&"StrategyPersonTroops", "troops")
	_troops.suffix = "人"
	_cost_label = _label(_form, "登用費")
	_cost = _number(&"StrategyPersonCost", "cost")
	_cost.suffix = "金"
	_cost.max_value = 1000000
	_cost.allow_greater = true
	_label(_form, "初期所持金")
	_money = _number(&"PersonMoneySpin", "money")
	_money.suffix = "金"
	_money.max_value = Core.MAX_SCRIPTED_FUNDS
	_money.tooltip_text = "この人材が最初に持つお金です。所属する勢力の資金とは別に記録します。"
	_label(_form, "初期戦功")
	_merits = _number(&"PersonMeritsSpin", "merits")
	_merits.max_value = Core.MAX_SCRIPTED_FUNDS
	_merits.tooltip_text = "章のLuaから person_merits(id) で読めます。"
	_label(_form, "初期信用")
	_trust = _number(&"PersonTrustSpin", "trust")
	_trust.max_value = Core.MAX_SCRIPTED_FUNDS
	_trust.tooltip_text = "章のLuaから person_trust(id) で読めます。"
	_add_initial_skill_fields()
	var actions := HBoxContainer.new()
	details.add_child(actions)
	_apply_button = _button(actions, "追加", &"StrategyPersonApply", _apply)
	_discard = _button(actions, "下書きをやめる", &"StrategyPersonDiscard", _discard_draft)
	_discard.tooltip_text = "追加していない下書きを捨て、元の人材の表示に戻ります。"
	_combat_skill_button = _button(actions, "戦闘の技…", &"StrategyPersonCombatSkill", _leave_draft.bind(_open_current_combat_skill))
	_undo_button = _button(actions, "元に戻す", &"StrategyPersonUndo", _change_history.bind(false))
	_undo_button.tooltip_text = "この窓で変えた人材の項目を、ひとつ前に戻します（Ctrl+Z）。"
	_redo_button = _button(actions, "やり直す", &"StrategyPersonRedo", _change_history.bind(true))
	_redo_button.tooltip_text = "元に戻した変更をやり直します（Ctrl+Y）。"
	_notice = _label(details, "")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.y = 42
	_add.disabled = document.data.bases.is_empty()
	_load_person(0 if not document.data.persons.is_empty() else -1)
	_update_duplicate()
	_refresh_list()


# 並べ替えた行から作品の番号を取得し、確認中は元の選択を表示する。
func _select_person(row: int) -> void:
	var index := int(_list.get_item_metadata(row))
	if index == _index:
		return
	_leave_draft(_switch_person.bind(index))


func _switch_person(index: int) -> void:
	_load_person(index)
	_refresh_list()


# 保存済みの人材を、下書きへ読み込む。
func _load_person(index: int) -> void:
	_index = index
	_restore_index = -1
	_draft = document.data.persons[index].duplicate(true) if index >= 0 else {}
	_show_draft()


# IDは使用済みの値を避けて提案し、最初に名前を入力できるようにする。
func _begin_draft() -> void:
	if document.data.bases.is_empty():
		return
	var sequence := 1
	while _id_exists("person_%d" % sequence):
		sequence += 1
	_restore_index = _index if _index >= 0 else _restore_index
	_index = -1
	_list.deselect_all()
	_draft = {"id": "person_%d" % sequence, "name": "新しい人材", "faction": "", "base": "",
		"leader": STARTER_UNIT, "troop": STARTER_UNIT, "troops": 0, "level": 1, "skills": [], "cost": 0}
	_show_draft()
	_refresh_filter_message()
	_name_field.grab_focus()
	_name_field.select_all()


# 選んでいる人材を元に、未使用のIDを持つ下書きを作る。中の配列・辞書はすべて複製し、元と共有しない。
func _begin_duplicate() -> void:
	if _index < 0 or _index >= document.data.persons.size():
		return
	var source: Dictionary = document.data.persons[_index]
	_restore_index = _index
	_draft = source.duplicate(true)
	_draft.id = _unused_copy_id(String(source.get("id", "person")))
	_draft.name = "%s（複製）" % String(source.get("name", source.get("id", "")))
	_index = -1
	_list.deselect_all()
	_show_draft()
	_refresh_filter_message()
	_notice.text = "「%s」を複製した下書きです。名前とIDを直して「追加」を押してください。" % String(source.get("name", source.get("id", "")))
	_name_field.grab_focus()
	_name_field.select_all()


# 元のIDに _2、_3 … を付け、使われていない最初のものを返す。
func _unused_copy_id(base_id: String) -> String:
	var stem := base_id
	var m := RegEx.create_from_string("^(.*)_(\\d+)$").search(base_id)
	if m != null:
		stem = m.get_string(1)
	var n := 2
	while _id_exists("%s_%d" % [stem, n]):
		n += 1
	return "%s_%d" % [stem, n]


# 追加していない下書きを捨てて、元の人材の表示に戻る（作品は変えない）。
func _discard_draft() -> void:
	if _index >= 0:
		return
	var back := _restore_index if _restore_index >= 0 and _restore_index < document.data.persons.size() else (0 if not document.data.persons.is_empty() else -1)
	_restore_index = -1
	_load_person(back)
	_refresh_list()


func _update_duplicate() -> void:
	if _duplicate != null:
		_duplicate.disabled = _index < 0 or document.data.bases.is_empty()
	if _discard != null:
		_discard.visible = _index < 0 and not _draft.is_empty()


# 一覧だけを並べ替え、編集中の人材や未適用の入力は変えない。
func _refresh_list() -> void:
	var people: Array = document.data.persons
	var query := _search.text.strip_edges().to_lower()
	var rows: Array[int] = []
	for index in people.size():
		var person: Dictionary = people[index]
		var id: String = person.get("id", "")
		var label := str(person.get("name", id))
		if query.is_empty() or query in id.to_lower() or query in label.to_lower():
			rows.append(index)
	if _name_order.button_pressed:
		rows.sort_custom(func(a: int, b: int) -> bool:
			var comparison := str(people[a].get("name", "")).naturalnocasecmp_to(
				str(people[b].get("name", "")))
			return a < b if comparison == 0 else comparison < 0
		)
	_list.clear()
	for index in rows:
		var person: Dictionary = people[index]
		var id: String = person.get("id", "")
		var row := _list.add_item("%s（%s）" % [person.get("name", id), id])
		_list.set_item_metadata(row, index)
		if index == _index:
			_list.select(row)
	_add.disabled = document.data.bases.is_empty()
	_refresh_filter_message()


# 絞り込んで隠れたときも、右の編集がどの人材に効くかを示す。
func _refresh_filter_message() -> void:
	var message := "%d人を表示" % _list.item_count if _list.item_count > 0 else "該当する人材がいません。"
	if _index >= 0 and _list.get_selected_items().is_empty():
		message += "\n編集中の人材（%s）は一覧に表示されていません。" % _draft.id
	_filter_message.text = message


# 旧作の初期兵数が通常の補充上限を超えていても、開いて減らさない。
func _show_draft() -> void:
	_form.visible = not _draft.is_empty()
	_apply_button.visible = _form.visible and _index < 0
	if _draft.is_empty():
		_loaded_draft.clear()
		_update_state()
		return
	var current_faction: String = _draft.get("faction", "")
	_faction.clear()
	_option(_faction, "在野（未所属）", "", current_faction)
	for faction: Dictionary in document.data.factions:
		_option(_faction, "%s（%s）" % [faction.get("name", faction.id), faction.id], faction.id, current_faction)
	if _faction.get_selected_metadata() != current_faction:
		_faction.select(-1)
	_id.text = _draft.get("id", "")
	_id.editable = _index < 0
	_name_field.text = _draft.get("name", "")
	var level := int(_draft.get("level", 1))
	_level.set_value_no_signal(1)
	_level.max_value = maxi(level, Core.MAX_AUTHORED_PERSON_LEVEL)
	_level.set_value_no_signal(level)
	_update_troop_limit()
	for id: String in _skill_checks:
		_skill_checks[id].set_pressed_no_signal(id in _draft.get("skills", []))
	_cost.set_value_no_signal(float(_draft.get("cost", 0)))
	_money.set_value_no_signal(float(_draft.get("money", 0)))
	_merits.set_value_no_signal(float(_draft.get("merits", 0)))
	_trust.set_value_no_signal(float(_draft.get("trust", 0)))
	_apply_button.text = "追加" if _index < 0 else "適用"
	_update_base_choices()
	_loaded_draft = _draft.duplicate(true)
	_update_state()


# 戦略で使う技能を、別の「戦闘の技…」と混同しないように初期設定に並べる。
func _add_initial_skill_fields() -> void:
	var catalog: Dictionary = Loader.load_json("res://data/strategy/skills.json")
	_label(_form, "初期の戦略技能")
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_child(row)
	for id: String in catalog:
		var definition: Dictionary = catalog[id]
		var choice := CheckBox.new()
		choice.name = "StrategyPersonSkill_" + id
		choice.text = definition.get("name", id)
		choice.tooltip_text = definition.get("help", "")
		choice.toggled.connect(_change_initial_skill.bind(id))
		_skill_checks[id] = choice
		row.add_child(choice)


# 下書きの技能を一つ変え、古い作品に残っている未知の技能IDは保持する。
func _change_initial_skill(enabled: bool, id: String) -> void:
	var skills: Array = _draft.get("skills", [])
	if enabled:
		if not skills.has(id):
			skills.append(id)
	else:
		skills.erase(id)
	_draft.skills = skills
	_update_troop_limit()
	_commit(["skills"], "")
	_update_state()


# 統率で兵数の上限を変えても、すでに入力・保存されている人数を勝手に切り捨てない。
func _update_troop_limit() -> void:
	var count := int(_draft.get("troops", 0))
	var enough := {"level": int(_draft.get("level", 1)), "skills": _draft.get("skills", [])}
	_troops.set_value_no_signal(0)
	_troops.max_value = maxi(count, _core.max_troops(enough))
	_troops.set_value_no_signal(count)


# 今の拠点が選べるなら保持し、他勢力の拠点になったら選び直してもらう。
func _update_base_choices() -> void:
	var faction: String = _draft.get("faction", "")
	var current_base: String = _draft.get("base", "")
	_base.clear()
	_option(_base, "選んでください", "", "")
	for base: Dictionary in document.data.bases:
		if faction.is_empty() or base.get("owner", "") == faction:
			_option(_base, "%s（%s）" % [base.name, base.id], base.id, current_base)
	_draft.base = _base.get_selected_metadata()
	_cost.visible = faction.is_empty()
	_cost_label.visible = _cost.visible


# 作った人材の勢力を変えた時は、今の拠点がその勢力の物でなければ、その勢力の最初の拠点へ移す
# （すぐ作品に入るので、拠点が空のままにならないようにする）。拠点の無い勢力は選べない。
func _choose_faction(index: int) -> void:
	var faction: String = _faction.get_item_metadata(index)
	if _index >= 0 and not faction.is_empty():
		var choices: Array = document.data.bases.filter(func(b: Dictionary) -> bool: return b.get("owner", "") == faction)
		if choices.is_empty():
			_show_draft()
			_notice.text = "その勢力には拠点がありません。戦略地図で拠点に持ち主を指定してから選んでください。"
			return
		if not choices.any(func(b: Dictionary) -> bool: return b.id == _draft.get("base", "")):
			_draft.base = choices[0].id
	_draft.faction = faction
	_update_base_choices()
	_commit(["faction", "base"], "")
	_update_state()


func _choose_base(index: int) -> void:
	_draft.base = _base.get_item_metadata(index)
	_commit(["base"], "")
	_update_state()


# 作った人材なら、変えた項目をすぐ作品に入れて履歴に残す。下書き（新しい人材）では何もしない。
# merge が前の変更と同じ項目なら、続けて打った文字や数字を 1 つの変更にまとめる。
func _commit(keys: Array, merge: String) -> void:
	if _index < 0 or _index >= document.data.persons.size():
		return
	var saved: Dictionary = document.data.persons[_index]
	var changes := {}
	for key: String in keys:
		var after: Variant = _draft.get(key)
		if key == "name":
			if String(after).strip_edges().is_empty():
				continue  # 空の名前は作品に入れない（入力欄の下で知らせる）
			after = String(after).strip_edges()
		var before: Variant = saved.get(key)
		if before == after:
			continue
		changes[key] = [_copy(before), _copy(after)]
		_set_key(saved, key, after)
		_loaded_draft[key] = _copy(_draft.get(key))
	if changes.is_empty():
		return
	var last: Dictionary = _undo.back() if not _undo.is_empty() else {}
	if not merge.is_empty() and last.get("merge", "") == merge and last.get("id", "") == saved.id and changes.size() == 1 and changes.has(merge):
		last.changes[merge][1] = changes[merge][1]
	else:
		_undo.append({"id": saved.id, "changes": changes, "merge": merge})
		if _undo.size() > HISTORY_LIMIT:
			_undo.pop_front()
	_redo.clear()
	if changes.has("name"):
		_refresh_list()
	edited.emit()


# 入力欄から離れたら、次に同じ欄へ打った物は別の変更にする。
func _end_merge() -> void:
	if not _undo.is_empty():
		_undo.back().merge = ""


static func _copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Array or value is Dictionary else value


static func _set_key(person: Dictionary, key: String, value: Variant) -> void:
	if value == null:
		person.erase(key)
	else:
		person[key] = _copy(value)


func _person_index(id: String) -> int:
	for i in document.data.persons.size():
		if document.data.persons[i].get("id", "") == id:
			return i
	return -1


# 元に戻す（forward = false）・やり直す（true）。下書きを書いている間は使わない。
func _change_history(forward: bool) -> void:
	var source := _redo if forward else _undo
	if source.is_empty():
		return
	if _index < 0 and not _draft.is_empty():
		_notice.text = "新しい人材の下書きを「追加」するか「下書きをやめる」と、元に戻すが使えます。"
		return
	var entry: Dictionary = source.back()
	var show_index := -1
	if entry.get("kind", "") == "add":
		var at := int(entry.index)
		if forward:
			if _person_index(String(entry.person.id)) >= 0:
				_notice.text = "同じIDの人材がいるため、やり直せません。"
				return
			at = mini(at, document.data.persons.size())
			document.data.persons.insert(at, _copy(entry.person))
			show_index = at
		else:
			if at >= document.data.persons.size() or document.data.persons[at].get("id", "") != entry.person.id:
				_notice.text = "追加した人材が見つからないため、元に戻せません。"
				return
			entry.person = _copy(document.data.persons[at])
			document.data.persons.remove_at(at)
			show_index = mini(at, document.data.persons.size() - 1)
	else:
		var at := _person_index(String(entry.id))
		if at < 0:
			_notice.text = "その人材が見つからないため、元に戻せません。"
			return
		var person: Dictionary = document.data.persons[at]
		for key: String in entry.changes:
			_set_key(person, key, entry.changes[key][1 if forward else 0])
		show_index = at
	source.pop_back()
	entry.merge = ""
	(_undo if forward else _redo).append(entry)
	edited.emit()
	_load_person(show_index)
	_refresh_list()
	_notice.text = "やり直しました。" if forward else "元に戻しました。"


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo or not event.is_command_or_control_pressed():
		return
	if event.keycode not in [KEY_Z, KEY_Y]:
		return
	# 文字を打っている欄では、その欄の取り消しを使う（打ち直した文字はすぐ作品に入る）。
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	_change_history(event.keycode == KEY_Y or event.shift_pressed)
	get_viewport().set_input_as_handled()


func _id_exists(candidate: String) -> bool:
	for person: Dictionary in document.data.persons:
		if person.get("id", "") == candidate:
			return true
	return false


# 配置と名前の不足は、適用前に入力欄の近くで知らせる。
func _problem() -> String:
	if _draft.is_empty():
		return "先に戦略地図で拠点を足してください。" if _add.disabled else "人材を追加して、名前と初期配置を決めます。"
	var id: String = _draft.get("id", "")
	if id.is_empty() or id != id.strip_edges():
		return "IDを入力してください。前後には空白を入れません。"
	if _index < 0 and _id_exists(id):
		return "そのIDは別の人材に使われています。"
	if String(_draft.get("name", "")).strip_edges().is_empty():
		return "表示名を入力してください。"
	if _faction.selected < 0:
		return "所属勢力を選び直してください。"
	if _base.item_count < 2:
		return "この勢力の拠点がありません。戦略地図で拠点に持ち主を指定してください。"
	if String(_draft.get("base", "")).is_empty():
		return "開始時にいる拠点を選んでください。"
	return ""


# 新規・複製の下書きだけ、登録する前に別の操作へ進むか確認する。
func _has_pending() -> bool:
	return _index < 0 and _draft != _loaded_draft


func _update_state() -> void:
	_notice.text = _problem()
	_apply_button.disabled = not _notice.text.is_empty()
	_combat_skill_button.disabled = _index < 0
	_combat_skill_button.tooltip_text = "人材を追加すると技を割り当てられます。" if _index < 0 else "この人材を選んだ状態で戦闘の技を開きます。"
	_undo_button.disabled = _undo.is_empty()
	_redo_button.disabled = _redo.is_empty()
	if _has_pending():
		title = "人材　＊未適用"
		_apply_button.add_theme_color_override("font_color", Color("#ffdf93"))
		_apply_button.add_theme_color_override("font_hover_color", Color("#fff3c7"))
		_apply_button.tooltip_text = "未適用の入力を作品へ反映します。"
	else:
		title = "人材"
		_apply_button.remove_theme_color_override("font_color")
		_apply_button.remove_theme_color_override("font_hover_color")
		_apply_button.tooltip_text = ""
	_update_duplicate()


# 適用か破棄を選んだ後は、下書きではなく作品にある人材と技を使う。
func _open_current_combat_skill() -> void:
	if _index < 0:
		return
	var person: Dictionary = document.data.persons[_index]
	combat_skill_requested.emit(person.id, person.get("battle_skill", ""))


# 技の割り当てを作品から読み直し、検索と選択を保ったまま窓を戻す。
func resume_person(person_id: String) -> void:
	for index in document.data.persons.size():
		if document.data.persons[index].id == person_id:
			_switch_person(index)
			break
	show()
	grab_focus()


func _request_close() -> void:
	_leave_draft(queue_free)


# 標準の窓が枠の×やEscを処理した後、確認が必要なときは元の窓を戻す。
func _close_from_window() -> void:
	_commit_number_input()
	_resume_close.call_deferred()


func _resume_close() -> void:
	if is_queued_for_deletion():
		return
	if _has_pending() and not visible:
		show()
	_request_close()


# 入力欄に残っている数値だけを確定する。値を変えた直後の表示は再読込しない。
func _commit_number_input() -> void:
	for field: SpinBox in [_level, _troops, _cost, _money, _merits, _trust]:
		if field.get_line_edit().has_focus():
			field.apply()


# 適用が可能なときだけ、選んだ行や閉じる操作へ続ける。
func _leave_draft(next: Callable) -> void:
	if _pending_dialog != null:
		return
	_commit_number_input()
	if not _has_pending():
		next.call()
		return
	_refresh_list()
	var reason := _problem()
	var prompt := ConfirmationDialog.new()
	prompt.name = &"StrategyPersonPending"
	prompt.title = "人材の未適用の入力"
	prompt.dialog_text = "「%s」に未適用の入力があります。" % _draft.get("name", _draft.id)
	prompt.ok_button_text = "適用して進む"
	prompt.cancel_button_text = "編集を続ける"
	prompt.add_button("変更を捨てる", true, "discard")
	if not reason.is_empty():
		prompt.dialog_text += "\n" + reason
		prompt.get_ok_button().disabled = true
	prompt.confirmed.connect(_finish_pending.bind(next, true))
	prompt.custom_action.connect(func(action: StringName):
		if action == &"discard":
			_finish_pending(next, false))
	prompt.canceled.connect(_dismiss_pending)
	_pending_dialog = prompt
	prompt.popup_exclusive_centered(self)


func _finish_pending(next: Callable, apply_changes: bool) -> void:
	if apply_changes and not _problem().is_empty():
		return
	_dismiss_pending()
	if apply_changes:
		_apply()
	next.call()


func _dismiss_pending() -> void:
	if _pending_dialog == null:
		return
	var prompt := _pending_dialog
	_pending_dialog = null
	prompt.hide()
	prompt.queue_free()


# 作った人材のIDを固定し、既存の技や動きはそのまま引き継ぐ。
func _apply() -> void:
	_commit_number_input()
	if not _problem().is_empty():
		return
	_draft.name = String(_draft.name).strip_edges()
	if _index < 0:
		_index = document.data.persons.size()
		document.data.persons.append(_draft.duplicate(true))
		_restore_index = -1
		_undo.append({"kind": "add", "person": _draft.duplicate(true), "index": _index, "merge": ""})
		_redo.clear()
	else:
		# 技や装備など、別の制作画面が変えた値を以前の写しで戻さない。
		var saved: Dictionary = document.data.persons[_index]
		for key in _draft:
			if _draft[key] != _loaded_draft.get(key):
				saved[key] = _draft[key]
	edited.emit()
	_load_person(_index)
	_refresh_list()
	_notice.text = "人材「%s」を反映しました。" % _draft.name


# 選択肢の表示名とは別に保存用のIDを持つ。
func _option(field: OptionButton, label: String, id: String, current: String) -> void:
	field.add_item(label)
	var index := field.item_count - 1
	field.set_item_metadata(index, id)
	if id == current:
		field.select(index)
	elif index == 0:
		field.select(-1)


func _line(title: String, field_name: StringName, key: String) -> LineEdit:
	_label(_form, title)
	var field := LineEdit.new()
	field.name = field_name
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(func(value: String):
		_draft[key] = value
		_commit([key], key)
		_update_state())
	field.focus_exited.connect(_end_merge)
	_form.add_child(field)
	return field


func _number(field_name: StringName, key: String, minimum := 0.0) -> SpinBox:
	var field := SpinBox.new()
	field.name = field_name
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.step = 1
	field.min_value = minimum
	field.value_changed.connect(func(value: float):
		_draft[key] = int(value)
		_commit([key], key)
		_update_state())
	field.get_line_edit().focus_exited.connect(_end_merge)
	_form.add_child(field)
	return field


func _picker(field_name: StringName) -> OptionButton:
	var field := OptionButton.new()
	field.name = field_name
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.fit_to_longest_item = false
	field.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_form.add_child(field)
	return field


func _button(parent: Container, title: String, button_name: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label
