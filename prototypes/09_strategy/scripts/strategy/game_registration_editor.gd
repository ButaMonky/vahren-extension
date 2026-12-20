# シナリオを作品としてまとめ、ゲーム選択から開ける形で登録する。
extends ConfirmationDialog

signal registered(game_id: String)

const Author := preload("scenario_authoring.gd")
const Package := preload("portable_game.gd")

var _title_field: LineEdit
var _description: TextEdit
var _assets := {}
var _scenario_path: LineEdit
var _scenario_picker: OptionButton
var _remove_button: Button
var _scenario_fields: VBoxContainer
var _scenario_id: LineEdit
var _scenario_name: LineEdit
var _role_rows: VBoxContainer
var _role_requirement: Label
var _problem: Label
var _destination: LineEdit
var _scenarios: Array[Dictionary] = []
var _selected := -1
var _role_inputs: Array[Dictionary] = []
var _exported_path := ""
var _exported_input := []
var _opened_state := ""
var _discard_dialog: ConfirmationDialog
# 完了の窓の［フォルダーを開く］が呼ぶ関数（試験ではOS.shell_openの代わりに差し替える）。引数は絶対パス。
var open_folder: Callable = _default_open_folder
# ［場所をコピー］が呼ぶ関数（試験で差し替え可能）。
var copy_text: Callable = _default_copy_text


func _ready() -> void:
	title = "ゲームを登録"
	ok_button_text = "書き出して登録"
	cancel_button_text = "閉じる"
	dialog_hide_on_ok = false
	get_ok_button().name = "GameRegistrationSubmit"
	confirmed.connect(func(): submit(_destination.text))
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 800
	add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 510
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	scroll.add_child(form)
	_title_field = _text_field(form, "ゲーム名", "GameRegistrationName")
	_label(form, "ゲーム選択に表示する説明")
	_description = TextEdit.new()
	_description.name = "GameRegistrationDescription"
	_description.custom_minimum_size.y = 66
	_description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	form.add_child(_description)
	_assets["background"] = _path_field(form, "ゲーム選択の背景（任意）", "GameRegistrationBackground",
		PackedStringArray(["*.png ; PNG"]))
	_assets["icon"] = _path_field(form, "ゲーム選択のアイコン（任意）", "GameRegistrationIcon",
		PackedStringArray(["*.png ; PNG"]))
	_assets["music_path"] = _path_field(form, "タイトルBGM（任意）", "GameRegistrationMusic",
		PackedStringArray(["*.wav,*.ogg,*.mp3 ; 音声"]))
	form.add_child(HSeparator.new())
	_scenario_path = _path_field(form, "追加する戦略シナリオ", "GameRegistrationScenarioPath",
		PackedStringArray(["*.json ; JSON"]))
	var add := _button(form, "シナリオを追加", "GameRegistrationAddScenario")
	add.pressed.connect(func(): _problem.text = add_scenario(_scenario_path.text))
	_scenario_path.text_submitted.connect(func(path: String): _problem.text = add_scenario(path))
	var selection := HBoxContainer.new()
	form.add_child(selection)
	_scenario_picker = OptionButton.new()
	_scenario_picker.name = "GameRegistrationScenarios"
	_scenario_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scenario_picker.item_selected.connect(select_scenario)
	selection.add_child(_scenario_picker)
	_remove_button = _button(selection, "選んだシナリオを外す", "GameRegistrationRemoveScenario")
	_remove_button.pressed.connect(_remove_scenario)
	_scenario_fields = VBoxContainer.new()
	form.add_child(_scenario_fields)
	_scenario_id = _text_field(_scenario_fields, "シナリオID", "GameRegistrationScenarioId")
	_scenario_name = _text_field(_scenario_fields, "シナリオの表示名", "GameRegistrationScenarioName")
	_label(_scenario_fields, "遊べる勢力・人材だけに役割IDを付けます。別のシナリオと同じ役割にするには、同じIDを入力してください。")
	_role_rows = VBoxContainer.new()
	_scenario_fields.add_child(_role_rows)
	_scenario_name.text_changed.connect(func(_text: String): _refresh_role_requirement())
	layout.add_child(HSeparator.new())
	_role_requirement = _label(layout, "")
	_role_requirement.name = &"GameRegistrationRoleRequirement"
	_role_requirement.tooltip_text = "個別の欄は任意ですが、シナリオごとに役割IDが1つ以上必要です。"
	_destination = _path_field(layout, "書き出す先の親フォルダー", "GameRegistrationDestination", PackedStringArray(), true)
	_problem = _label(layout, "")
	_problem.name = "GameRegistrationProblem"
	_problem.add_theme_color_override("font_color", Color("#ffd29b"))
	_refresh_scenarios(-1)
	_opened_state = _state()
	canceled.connect(_on_close_attempt, CONNECT_DEFERRED)
	close_requested.connect(_on_close_attempt, CONNECT_DEFERRED)


