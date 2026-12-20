# #1563 演出エディターのショートカットキー表（キーマップ）。
# 利用者が変えたキーだけを user:// に保存する。
# 既存の処理は「既定のキー」を見て動くので、押されたキーを既定のキーへ読み替えて渡す（translate）。
extends RefCounted

# 1つの操作に2つまでキーを登録できる。2つ目は「予備のキー」。
const MediaKeys := preload("cutscene_media_keys.gd")
const SLOTS := 2
# [操作名, 既定のキー1, 既定のキー2]。操作名はメニュー(cutscene_main_menu.json)にあるものはその名前を使う。
const COMMANDS := [
	["オブジェクトを分割", "S", ""],
	["オブジェクトの中間点を追加", "P", ""],
	["オブジェクトの中間点を削除", "Shift+P", ""],
	["前のフレームに移動", "Left", ""],
	["次のフレームに移動", "Right", ""],
	["カスタムフレーム前移動A", "PageUp", ""],
	["カスタムフレーム次移動A", "PageDown", ""],
	["先頭のフレームに移動", "Home", ""],
	["最後のフレームに移動", "End", ""],
	["プレビュー再生・停止", "Space", ""],
	["プレビュー再生・一時停止", "Ctrl+Space", ""],
	["オブジェクトを上のレイヤーに移動", "Ctrl+Up", ""],
	["オブジェクトを下のレイヤーに移動", "Ctrl+Down", ""],
	["元に戻す", "Ctrl+Z", ""],
	["やり直し", "Ctrl+Shift+Z", "Ctrl+Y"],
	["オブジェクトにフィルタ効果を追加", "E", ""],
]

# 試験では別のファイル名に差し替える。
static var path := "user://cutscene_shortcuts.cfg"
static var _bindings := {}
static var _loaded := false


static func names() -> Array[String]:
	var result: Array[String] = []
	for row: Array in COMMANDS:
		result.append(row[0])
	for action: Array in MediaKeys.ACTIONS.values():
		result.append(action[2])
	return result


static func defaults() -> Dictionary:
	var result := {}
	for row: Array in COMMANDS:
		result[row[0]] = [row[1], row[2]]
	for code: int in MediaKeys.ACTIONS:
		result[MediaKeys.ACTIONS[code][2]] = [OS.get_keycode_string(code), ""]
	return result


# 今の割り当て。{操作名: [キー1, キー2]}。空文字は「割り当てなし」。
static func bindings() -> Dictionary:
	if not _loaded:
		load_settings()
	return _bindings.duplicate(true)


# ファイルから読み直す。読めない値は既定のまま残す。
static func load_settings() -> void:
	_bindings = defaults()
	_loaded = true
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return
	for command: String in _bindings:
		if not config.has_section_key("keys", command):
			continue
		var value: Variant = config.get_value("keys", command)
		if not value is Array or value.size() != SLOTS:
			continue
		var keys := []
		for key: Variant in value:
			keys.append(normalize(key) if key is String else "")
		_bindings[command] = keys
	# 移動量Aに独自設定がないとき、1コマ移動に残っている旧予備キーを外す。
	for direction in ["前", "次"]:
		var jump: String = "カスタムフレーム" + direction + "移動A"
		var single: String = direction + "のフレームに移動"
		if config.has_section_key("keys", jump):
			continue
		var page: String = _bindings[jump][0]
		if _bindings[single][1] == page:
			_bindings[single][1] = ""
	# 追加した既定キーより、既に明示された割り当てを優先する。
	var assigned := {}
	for command: String in _bindings:
		if config.has_section_key("keys", command):
			for key: String in _bindings[command]:
				if not key.is_empty():
					assigned[key] = true
	for command: String in _bindings:
		if not config.has_section_key("keys", command):
			for slot in SLOTS:
				if assigned.has(_bindings[command][slot]):
					_bindings[command][slot] = ""


# 既定と違う操作だけを保存する。保存できたら true。
static func save(map: Dictionary) -> bool:
	var config := ConfigFile.new()
	var base := defaults()
	for command: String in base:
		var keys: Array = map.get(command, base[command])
		if keys != base[command]:
			config.set_value("keys", command, keys)
	if config.save(path) != OK:
		return false
	_bindings = base
	for command: String in base:
		_bindings[command] = (map.get(command, base[command]) as Array).duplicate()
	_loaded = true
	return true


# 「Shift+Ctrl+Z」なども「Ctrl+Shift+Z」にそろえる。読めない文字は空にする。
static func normalize(key: String) -> String:
	if key.strip_edges().is_empty():
		return ""
	var code := OS.find_keycode_from_string(key)
	return "" if code & KEY_CODE_MASK == KEY_NONE else OS.get_keycode_string(code)


# 押されたキーを表の書き方にする。Shift・Ctrl などだけのときは空。
static func event_text(event: InputEventKey) -> String:
	var key := event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if key == KEY_NONE or key in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return ""
	var code := int(key)
	if event.shift_pressed:
		code |= KEY_MASK_SHIFT
	if event.alt_pressed:
		code |= KEY_MASK_ALT
	if event.is_command_or_control_pressed():
		code |= KEY_MASK_CTRL
	elif event.meta_pressed:
		code |= KEY_MASK_META
	return OS.get_keycode_string(code)


# この操作に割り当てたキーなら true。
static func matches(command: String, event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var text := event_text(event)
	return not text.is_empty() and bindings().get(command, []).has(text)


# 同じキーが2つ以上の操作に付いているものを {キー: [操作名…]} で返す。
static func conflicts(map: Dictionary) -> Dictionary:
	var owners := {}
	for command: String in names():
		for key: String in map.get(command, []):
			if key.is_empty():
				continue
			if not owners.has(key):
				owners[key] = []
			if not owners[key].has(command):
				owners[key].append(command)
	var result := {}
	for key: String in owners:
		if owners[key].size() > 1:
			result[key] = owners[key]
	return result


# 押されたキーを、既存の処理が待っている既定のキーへ読み替える。
# 表にないキーはそのまま返す。既定のキーでも、今どの操作にも付いていなければ null（何もしない）。
static func translate(event: InputEventKey) -> InputEventKey:
	var text := event_text(event)
	if text.is_empty():
		return event
	var map := bindings()
	var base := defaults()
	for command: String in names():
		var slot: int = map[command].find(text)
		if slot < 0:
			continue
		var target: String = base[command][slot]
		if target.is_empty():
			target = base[command][0] if not base[command][0].is_empty() else base[command][1]
		return event if target == text else _key_event(event, target)
	for command: String in names():
		if base[command].has(text):
			return null
	return event


# 既定のキーの押下として作り直す。押した・離した、繰り返しの区別は元のまま。
static func _key_event(source: InputEventKey, text: String) -> InputEventKey:
	var code := OS.find_keycode_from_string(text)
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.physical_keycode = event.keycode
	event.key_label = event.keycode
	event.pressed = source.pressed
	event.echo = source.echo
	event.window_id = source.window_id
	event.device = source.device
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.alt_pressed = code & KEY_MASK_ALT != 0
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.meta_pressed = code & KEY_MASK_META != 0
	return event


# 設定メニューから開く。画面は編集画面ごとに1つだけ作る。
static func open_dialog(board: Control) -> void:
	var dialog := board.get_node_or_null(^"StoryShortcutDialog") as ConfirmationDialog
	if dialog == null:
		dialog = load("res://scripts/strategy/cutscene_shortcut_dialog.gd").new()
		dialog.name = &"StoryShortcutDialog"
		board.add_child(dialog)
	dialog.edit(bindings())
