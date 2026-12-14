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
	# プレビュー編集の既存ボタンだけに追加し、共有の操作列やシーン再生に波及させない。
	if panel == "preview" and OS.get_name() == "Windows" and key.get_script() == null:
		key.set_script(PreviewTooltipButton)
		if key.get_script() == PreviewTooltipButton:
			key.call(&"_enable_hover_tracking")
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


# 恒久的なtooltip_textは読み上げにも使われる。移動中の表示問い合わせだけを分ける。
class PreviewTooltipButton:
	extends Button

	var _have_pixel := false
	var _last_pixel := Vector2i.ZERO
	var _last_transform := Transform2D.IDENTITY
	var _last_window_position := Vector2i.ZERO
	var _skip_tip := false
	var _event_number := 0

	# 既にツリーにあるボタンへの追加なので、readyは再実行されない。
	func _enable_hover_tracking() -> void:
		gui_input.connect(_finish_gui_motion)
		set_process_input(true)

	func _input(event: InputEvent) -> void:
		_event_number += 1
		_skip_tip = false
		if event is InputEventMouseButton:
			_have_pixel = false
			return
		if not event is InputEventMouseMotion:
			return
		var window := get_window()
		if window == null or not is_visible_in_tree() or window.gui_get_hovered_control() != self \
				or event.button_mask != 0 or not _can_hide_tip():
			_have_pixel = false
			return
		var transform := window.get_screen_transform()
		var window_position := window.position
		var pixel := Vector2i((transform * event.position).round())
		# 窓の移動や表示倍率の変更を、マウスの移動と取り違えない。
		if _have_pixel and transform == _last_transform and window_position == _last_window_position and pixel != _last_pixel:
			_skip_tip = true
			# 他が入力を処理してGUIまで届かなくても、次回の案内を抑え続けない。
			_finish_motion.call_deferred(_event_number)
		_last_pixel = pixel
		_last_transform = transform
		_last_window_position = window_position
		_have_pixel = true

	func _get_tooltip(_position: Vector2) -> String:
		return "" if _skip_tip and _can_hide_tip() else tooltip_text

	func _can_hide_tip() -> bool:
		var tree := get_tree()
		# 支援機能による案内表示も同じ照会を通る。使える・不明な場合は既定を維持する。
		return tree != null and not disabled and mouse_filter == Control.MOUSE_FILTER_STOP \
				and DisplayServer.has_feature(DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER) \
				and DisplayServer.accessibility_screen_reader_active() == 0 and not tree.is_accessibility_enabled()

	func _finish_gui_motion(event: InputEvent) -> void:
		# Godotは表示の比較を先に行い、その後にgui_inputを通知する。
		if event is InputEventMouseMotion:
			_finish_motion(_event_number)

	func _finish_motion(event_number: int) -> void:
		if event_number == _event_number:
			_skip_tip = false

	func _notification(what: int) -> void:
		if what in [NOTIFICATION_EXIT_TREE, NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_MOUSE_EXIT,
				NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_DPI_CHANGE, NOTIFICATION_RESIZED]:
			_have_pixel = false
			_skip_tip = false