# 作った戦略シナリオを開き、作品で開始できる勢力と人材だけを役割の候補にする。
func add_scenario(path: String) -> String:
	var source := _absolute_path(path)
	if source.is_empty():
		return "シナリオのJSONファイルを選ぶか、絶対パスを入力してください。"
	if _scenarios.any(func(scenario: Dictionary) -> bool: return scenario.source == source):
		return "このシナリオは既に追加されています。"
	var document := Author.new()
	if document.open(source) != OK:
		var detail := "ファイルを開けません。" if document.problem.is_empty() else document.problem
		return "%s\n%s" % [source, detail]
	var rows: Array[Dictionary] = []
	for faction: Dictionary in document.data.factions:
		if not faction.get("neutral", false) and not faction.get("dormant", false):
			rows.append(_local_role(faction, "faction"))
	for person: Dictionary in document.data.persons:
		if person.id in document.data.get("person_starts", []):
			rows.append(_local_role(person, "person"))
	_store_scenario()
	var sequence := _scenarios.size() + 1
	while _scenarios.any(func(scenario: Dictionary) -> bool: return scenario.id == "scenario_%d" % sequence):
		sequence += 1
	_scenarios.append({"id": "scenario_%d" % sequence, "name": document.data.name, "source": source, "rows": rows})
	_scenario_path.clear()
	_refresh_scenarios(_scenarios.size() - 1)
	return ""


# 開いた時点から入力が変わったか比べるため、入力欄の内容をまとめて文字にする。
func _state() -> String:
	_store_scenario()
	var assets := {}
	for key: String in _assets:
		assets[key] = (_assets[key] as LineEdit).text
	return JSON.stringify({"title": _title_field.text, "description": _description.text, "assets": assets,
		"scenario_path": _scenario_path.text, "destination": _destination.text,
		"selected": _selected, "scenarios": _scenarios}, "", true)


# 未登録の変更があるか（開いた時点の写しと比べる）。登録に成功したときは hide() で閉じるので、この確認は通らない。
func has_unregistered_changes() -> bool:
	return _state() != _opened_state


# 「閉じる」・Esc・ウィンドウの×のどれでも通る。変更があれば画面を戻して確認を出す。
func _on_close_attempt() -> void:
	if _discard_dialog != null and is_instance_valid(_discard_dialog):
		return
	if not has_unregistered_changes():
		hide()
		return
	show()
	_discard_dialog = ConfirmationDialog.new()
	_discard_dialog.add_to_group(&"strategy_confirm_dialog")
	_discard_dialog.dialog_text = "登録していない入力があります。入力を破棄して閉じますか？"
	_discard_dialog.ok_button_text = "入力を破棄して閉じる"
	_discard_dialog.cancel_button_text = "編集を続ける"
	_discard_dialog.confirmed.connect(_discard_and_close)
	_discard_dialog.confirmed.connect(_discard_dialog.queue_free)
	_discard_dialog.canceled.connect(_discard_dialog.queue_free)
	add_child(_discard_dialog)
	_discard_dialog.popup_centered()


