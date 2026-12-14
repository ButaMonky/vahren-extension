# 目盛りからの追加・メモ変更。確定するまで台本を変更しない。
extends Window

var memo := LineEdit.new()
var _board: Control
var _index := -1
var _at := 0.0
var _target: Dictionary


static func open(board: Control, at: float, index := -1, host: Window = null) -> void:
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
	else:
		# 新規追加では、入力中にシーンを切り替えても別のシーンへ書き込まない。
		dialog._target = board.shot
	dialog.name = &"StoryMarkDialog"
	dialog.title = "マーク"
	var parent: Window = host if host else board._timeline.get_window()
	parent.add_child(dialog)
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
	caption.position = Vector2(12, 12)
	memo.position = Vector2(39, 12)
	for control: Control in [caption, memo]:
		control.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		control.add_theme_font_size_override("font_size", 13)
		for key in ["font_color", "font_focus_color", "caret_color"]:
			control.add_theme_color_override(key, Color.BLACK)
		add_child(control)
	for state in ["normal", "read_only", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color("2979c5") if state == "focus" else Color("656565")
		box.set_border_width_all(1)
		box.content_margin_left = 3
		box.draw_center = state != "focus"
		memo.add_theme_stylebox_override(state, box)
	memo.size = Vector2(300, 21)
	memo.add_theme_color_override("selection_color", Color("0078d7"))
	memo.text_submitted.connect(func(_text: String): _submit())
	close_requested.connect(_dismiss)
	popup_centered(Vector2i(351, 45))
	memo.grab_focus()
	memo.select_all()


func _submit() -> void:
	if not visible:
		return
	if _index < 0:
		if is_same(_board.shot, _target):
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
