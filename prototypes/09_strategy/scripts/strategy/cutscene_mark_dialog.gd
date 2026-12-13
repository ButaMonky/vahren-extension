# 目盛りからの追加・メモ変更。確定するまで台本を変更しない。
extends Window

var memo := LineEdit.new()
var _board: Control
var _index := -1
var _at := 0.0
var _target: Dictionary


static func open(board: Control, at: float, index := -1) -> void:
	if board.shot.is_empty():
		return
	board.pause()
	var dialog := new()
	dialog._board = board
	dialog._index = index
	dialog._at = at
	if index >= 0:
		dialog._target = board._markers()[index]
		dialog.memo.text = "" if dialog._target.get("no_memo", false) else dialog._target.name
	dialog.name = &"StoryMarkDialog"
	dialog.title = "マーク"
	board._timeline.get_window().add_child(dialog)
	dialog._show_memo()


func _show_memo() -> void:
	transient = true
	exclusive = true
	unresizable = true
	var background := ColorRect.new()
	background.color = Color("efefef")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var caption := Label.new()
	caption.text = "メモ"
	caption.position = Vector2(12, 13)
	memo.position = Vector2(56, 12)
	var ok := Button.new()
	ok.text = "OK"
	ok.position = Vector2(311, 46)
	for control: Control in [caption, memo, ok]:
		control.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		control.add_theme_font_size_override("font_size", 13)
		for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "caret_color"]:
			control.add_theme_color_override(key, Color.BLACK)
		add_child(control)
	for control: Control in [memo, ok]:
		for state in ["normal", "hover", "focus", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color.WHITE if state == "normal" else Color("deebfa")
			box.border_color = Color("656565") if state == "normal" else Color("2979c5")
			box.set_border_width_all(1)
			box.content_margin_left = 3
			box.draw_center = state != "focus"
			control.add_theme_stylebox_override(state, box)
	memo.size = Vector2(339, 21)
	ok.size = Vector2(84, 21)
	memo.add_theme_color_override("selection_color", Color("0078d7"))
	memo.text_submitted.connect(func(_text: String): _submit())
	ok.pressed.connect(_submit)
	close_requested.connect(_dismiss)
	popup_centered(Vector2i(407, 80))
	memo.grab_focus()
	memo.select_all()


func _submit() -> void:
	if not visible:
		return
	if _index < 0:
		_board._add_marker_at(_at, memo.text.strip_edges())
	elif _index < _board._markers().size() and is_same(_board._markers()[_index], _target):
		_board._edit_mark_memo(_index, memo.text.strip_edges())
	_dismiss()


func _dismiss() -> void:
	hide()
	queue_free()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_dismiss()
