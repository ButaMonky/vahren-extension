# 作品に勢力を足し、自分の拠点の中から本拠地を選ぶ。
# 左に勢力の一覧（色の印つき）、右に選んだ勢力の設定を出す。
extends AcceptDialog

signal edited

const Core := preload("core.gd")
const Assets := preload("scenario_assets.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RELATIONS := {"hostile": "敵対", "truce": "停戦", "allied": "同盟"}
const ART := {"flag": ["旗", "Flag"], "crest": ["紋章", "Crest"]}
# 複製で写さない項目。本拠地と指揮役は元の勢力の拠点・人材を指し、player は開始時に決まる値。
const NOT_COPIED := ["capital", "leader_person", "player"]

var document
var _active := 0
var _list: ItemList
var _duplicate: Button
var _playable: Label
var _name_field: LineEdit
var _color: ColorPickerButton
var _capital: OptionButton
var _commander: OptionButton
var _remove: Button
var _notice: Label
var _initiative: SpinBox
var _money: SpinBox
var _neutral: CheckBox
var _dormant: CheckBox
var _description: TextEdit
var _description_count: Label
var _ai_script: LineEdit
var _art_fields := {}
var _relation_target: OptionButton
var _relation: OptionButton
var _showing_identity := false


func _ready() -> void:
	title = "勢力"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var columns := HBoxContainer.new()
	columns.custom_minimum_size = Vector2(1100, 470)
	columns.add_theme_constant_override("separation", 16)
	add_child(columns)
	_build_roster(columns)
	columns.add_child(VSeparator.new())
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(layout)
	_label(layout, "名前")
	_name_field = LineEdit.new()
	_name_field.name = "StrategyFactionName"
	_name_field.text_changed.connect(_rename)
	layout.add_child(_name_field)
	var row := HBoxContainer.new()
	layout.add_child(row)
	_label(row, "地図で使う色")
	_color = ColorPickerButton.new()
	_color.edit_alpha = false
	_color.custom_minimum_size.x = 74
	_color.color_changed.connect(_change_color)
	row.add_child(_color)
	_label(layout, "本拠地")
	_capital = OptionButton.new()
	_capital.name = "StrategyFactionCapital"
	_capital.item_selected.connect(_choose_capital)
	layout.add_child(_capital)
	_label(layout, "最初の指揮役")
	_commander = OptionButton.new()
	_commander.name = "StrategyFactionInitialCommander"
	_commander.tooltip_text = "ゲーム開始時にこの勢力を指揮する人材です。候補に出すには先に人材をこの勢力に所属させます。"
	_commander.item_selected.connect(_choose_commander)
	layout.add_child(_commander)
	_label(layout, "行動順の値")
	_initiative = _number("StrategyFactionInitiative", 0, 999, 1, "毎月の行動の順番を決める値。大きいほど先に動きます。毎月、作品の「ばらつき」の分だけ乱数が足されます。", "initiative")
	layout.add_child(_initiative)
	_label(layout, "初期のお金")
	_money = _number("StrategyFactionMoney", 0, 9999999, 1, "ゲームを始めたときに持っているお金。", "money")
	layout.add_child(_money)
	_neutral = CheckBox.new()
	_neutral.name = "StrategyFactionNeutral"
	_neutral.text = "中立（行動しない・遊ぶ人は選べない）"
	_neutral.tooltip_text = "行動順に入らず、攻めてきません。野盗や留守番の拠点などに使います。"
	_neutral.toggled.connect(func(on: bool): _set_field("neutral", on))
	layout.add_child(_neutral)
	_dormant = CheckBox.new()
	_dormant.name = "StrategyFactionDormant"
	_dormant.text = "休眠（開始時は選べず、章の途中で登場する）"
	_dormant.tooltip_text = "中立ではなく、開始時の拠点を持たない勢力に指定できます。"
	_dormant.toggled.connect(func(on: bool): _set_field("dormant", on))
	layout.add_child(_dormant)
	# 遊べるかは保存する値ではなく、中立・休眠と拠点から決まる。読むだけで見せる。
	_playable = _label(layout, "")
	_playable.name = "StrategyFactionPlayable"
	# 自動の折り返しは開く前の幅0で縦に伸び、窓が画面いっぱいになるので、改行を文に入れる。
	_playable.mouse_filter = Control.MOUSE_FILTER_PASS
	_playable.tooltip_text = "遊ぶ人が勢力を選ぶ画面には、中立でも休眠でもない勢力が出ます。保存する値ではなく、中立・休眠の指定と拠点の持ち主から決まります。"
	_notice = _label(layout, "")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	columns.add_child(VSeparator.new())
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.custom_minimum_size.x = 350.0
	columns.add_child(identity)
	_build_identity(identity)
	_refresh()


# 左の列：勢力の一覧と、足す・複製・削除のボタン（人材・技・装備の画面と同じ形）。
func _build_roster(columns: HBoxContainer) -> void:
	var roster := VBoxContainer.new()
	roster.custom_minimum_size.x = 230
	columns.add_child(roster)
	_label(roster, "作品の勢力")
	_list = ItemList.new()
	_list.name = "StrategyFactionList"
	_list.custom_minimum_size.y = 300
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_select_faction)
	roster.add_child(_list)
	var add := _button(roster, "勢力を足す", _add_faction)
	add.name = "StrategyFactionAdd"
	var actions := HBoxContainer.new()
	roster.add_child(actions)
	_duplicate = _button(actions, "複製", _duplicate_faction)
	_duplicate.name = "StrategyFactionDuplicate"
	_duplicate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duplicate.tooltip_text = "選んだ勢力の色・行動順の値・初期のお金・中立・休眠・旗・紋章・説明を、新しいIDの勢力に写します。拠点・人材・本拠地・指揮役・開始イベント・関係は写しません。"
	_remove = _button(actions, "削除…", _request_remove)
	_remove.name = "StrategyFactionRemove"
	_remove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remove.tooltip_text = "選んだ勢力を作品から消します。拠点・人材・開始イベントで使われている勢力は消せません。"