func _discard_and_close() -> void:
	hide()


func _local_role(person_or_faction: Dictionary, kind: String) -> Dictionary:
	return {"local_id": person_or_faction.id, "local_name": person_or_faction.name,
		"kind": kind, "role_id": "", "role_name": ""}


# 選択を変える前に入力欄の値を保持する。
func _store_scenario() -> void:
	if _selected < 0:
		return
	var scenario: Dictionary = _scenarios[_selected]
	scenario.id = _scenario_id.text.strip_edges()
	scenario.name = _scenario_name.text.strip_edges()
	_scenario_picker.set_item_text(_selected, _scenario_caption(scenario))
	for entry: Dictionary in _role_inputs:
		entry.row.role_id = entry.id_field.text.strip_edges()
		entry.row.role_name = entry.name_field.text.strip_edges()


func select_scenario(index: int) -> void:
	_store_scenario()
	_show_scenario(index)


func _remove_scenario() -> void:
	if _selected < 0:
		return
	var replacement := mini(_selected, _scenarios.size() - 2)
	_scenarios.remove_at(_selected)
	_refresh_scenarios(replacement)
	_problem.text = ""


func _refresh_scenarios(index: int) -> void:
	_scenario_picker.clear()
	for scenario: Dictionary in _scenarios:
		_scenario_picker.add_item(_scenario_caption(scenario))
	_show_scenario(index)


func _scenario_caption(scenario: Dictionary) -> String:
	return "%s（%s）" % [scenario.name, scenario.id] if not scenario.name.is_empty() else scenario.source.get_file()


func _show_scenario(index: int) -> void:
	_selected = index
	_remove_button.disabled = index < 0
	_scenario_picker.disabled = index < 0
	_scenario_fields.visible = index >= 0
	_role_inputs.clear()
	for child: Node in _role_rows.get_children():
		_role_rows.remove_child(child)
		child.queue_free()
	if index < 0:
		_refresh_role_requirement()
		return
	_scenario_picker.select(index)
	var scenario: Dictionary = _scenarios[index]
	_scenario_id.text = scenario.id
	_scenario_name.text = scenario.name
	for entry: Dictionary in scenario.rows:
		var row := HBoxContainer.new()
		_role_rows.add_child(row)
		var caption := "勢力" if entry.kind == "faction" else "人材"
		var local := _label(row, "%s　%s（%s）" % [caption, entry.local_name, entry.local_id])
		local.custom_minimum_size.x = 235
		local.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id_field := _line_edit(row, "GameRegistrationRole_%s_%s" % [entry.kind, entry.local_id])
		id_field.placeholder_text = "役割ID（任意）"
		id_field.text = entry.role_id
		var name_field := _line_edit(row, "GameRegistrationRoleName_%s_%s" % [entry.kind, entry.local_id])
		name_field.placeholder_text = "役割の表示名（任意）"
		name_field.text = entry.role_name
		_role_inputs.append({"row": entry, "id_field": id_field, "name_field": name_field})
		id_field.text_changed.connect(func(_text: String): _refresh_role_requirement())
	_refresh_role_requirement()


# 入力中はデータを書き換えずに、表示している欄と他のシナリオの確定値から案内する。
func _refresh_role_requirement() -> void:
	var missing: Array[String] = []
	for index: int in _scenarios.size():
		var scenario: Dictionary = _scenarios[index]
		var current := index == _selected
		var has_role: bool = _role_inputs.any(func(entry: Dictionary): return not entry.id_field.text.strip_edges().is_empty()) if current \
			else scenario.rows.any(func(row: Dictionary): return not row.role_id.is_empty())
		var caption := _scenario_caption(scenario)
		_scenario_picker.set_item_text(index, caption if has_role else "［役割未入力］" + caption)
		if not has_role:
			var name: String = _scenario_name.text.strip_edges() if current else scenario.name
			missing.append(name.left(30) + "…" if name.length() > 30 else (name if not name.is_empty() else scenario.source.get_file()))
	var requirement := "書き出しにはシナリオごとに、遊べる勢力か人材の役割IDを1つ以上入力してください。"
	if not missing.is_empty():
		requirement += "\n役割IDが未入力：" + "、".join(missing.slice(0, 2))
		if missing.size() > 2:
			requirement += " ほか%d件" % (missing.size() - 2)
	_role_requirement.text = requirement


