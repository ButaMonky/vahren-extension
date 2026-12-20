# 実機2.1.21aの効果用エイリアス作成窓。2つの編集可能なコンボとOK。
extends Window

const UiFont := preload("cutscene_ui_font.gd")
const LABELS := ["パーティクル", "オブジェクト制御", "画面効果", "カスタムオブジェクト",
	"色調整", "クリッピング", "ぼかし", "光効果", "装飾", "抽出", "変形", "加工", "配置",
	"切り替え効果", "シーンチェンジ", "アニメーション効果", "仮想バッファ", "カメラ制御",
	"基本効果", "音声効果", "カメラ効果"]

var fields: Array[LineEdit] = []
var ok := Button.new()
var submit: Callable
var _confirm: ConfirmationDialog


func open(board: Control, title_text: String, labels: Array, writer: Callable) -> void:
	name = &"StoryEffectAliasDialog"
	title = "エイリアスを作成 - " + title_text
	submit = writer
	transient = true
	exclusive = true
	unresizable = true
	var panel := ColorRect.new()
	panel.color = Color("f0f0f0")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combo(panel, "エイリアス名", [])
	_combo(panel, "ラベル", labels)
	panel.add_child(ok)
	ok.text = "OK"
	ok.position = Vector2(298, 73)
	_font(ok)
	for key: String in ["normal", "hover", "pressed", "focus"]:
		var box := _box(key != "normal")
		if key == "normal":
			box.bg_color = Color("fdfdfd")
			box.border_color = Color("d0d0d0")
		box.set_corner_radius_all(4)
		ok.add_theme_stylebox_override(key, box)
	ok.pressed.connect(accept)
	close_requested.connect(_close)
	window_input.connect(_escape)
	board.add_child(self)
	popup_centered(Vector2i(393, 105))
	# 窓のテーマが確定する前の既定の最小高を引き継がない。
	for field: LineEdit in fields:
		field.size = Vector2(300, 25)
	ok.size = Vector2(82, 19)
	fields[0].grab_focus()


func _font(control: Control) -> void:
	control.add_theme_font_override("font", UiFont.regular())
	control.add_theme_font_size_override("font_size", 13)
	for key: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "caret_color"]:
		control.add_theme_color_override(key, Color.BLACK)


func _box(active: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.border_color = Color("0078d4") if active else Color("8d8d8d")
	box.set_border_width_all(1)
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	box.content_margin_left = 4
	box.content_margin_right = 4
	return box


func _combo(panel: Control, caption: String, entries: Array) -> void:
	var y := 12 + 27 * fields.size()
	var label := Label.new()
	label.text = caption
	_font(label)
	label.position = Vector2(12, y + 2)
	panel.add_child(label)
	var field := LineEdit.new()
	field.name = "StoryField%d" % fields.size()
	field.position = Vector2(81, y)
	field.expand_to_text_length = false
	field.add_theme_constant_override("minimum_character_width", 1)
	_font(field)
	for state: String in ["normal", "read_only", "focus"]:
		var box := _box(state == "focus")
		box.draw_center = state != "focus"
		box.content_margin_right = 26
		field.add_theme_stylebox_override(state, box)
	panel.add_child(field)
	fields.append(field)
	field.text_submitted.connect(func(_text): accept())
	var arrow := MenuButton.new()
	arrow.flat = true
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.position = Vector2(355, y + 1)
	arrow.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	arrow.size = Vector2(25, 23)
	arrow.draw.connect(func():
		arrow.draw_polyline(PackedVector2Array([Vector2(7,9),Vector2(12,14),Vector2(17,9)]), Color("505050"), 1, true))
	panel.add_child(arrow)
	var menu := arrow.get_popup()
	menu.min_size.x = 300
	preload("cutscene_popup_style.gd").apply(menu)
	for entry: String in entries:
		menu.add_item(entry)
	menu.index_pressed.connect(func(i):
		field.text = menu.get_item_text(i)
		field.grab_focus()
		field.caret_column = field.text.length())
	arrow.about_to_popup.connect(func(): _align.call_deferred(menu, field))


func _align(menu: PopupMenu, field: LineEdit) -> void:
	if menu.visible:
		menu.position.x = int(field.get_screen_position().x if not menu.is_embedded() else field.global_position.x)


func _escape(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_close()


func accept() -> void:
	if is_instance_valid(_confirm) and _confirm.visible:
		return
	var result: String = submit.call(fields[0].text, fields[1].text, false)
	if result == "overwrite":
		_confirm = ConfirmationDialog.new()
		_confirm.title = title
		_confirm.dialog_text = "「%s」は既にあります。上書きしますか？" % fields[0].text
		_confirm.ok_button_text = "はい"
		_confirm.cancel_button_text = "いいえ"
		add_child(_confirm)
		_confirm.confirmed.connect(func():
			_finish(submit.call(fields[0].text, fields[1].text, true)))
		_confirm.visibility_changed.connect(func():
			if not _confirm.visible:
				_confirm.queue_free())
		_confirm.popup_centered()
	else:
		_finish(result)


func _finish(problem: String) -> void:
	if problem.is_empty():
		_close()
		return
	var alert := AcceptDialog.new()
	alert.title = title
	alert.dialog_text = problem
	add_child(alert)
	alert.confirmed.connect(alert.queue_free)
	alert.close_requested.connect(alert.queue_free)
	alert.popup_centered()


func _close() -> void:
	hide()
	queue_free()