# 勢力の名前と、選んだ勢力が持っている拠点を表示する。
func _refresh() -> void:
	_list.clear()
	for faction: Dictionary in document.data.factions:
		# 色の印を付けて、地図の色と結びつける。
		var index := _list.add_item(String(faction.name), _swatch(Color(String(faction.get("color", "#888888")))))
		_list.set_item_tooltip(index, "%s（%s）" % [faction.name, faction.id])
	_select_faction(clampi(_active, 0, document.data.factions.size() - 1) if _list.item_count > 0 else -1)


func _select_faction(index: int) -> void:
	_active = index
	if index >= 0:
		_list.select(index)
		_list.ensure_current_is_visible()
	else:
		_list.deselect_all()
	var faction := _faction()
	var editable := not faction.is_empty()
	_show_identity(faction)
	_show_commander(faction)
	_name_field.editable = editable
	_remove.disabled = not editable
	_duplicate.disabled = not editable
	_color.disabled = not editable
	var dormant := bool(faction.get("dormant", false))
	_capital.disabled = not editable or dormant
	for control: Control in [_initiative, _money]:
		(control as SpinBox).editable = editable
	_neutral.disabled = not editable or dormant
	_initiative.set_value_no_signal(float(faction.get("initiative", 50)))
	_money.set_value_no_signal(float(faction.get("money", 0)))
	_neutral.set_pressed_no_signal(bool(faction.get("neutral", false)))
	_dormant.set_pressed_no_signal(dormant)
	_dormant.disabled = not editable or _neutral.button_pressed
	_name_field.text = faction.get("name", "")
	_color.color = Color(String(faction.get("color", "#4877c9")))
	_capital.clear()
	_capital.add_item("指定なし")
	_capital.set_item_metadata(0, "")
	_capital.select(0)
	_playable.text = _playable_text(faction)
	if not editable:
		_notice.text = "最初の勢力を足してください。"
		return
	for base: Dictionary in document.data.bases:
		if base.get("owner", "") == faction.id:
			_capital.add_item("%s（%s）" % [base.name, base.id])
			var i := _capital.item_count - 1
			_capital.set_item_metadata(i, base.id)
			if base.id == faction.get("capital", ""):
				_capital.select(i)
	if dormant:
		_notice.text = "章の自動処理で activate_faction(勢力ID, 本拠地ID) を呼び、同じ処理内で transfer_base で本拠地を渡します。所属を変える人材は transfer_person で移します。"
	else:
		_dormant.disabled = _dormant.disabled or _capital.item_count > 1
		_notice.text = "拠点の「持ち主」でこの勢力を選ぶと、本拠地の候補に出ます。" if _capital.item_count == 1 else ""


