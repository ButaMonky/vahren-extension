# プレビューの音量ボタン。つまみを上下に2px動かすごとに1%変わる。
extends Node

var key: Button
var readout := Label.new()
var percent: int:
	get:
		return roundi(_board._canvas.monitor_gain * 100.0) if _board else 100
var _panel := "preview"
var _board: Control
var _dragging := false
var _start_y := 0.0
var _initial := 100


func setup(board: Control, button: Button, panel := "preview") -> void:
	_panel = panel
	_board = board
	key = button
	key.name = &"StoryPreviewVolume" if panel == "preview" else &"StoryPlayerVolume"
	key.disabled = false
	key.add_child(self)
	key.gui_input.connect(_input_key)
	key.tree_exiting.connect(_cancel)
	key.visibility_changed.connect(_cancel)
	key.add_child(readout)
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("202020")
	background.set_content_margin_all(4)
	readout.add_theme_stylebox_override("normal", background)
	readout.hide()


func open_menu() -> void:
	_cancel()
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	for value in range(0, 101, 10):
		menu.add_check_item("%d%%" % value, value)
		menu.set_item_checked(menu.item_count - 1, value == percent)
	menu.id_pressed.connect(_set_percent)
	preload("cutscene_popup_style.gd").apply(menu)
	_board._panel_layout._show_popup(menu, _panel)


func _set_percent(value: int) -> void:
	_board._canvas.monitor_gain = clampi(value, 0, 100) / 100.0
	if _dragging:
		readout.text = "%d%%" % percent
		readout.reset_size()
		readout.position = Vector2(key.size.x, -2) - readout.size
		readout.show()


func _cancel() -> void:
	_dragging = false
	readout.hide()


func _input_key(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_start_y = event.position.y
			_initial = percent
			_dragging = true
			_set_percent(percent)
		else:
			_cancel()
	elif event is InputEventMouseMotion and _dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_cancel()
			return
		_set_percent(_initial + int((_start_y - event.position.y) / 2.0))
