# #1563 「設定」→「ショートカットキーの設定」の画面。
# キーの欄をクリックしてからキーを押すと、その欄の割り当てが変わる。「決定」を押すまで保存しない。
extends ConfirmationDialog

const Shortcuts := preload("cutscene_shortcuts.gd")
const WAITING := "キーを押してください…"
const NONE := "（なし）"

var rows := GridContainer.new()
var warning := Label.new()
var clear_button: Button
# 編集中の割り当て。{操作名: [キー1, キー2]}
var map := {}
# {操作名: [欄1, 欄2]}
var cells := {}
# キーを待っている欄。[操作名, 何番目]。待っていなければ空。
var waiting := []
# 最後にクリックした欄。「キーを消す」の対象。
var selected := []


func _init() -> void:
	title = "ショートカットキーの設定"
	ok_button_text = "決定"
	cancel_button_text = "キャンセル"
	dialog_hide_on_ok = false
	confirmed.connect(_save)
	canceled.connect(_stop_waiting)
	add_button("初期化", true, "reset")
	custom_action.connect(_custom)
	var box := VBoxContainer.new()
	add_child(box)
	var note := Label.new()
	note.text = "キーの欄をクリックしてから、割り当てたいキーを押します。Delete か Backspace で割り当てを消します。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 560
	note.add_theme_font_size_override("font_size", 13)
	box.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows.columns = 3
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for caption in ["操作", "キー", "予備のキー"]:
		var label := Label.new()
		label.text = caption
		label.custom_minimum_size.x = 280 if caption == "操作" else 140
		rows.add_child(label)
	for command: String in Shortcuts.names():
		var label := Label.new()
		label.text = command
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_child(label)
		var pair := []
		for slot in Shortcuts.SLOTS:
			var cell := Button.new()
			cell.custom_minimum_size.x = 140
			cell.accessibility_name = command + ("のキー" if slot == 0 else "の予備のキー")
			cell.pressed.connect(_listen.bind(command, slot))
			cell.gui_input.connect(_key.bind(command, slot))
			rows.add_child(cell)
			pair.append(cell)
		cells[command] = pair
	var tools := HBoxContainer.new()
	box.add_child(tools)
	clear_button = Button.new()
	clear_button.text = "キーを消す"
	clear_button.tooltip_text = "最後にクリックした欄の割り当てを消します。"
	clear_button.pressed.connect(_clear_selected)
	tools.add_child(clear_button)
	warning.add_theme_color_override("font_color", Color("ffad91"))
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.custom_minimum_size.x = 560
	box.add_child(warning)


# 今の割り当てを写して開く。キャンセルすれば元のまま。
func edit(current: Dictionary) -> void:
	map = current.duplicate(true)
	waiting = []
	selected = []
	_refresh()
	popup_centered(Vector2i(640, 520))


func cell(command: String, slot: int) -> Button:
	return cells[command][slot]


# 欄を押すと、次に押したキーを待つ。
func _listen(command: String, slot: int) -> void:
	waiting = [command, slot]
	selected = [command, slot]
	_refresh()


# 待っている欄だけがキーを受け取る。押したキーはボタン自身の操作（Enter・Space）にも使わせない。
func _key(event: InputEvent, command: String, slot: int) -> void:
	if waiting != [command, slot] or not event is InputEventKey or not event.pressed:
		return
	cell(command, slot).accept_event()
	var key := event as InputEventKey
	var plain := not (key.shift_pressed or key.alt_pressed or key.is_command_or_control_pressed() or key.meta_pressed)
	if plain and key.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		set_key(command, slot, "")
	elif plain and key.keycode == KEY_ESCAPE:
		_stop_waiting()
	else:
		var text := Shortcuts.event_text(key)
		if not text.is_empty():
			set_key(command, slot, text)


func set_key(command: String, slot: int, text: String) -> void:
	map[command][slot] = text
	waiting = []
	_refresh()


func _clear_selected() -> void:
	if not selected.is_empty():
		set_key(selected[0], selected[1], "")


func _stop_waiting() -> void:
	waiting = []
	_refresh()


func _custom(action: StringName) -> void:
	if action == &"reset":
		map = Shortcuts.defaults()
		waiting = []
		_refresh()


# 欄の文字と、重なっているキーの注意を更新する。
func _refresh() -> void:
	var overlaps := Shortcuts.conflicts(map)
	for command: String in cells:
		for slot in Shortcuts.SLOTS:
			var key: String = map[command][slot]
			var button := cell(command, slot)
			button.text = WAITING if waiting == [command, slot] else (NONE if key.is_empty() else key)
			if overlaps.has(key):
				button.add_theme_color_override("font_color", Color("ff6b4a"))
			else:
				button.remove_theme_color_override("font_color")
	clear_button.disabled = selected.is_empty()
	warning.text = conflict_text(overlaps)


static func conflict_text(overlaps: Dictionary) -> String:
	var lines := PackedStringArray()
	for key: String in overlaps:
		lines.append("「%s」が %s で重なっています。" % [key, "・".join(PackedStringArray(overlaps[key]))])
	if not lines.is_empty():
		lines.append("重なりを直すまで決定できません。")
	return "\n".join(lines)


func _save() -> void:
	waiting = []
	var overlaps := Shortcuts.conflicts(map)
	if not overlaps.is_empty():
		_refresh()
		return
	if not Shortcuts.save(map):
		warning.text = "ショートカットキーの設定を保存できませんでした。"
		return
	hide()