# 勢力を選ぶ場面と戦略地図に出す情報を、同じ窓で確認する。
func _build_identity(layout: VBoxContainer) -> void:
	_label(layout, "旗と紋章")
	for key: String in ART:
		var spec: Array = ART[key]
		var row := HBoxContainer.new()
		layout.add_child(row)
		var preview := TextureRect.new()
		preview.custom_minimum_size = Vector2(56, 46)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(preview)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var name_label := _label(details, spec[0])
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var buttons := HBoxContainer.new()
		details.add_child(buttons)
		var pick := _button(buttons, "PNGを選ぶ…", _choose_art.bind(key))
		pick.name = "StrategyFaction%sPick" % spec[1]
		var clear := _button(buttons, "指定を外す", _set_art.bind("", key))
		_art_fields[key] = {"preview": preview, "name": name_label, "pick": pick, "clear": clear}
	layout.add_child(HSeparator.new())
	_label(layout, "説明（勢力を選ぶ画面に出す）")
	_description = TextEdit.new()
	_description.name = &"StrategyFactionDescription"
	_description.custom_minimum_size.y = 98.0
	_description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_description.text_changed.connect(_write_description)
	layout.add_child(_description)
	_description_count = _label(layout, "")
	layout.add_child(HSeparator.new())
	_label(layout, "戦闘の AI ファイル（Lua）")
	_ai_script = LineEdit.new()
	_ai_script.name = &"StrategyFactionAiScript"
	_ai_script.placeholder_text = "例：ai/hold_and_flank.lua（作品フォルダーからの場所）"
	_ai_script.text_changed.connect(_write_ai_script)
	layout.add_child(_ai_script)
	_label(layout, "空なら組み込みの作戦で戦います。拠点の戦闘の設定で、戦いごとに変えることもできます。")
	layout.add_child(HSeparator.new())
	_label(layout, "ゲーム開始時の関係")
	_relation_target = OptionButton.new()
	_relation_target.name = &"StrategyFactionRelationTarget"
	_relation_target.item_selected.connect(func(_index: int): _show_relation())
	layout.add_child(_relation_target)
	_relation = OptionButton.new()
	_relation.name = &"StrategyFactionRelation"
	_relation.tooltip_text = "相手と共通の関係です。同盟では援軍を出せ、停戦では攻め込めません。"
	for key: String in RELATIONS:
		_relation.add_item(RELATIONS[key])
		_relation.set_item_metadata(_relation.item_count - 1, key)
	_relation.item_selected.connect(_choose_relation)
	layout.add_child(_relation)


# 選択を変えるだけで、空の資料や関係を台本に書き足さない。
func _show_identity(faction: Dictionary) -> void:
	_showing_identity = true
	_description.editable = not faction.is_empty()
	_description.text = String(faction.get("description", ""))
	_description_count.text = "%d / 1000文字" % _description.text.length()
	_ai_script.editable = not faction.is_empty()
	_ai_script.text = String(faction.get("ai_script", ""))
	_showing_identity = false
	_show_art(faction)
	var prior: Variant = _relation_target.get_selected_metadata() if _relation_target.selected >= 0 else ""
	_relation_target.clear()
	if not faction.is_empty():
		for other: Dictionary in document.data.factions:
			if other.id == faction.id:
				continue
			_relation_target.add_item(other.name)
			var index := _relation_target.item_count - 1
			_relation_target.set_item_metadata(index, other.id)
			if other.id == prior:
				_relation_target.select(index)
	_relation_target.disabled = _relation_target.item_count == 0
	_show_relation()


# 空にしたら欄ごと消す（欄の無い勢力は組み込みの作戦だけで戦う）。
func _write_ai_script(value: String) -> void:
	if _showing_identity:
		return
	var faction := _faction()
	if faction.is_empty():
		return
	var path := value.strip_edges()
	if path.is_empty():
		faction.erase("ai_script")
	else:
		faction["ai_script"] = path
	edited.emit()


func _write_description() -> void:
	if _showing_identity:
		return
	var faction := _faction()
	if faction.is_empty():
		return
	var value := _description.text
	var too_long := value.length() > 1000
	if too_long:
		value = value.left(1000)
		_showing_identity = true
		_description.text = value
		_description.set_caret_line(_description.get_line_count() - 1)
		_description.set_caret_column(_description.get_line(_description.get_line_count() - 1).length())
		_showing_identity = false
	_description_count.text = "%d / 1000文字" % value.length()
	if too_long:
		_description_count.text += "　先頭の1000文字を残しました。"
	if value.is_empty():
		faction.erase("description")
	else:
		faction["description"] = value
	edited.emit()