# 役割を明示的に指定した項目だけをゲームの下書きに含める。
func build_draft() -> Dictionary:
	_store_scenario()
	var game_name := _title_field.text.strip_edges()
	if game_name.is_empty():
		return _draft_problem("ゲーム名を入力してください。")
	if _scenarios.is_empty():
		return _draft_problem("シナリオを1つ以上追加してください。")
	var draft := {"name": game_name, "description": _description.text.strip_edges(), "scenarios": []}
	for key: String in _assets:
		var field: LineEdit = _assets[key]
		var text := field.text.strip_edges()
		draft[key] = _absolute_path(text)
		if not text.is_empty() and draft[key].is_empty():
			return _draft_problem("%sの場所は絶対パスで入力してください。" % field.tooltip_text)
	var roles := {}
	var explicit_names := {}
	var scenario_ids := {}
	for scenario: Dictionary in _scenarios:
		if scenario.id.is_empty() or scenario.name.is_empty():
			return _draft_problem("シナリオごとにIDと表示名を入力してください。")
		if scenario_ids.has(scenario.id):
			return _draft_problem("シナリオID「%s」が重複しています。" % scenario.id)
		scenario_ids[scenario.id] = true
		var mapped := {"id": scenario.id, "name": scenario.name, "source": scenario.source, "factions": {}, "persons": {}}
		var used := {}
		for row: Dictionary in scenario.rows:
			var id: String = row.role_id
			if id.is_empty():
				continue
			if used.has(id):
				return _draft_problem("シナリオ「%s」で役割ID「%s」が重複しています。" % [scenario.name, id])
			used[id] = true
			if roles.has(id) and roles[id].kind != row.kind:
				return _draft_problem("役割ID「%s」は勢力と人材の両方には使えません。" % id)
			var role: Dictionary = roles.get_or_add(id, {"id": id, "name": row.local_name, "kind": row.kind})
			if not row.role_name.is_empty():
				if explicit_names.has(id) and explicit_names[id] != row.role_name:
					return _draft_problem("役割ID「%s」の表示名をシナリオ間でそろえてください。" % id)
				explicit_names[id] = row.role_name
				role.name = row.role_name
			mapped["factions" if row.kind == "faction" else "persons"][id] = row.local_id
		if used.is_empty():
			return _draft_problem("シナリオ「%s」で遊べる勢力か人材に役割IDを付けてください。" % scenario.name)
		draft.scenarios.append(mapped)
	draft["factions"] = roles.values()
	return {"problem": "", "draft": draft}


func _draft_problem(message: String) -> Dictionary:
	return {"problem": message, "draft": {}}


# 登録に失敗した場合は書き出したファイルを残し、設定が同じなら再登録する。
func submit(parent: String) -> bool:
	var result := build_draft()
	if not result.problem.is_empty():
		_problem.text = result.problem
		return false
	var directory := _absolute_path(parent)
	if directory.is_empty():
		_problem.text = "書き出す先の親フォルダーを選んでください。"
		return false
	var input := [directory, result.draft]
	if _exported_path.is_empty() or _exported_input != input:
		var exported: Dictionary = Package.export_game(directory, result.draft)
		if not exported.problem.is_empty():
			_problem.text = exported.problem
			return false
		_exported_path = exported.path
		_exported_input = input
	var installed: Dictionary = Package.register(_exported_path)
	if not installed.problem.is_empty():
		_problem.text = "%s\n書き出し先：%s" % [installed.problem, _exported_path]
		return false
	_problem.text = ""
	var done_path := _exported_path
	# 成功したら次の書き出しは別のフォルダーに作る（失敗後の再試行だけが同じフォルダーを使う）。
	_exported_path = ""
	_exported_input = []
	hide()
	_show_done(String(result.draft.get("name", "")), done_path)
	registered.emit(String(installed.game.id))
	return true


