# 名前と文字の欄を並べる小さな入力窓（#1563 の「エイリアスを作成」「参照式」で使う）。
# OK を押すと submit(入力した文字の配列) を呼ぶ。submit が理由の文字を返したら、窓に出して閉じない。
extends Window

const UiFont := preload("cutscene_ui_font.gd")

var fields: Array[LineEdit] = []
var message := Label.new()
var ok := Button.new()
var cancel := Button.new()
var _submit: Callable


# rows は [[欄の名前, 最初の文字], …]。hint は欄の下に出す短い説明（空なら出さない）。
func open(owner_control: Control, heading: String, rows: Array, submit: Callable, hint := "") -> void:
	title = heading
	transient = true
	exclusive = true
	unresizable = true
	_submit = submit
	var panel := ColorRect.new()
	panel.color = Color("f0f0f0")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var y := 12.0
	for row: Array in rows:
		var label := _text(String(row[0]))
		label.position = Vector2(12, y)
		label.size = Vector2(96, 21)
		panel.add_child(label)
		var field := LineEdit.new()
		field.name = "StoryField%d" % fields.size()
		field.text = String(row[1])
		field.position = Vector2(112, y)
		field.size = Vector2(320, 21)
		field.add_theme_font_override("font", UiFont.regular())
		field.add_theme_font_size_override("font_size", 14)
		for key in ["font_color", "caret_color"]:
			field.add_theme_color_override(key, Color.BLACK)
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color("7a7a7a")
		box.set_border_width_all(1)
		box.content_margin_left = 2
		for key in ["normal", "focus"]:
			field.add_theme_stylebox_override(key, box)
		field.text_submitted.connect(func(_text: String) -> void: accept())
		panel.add_child(field)
		fields.append(field)
		y += 29.0
	if not hint.is_empty():
		var guide := _text(hint)
		guide.add_theme_font_size_override("font_size", 12)
		guide.add_theme_color_override("font_color", Color("505050"))
		guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guide.position = Vector2(12, y)
		guide.size = Vector2(420, 54)
		panel.add_child(guide)
		y += 58.0
	message.name = &"StoryFieldMessage"
	message.add_theme_font_override("font", UiFont.regular())
	message.add_theme_font_size_override("font_size", 12)
	message.add_theme_color_override("font_color", Color("c02020"))
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.position = Vector2(12, y)
	message.size = Vector2(420, 34)
	panel.add_child(message)
	y += 38.0
	for button: Button in [ok, cancel]:
		button.add_theme_font_override("font", UiFont.regular())
		button.add_theme_font_size_override("font_size", 13)
		button.size = Vector2(84, 23)
		panel.add_child(button)
	ok.text = "OK"
	ok.name = &"StoryFieldOk"
	cancel.text = "キャンセル"
	ok.position = Vector2(256, y)
	cancel.position = Vector2(348, y)
	ok.pressed.connect(accept)
	cancel.pressed.connect(close)
	close_requested.connect(close)
	window_input.connect(_escape)
	owner_control.add_child(self)
	popup_centered(Vector2i(444, int(y) + 35))
	if not fields.is_empty():
		fields[0].grab_focus()
		fields[0].select_all()


func _text(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", UiFont.regular())
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


# OK と Enter。問題があれば理由を出して窓を残す。
func accept() -> void:
	if is_queued_for_deletion():
		return
	var values: Array[String] = []
	for field in fields:
		values.append(field.text.strip_edges())
	var reason: String = _submit.call(values)
	if reason.is_empty():
		close()
	else:
		message.text = reason


# 先に隠して、次に開く窓（上書きの確認など）が前に出られるようにする。
func close() -> void:
	hide()
	queue_free()


func _escape(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		close()