func _show_art(faction: Dictionary) -> void:
	for key: String in ART:
		var path := String(faction.get(key, ""))
		var fields: Dictionary = _art_fields[key]
		fields.name.text = "%s　%s" % [ART[key][0], "未設定" if path.is_empty() else path.get_file()]
		fields.name.tooltip_text = path
		fields.preview.texture = Rig.read_image("res://data/strategy/scenario.json", path)
		fields.pick.disabled = faction.is_empty()
		fields.clear.disabled = faction.is_empty() or path.is_empty()


func _choose_art(key: String) -> void:
	var chooser := FileDialog.new()
	chooser.name = &"StrategyFactionArtFile"
	chooser.title = "%sのPNGを選ぶ" % ART[key][0]
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.filters = PackedStringArray(["*.png ; PNG"])
	chooser.file_selected.connect(func(path: String):
		chooser.queue_free()
		_set_art(ProjectSettings.localize_path(path), key))
	chooser.canceled.connect(chooser.queue_free)
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


func _set_art(path: String, key: String) -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	if path.is_empty():
		faction.erase(key)
	else:
		var problem := Assets.new().replacement_problem("image", path)
		if not problem.is_empty():
			_notice.text = problem
			return
		faction[key] = path
	_show_art(faction)
	_notice.text = ""
	edited.emit()


func _show_relation() -> void:
	var faction := _faction()
	var target := String(_relation_target.get_selected_metadata()) if _relation_target.selected >= 0 else ""
	_relation.disabled = target.is_empty()
	var status := "hostile"
	for row: Array in document.data.get("faction_relations", []):
		if (row[0] == faction.get("id") and row[1] == target) or (row[1] == faction.get("id") and row[0] == target):
			status = row[2]
			break
	_relation.select(RELATIONS.keys().find(status))


func _choose_relation(index: int) -> void:
	var faction := _faction()
	if faction.is_empty() or _relation_target.selected < 0:
		return
	var relations: Array = document.data.get("faction_relations", [])
	Core.apply_faction_relations(relations, [[faction.id, _relation_target.get_selected_metadata(), _relation.get_item_metadata(index)]])
	if relations.is_empty():
		document.data.erase("faction_relations")
	else:
		document.data["faction_relations"] = relations
	edited.emit()


# 過去の指定が見つからなくても表示に残し、選び直すまでデータを保持する。
func _show_commander(faction: Dictionary) -> void:
	_commander.clear()
	_commander.disabled = faction.is_empty()
	_commander.add_item("指定なし")
	_commander.set_item_metadata(0, "")
	_commander.select(0)
	if faction.is_empty():
		return
	var current := str(faction.get("leader_person", ""))
	for person: Dictionary in document.data.get("persons", []):
		if person.get("faction", "") != faction.id:
			continue
		_commander.add_item("%s（%s）" % [person.get("name", person.id), person.id])
		var row := _commander.item_count - 1
		_commander.set_item_metadata(row, person.id)
		if person.id == current:
			_commander.select(row)
	if not current.is_empty() and _commander.selected == 0:
		_commander.add_item("要確認（%s）" % current)
		var row := _commander.item_count - 1
		_commander.set_item_metadata(row, current)
		_commander.select(row)
		_commander.set_item_disabled(row, true)


# 既存の指揮役の項目だけを書き換える。指定を外す場合は項目を消す。
func _choose_commander(choice: int) -> void:
	var faction := _faction()
	if faction.is_empty() or _commander.is_item_disabled(choice):
		return
	var id: String = _commander.get_item_metadata(choice)
	if id.is_empty():
		faction.erase("leader_person")
	else:
		faction.leader_person = id
	_show_commander(faction)
	edited.emit()


func _faction() -> Dictionary:
	return document.data.factions[_active] if _active >= 0 else {}


func _add_faction() -> void:
	_active = document.add_faction()
	_refresh()
	_name_field.grab_focus()
	_name_field.select_all()
	edited.emit()


# 遊ぶ人が勢力を選ぶ画面（strategy_main.gd）と同じ決め方で、選べるかと理由を出す。
func _playable_text(faction: Dictionary) -> String:
	if faction.is_empty():
		return ""
	if bool(faction.get("neutral", false)):
		return "遊べる勢力：いいえ\n中立なので、遊ぶ人は選べません。"
	if bool(faction.get("dormant", false)):
		return "遊べる勢力：いいえ（開始時）\n休眠なので、章の途中で登場します。"
	for base: Dictionary in document.data.bases:
		if base.get("owner", "") == faction.id:
			return "遊べる勢力：はい\n遊ぶ人が勢力を選ぶ画面に出ます。"
	return "遊べる勢力：はい（拠点がまだありません）\n遊ぶ人が勢力を選ぶ画面に出ます。"