# 書き出し成功後の完了の窓。この画面が閉じても見えるよう、親（無ければ自分）の子にする。
func _show_done(game_name: String, game_json: String) -> void:
	var folder := game_json.get_base_dir()
	var done := AcceptDialog.new()
	done.name = "GameRegistrationDone"
	done.title = "書き出しました"
	done.ok_button_text = "閉じる"
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 640
	done.add_child(box)
	var text := Label.new()
	text.name = "GameRegistrationDoneText"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text = "「%s」を書き出して登録しました。\n\n今回作ったフォルダー：\n%s\n\n友達に渡すときは、このフォルダーを丸ごと渡してください。受け取った人は、中の game.json を［ゲームを登録］で選びます。" % [game_name, folder]
	box.add_child(text)
	var row := HBoxContainer.new()
	box.add_child(row)
	var open_button := Button.new()
	open_button.name = "GameRegistrationDoneOpen"
	open_button.text = "フォルダーを開く"
	open_button.pressed.connect(_on_done_open.bind(folder))
	row.add_child(open_button)
	var copy_button := Button.new()
	copy_button.name = "GameRegistrationDoneCopy"
	copy_button.text = "場所をコピー"
	copy_button.pressed.connect(_on_done_copy.bind(folder))
	row.add_child(copy_button)
	done.set_meta("folder", folder)
	var host: Node = get_parent() if get_parent() != null else self
	done.confirmed.connect(done.queue_free)
	done.canceled.connect(done.queue_free)
	host.add_child(done)
	done.popup_centered()


func _on_done_open(folder: String) -> void:
	open_folder.call(folder)


func _on_done_copy(folder: String) -> void:
	copy_text.call(folder)


static func _default_open_folder(folder: String) -> void:
	OS.shell_show_in_file_manager(folder)


static func _default_copy_text(text: String) -> void:
	DisplayServer.clipboard_set(text)


func _absolute_path(path: String) -> String:
	path = path.strip_edges()
	return ProjectSettings.globalize_path(path).simplify_path() if path.is_absolute_path() else ""


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _line_edit(parent: Container, node_name: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = node_name
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


func _text_field(parent: Container, caption: String, node_name: String) -> LineEdit:
	_label(parent, caption)
	return _line_edit(parent, node_name)


func _button(parent: Container, text: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	parent.add_child(button)
	return button


func _path_field(parent: Container, caption: String, node_name: String, filters: PackedStringArray,
		folder := false) -> LineEdit:
	_label(parent, caption)
	var row := HBoxContainer.new()
	parent.add_child(row)
	var field := _line_edit(row, node_name)
	field.placeholder_text = "絶対パス"
	field.tooltip_text = caption
	var choose := _button(row, "選ぶ…", node_name + "Browse")
	choose.pressed.connect(_pick_path.bind(field, filters, folder))
	return field


func _pick_path(field: LineEdit, filters: PackedStringArray, folder: bool) -> void:
	var picker := FileDialog.new()
	picker.title = field.tooltip_text
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = filters
	var current := _absolute_path(field.text)
	if not current.is_empty():
		picker.current_dir = current if folder else current.get_base_dir()
	var selected := func(path: String) -> void:
		field.text = path
		picker.queue_free()
	if folder:
		picker.dir_selected.connect(selected)
	else:
		picker.file_selected.connect(selected)
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_ratio(0.68)
