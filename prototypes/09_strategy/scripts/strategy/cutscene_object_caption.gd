# レイヤー編集の帯名と、段とオブジェクトの名前の入力窓。
# 自動表示の本文を手動の名前として書き込まない。
extends Window

const UiFont := preload("cutscene_ui_font.gd")

# 帯の中は一行。手動の名前がないときだけ現在の本文から作る。
static func caption(track: Dictionary) -> String:
	var title := String(track.get("name", ""))
	if title.is_empty() and track.kind == "text":
		title = String(track.get("properties", {}).get("text", "")).strip_edges()
		if title.is_empty():
			title = "テキスト"
	return title.get_slice("\n", 0).strip_edges()


# 実測した内寸と入力欄を使う。確定までは帯を変更しない。
func open(owner_control: Control, initial: String, submit: Callable, heading := "オブジェクト名を変更") -> void:
	title = heading
	transient = true
	exclusive = true
	unresizable = true
	var panel := ColorRect.new()
	panel.color = Color("f0f0f0")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "名前"
	label.add_theme_font_override("font", UiFont.regular())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.position = Vector2(12, 12)
	label.size = Vector2(34, 21)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(label)
	var field := LineEdit.new()
	field.name = &"StoryLayerName"
	field.text = initial
	field.position = Vector2(46, 12)
	field.add_theme_font_override("font", UiFont.regular())
	field.add_theme_font_size_override("font_size", 14)
	for key in ["font_color", "caret_color"]:
		field.add_theme_color_override(key, Color.BLACK)
	field.add_theme_color_override("selection_color", Color("0078d7"))
	field.add_theme_color_override("font_selected_color", Color.WHITE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.border_color = Color("0078d7")
	box.set_border_width_all(1)
	box.content_margin_left = 2
	box.content_margin_right = 2
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	for key in ["normal", "read_only", "normal_mirrored", "read_only_mirrored"]:
		field.add_theme_stylebox_override(key, box)
	field.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	panel.add_child(field)
	field.gui_input.connect(_cancel)
	field.text_submitted.connect(_accept.bind(submit))
	close_requested.connect(queue_free)
	window_input.connect(_cancel)
	owner_control.add_child(self)
	popup_centered(Vector2i(358, 45))
	field.size = Vector2(300, 21)
	field.grab_focus()
	field.select_all()


# Enterで一度だけ反映する。
func _accept(value: String, submit: Callable) -> void:
	if not is_queued_for_deletion():
		queue_free()
		submit.call(value.strip_edges())


# Escで編集前の名前を残す。
func _cancel(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		queue_free()