# 設定だけを写した勢力を一覧の最後に足す。拠点・人材・開始イベント・関係は元の勢力のまま。
func _duplicate_faction() -> void:
	var source := _faction()
	if source.is_empty():
		return
	var copy: Dictionary = source.duplicate(true)
	for key: String in NOT_COPIED:
		copy.erase(key)
	# 「.」で足すと StringName の鍵になるので、文字列の鍵で書く。
	copy["id"] = _copy_id(String(source.id))
	copy["name"] = "%s（複製）" % String(source.name)
	copy["capital"] = ""
	document.data.factions.append(copy)
	_active = document.data.factions.size() - 1
	_refresh()
	_notice.text = "「%s」を複製しました。拠点・人材・本拠地・指揮役・開始イベント・関係は写していません。" % String(source.name)
	_name_field.grab_focus()
	_name_field.select_all()
	edited.emit()


# 元のIDから、ほかの勢力と重ならないIDを作る。
func _copy_id(source: String) -> String:
	var known := {}
	for faction: Dictionary in document.data.factions:
		known[faction.id] = true
	var id := "%s_copy" % source
	var number := 2
	while known.has(id):
		id = "%s_copy_%d" % [source, number]
		number += 1
	return id


func _swatch(value: Color) -> ImageTexture:
	var swatch := Image.create_empty(14, 14, false, Image.FORMAT_RGB8)
	swatch.fill(value)
	return ImageTexture.create_from_image(swatch)


func _rename(value: String) -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	var label := value.strip_edges()
	if label.is_empty():
		_notice.text = "勢力の名前を入力してください。"
		return
	faction.name = label
	_list.set_item_text(_active, label)
	_list.set_item_tooltip(_active, "%s（%s）" % [label, faction.id])
	_notice.text = ""
	edited.emit()


func _change_color(value: Color) -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	faction.color = "#" + value.to_html(false)
	_list.set_item_icon(_active, _swatch(value))
	edited.emit()


func _number(node_name: String, low: float, high: float, step: float, hint: String, key: String) -> SpinBox:
	var box := SpinBox.new()
	box.name = node_name
	box.min_value = low
	box.max_value = high
	# 既存の作品の値を上限で隠さないよう、上限を超える値もそのまま出し・直せるようにする。
	box.allow_greater = true
	box.step = step
	box.tooltip_text = hint
	box.value_changed.connect(func(value: float): _set_field(key, int(value)))
	return box


func _set_field(key: String, value: Variant) -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	if value is bool and not value:
		faction.erase(key)
	else:
		faction[key] = value
	if key in ["neutral", "dormant"]:
		_select_faction(_active)
	edited.emit()


func _choose_capital(choice: int) -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	faction.capital = _capital.get_item_metadata(choice)
	edited.emit()


# 拠点・人材・開始イベントから使われている勢力は外せない。
func _request_remove() -> void:
	var faction := _faction()
	if faction.is_empty():
		return
	var warning := ConfirmationDialog.new()
	warning.title = "勢力を削除"
	warning.ok_button_text = "削除"
	warning.cancel_button_text = "やめる"
	var uses := _uses(String(faction.id))
	var used := "、".join(uses)
	warning.dialog_text = "「%s」を作品から削除しますか？\n%sこの画面では元に戻せません。" % [faction.name,
		("使っている所：%s（使われている間は削除できません）\n" % used) if not uses.is_empty() else ""]
	warning.confirmed.connect(func():
		if document.remove_faction(faction.id):
			_refresh()
			edited.emit()
		else:
			_notice.text = "拠点・人材・開始イベントで使われている勢力は削除できません。"
		warning.queue_free())
	warning.canceled.connect(warning.queue_free)
	add_child(warning)
	warning.popup_centered()


# 勢力を使っている所の件数（拠点の持ち主・人材の所属・開始イベント）。
func _uses(id: String) -> Array[String]:
	var found: Array[String] = []
	var bases: int = document.data.get("bases", []).filter(func(base: Dictionary) -> bool: return base.get("owner", "") == id).size()
	var people: int = document.data.get("persons", []).filter(func(person: Dictionary) -> bool: return person.get("faction", "") == id).size()
	var intro: Variant = document.data.get("intro_events", {})
	if bases > 0:
		found.append("拠点 %d" % bases)
	if people > 0:
		found.append("人材 %d" % people)
	if intro is Dictionary and intro.has(id):
		found.append("開始イベント 1")
	return found


func _button(parent: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 32
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label
