# シーンのグリッド(BPM)設定を一覧で編集する。
# セルの変更は作業用の行にだけ反映し、OKでまとめて確定する。
extends Window

const UiFont := preload("cutscene_ui_font.gd")
const HEADINGS := ["開始位置", "テンポ", "拍子", "オフセット"]
const KEYS := ["start", "bpm", "beat", "offset"]
const WIDTHS := [103, 61, 56, 74]
const HEADER := 25
const HEIGHT := 21
const PAGE := 8

var ok := Button.new()
var field := LineEdit.new()
var _list := Control.new()
var _board: Control
var _rows: Array
var _first := 0
var _row := -1
var _column := -1


# 時間目盛りから追加した行も見える位置に開く。
static func open(board: Control, rows: Array, selected: int = -1) -> void:
	board.pause()
	var dialog := new()
	dialog.name = &"StoryTempoDialog"
	dialog.title = "グリッド(BPM)の設定"
	dialog._board = board
	dialog._rows = rows
	dialog._first = clampi(selected - PAGE + 1, 0, maxi(0, rows.size() - PAGE))
	board._timeline.get_window().add_child(dialog)
	dialog._show_grid()


# 同じ入力欄を編集対象のセルに重ねて使う。
func _show_grid() -> void:
	transient = true
	exclusive = true
	unresizable = true
	add_theme_font_override("title_font", UiFont.regular())
	add_theme_font_size_override("title_font_size", 13)
	var background := ColorRect.new()
	background.color = Color("efefef")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_list.position = Vector2(12, 12)
	_list.size = Vector2(300, 200)
	_list.clip_contents = true
	_list.draw.connect(_draw_grid)
	_list.gui_input.connect(_grid_input)
	add_child(_list)
	for control: Control in [field, ok]:
		control.add_theme_font_override("font", UiFont.regular())
		control.add_theme_font_size_override("font_size", 13)
		for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "caret_color"]:
			control.add_theme_color_override(key, Color.BLACK)
	for state in ["normal", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color("656565")
		box.set_border_width_all(1)
		box.content_margin_left = 3
		box.draw_center = state != "focus"
		field.add_theme_stylebox_override(state, box)
	field.add_theme_color_override("selection_color", Color("0078d7"))
	field.add_theme_color_override("font_selected_color", Color.WHITE)
	field.add_theme_constant_override("minimum_character_width", 1)
	field.hide()
	_list.add_child(field)
	field.text_submitted.connect(_finish_cell)
	field.focus_exited.connect(_finish_cell)
	ok.text = "OK"
	ok.position = Vector2(228, 224)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("deebfa") if state == "pressed" else Color("fbfbfb")
		box.border_color = Color("0078d7")
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		box.draw_center = state != "focus"
		ok.add_theme_stylebox_override(state, box)
	add_child(ok)
	ok.size = Vector2(84, 21)
	ok.pressed.connect(_submit)
	close_requested.connect(_dismiss)
	popup_centered(Vector2i(324, 257))
	ok.grab_focus()


# 見出しを固定し、最終行より下にも実機と同じ罫線を引く。
func _draw_grid() -> void:
	_list.draw_rect(Rect2(Vector2.ZERO, _list.size), Color("656565"))
	_list.draw_rect(Rect2(1, 1, 298, 198), Color.WHITE)
	var font := UiFont.regular()
	var x := 1
	for col in WIDTHS.size():
		var width: int = WIDTHS[col]
		_list.draw_string(font, Vector2(x + 6, 18), HEADINGS[col], HORIZONTAL_ALIGNMENT_LEFT, width - 6, 13, Color.BLACK)
		for i in PAGE:
			var index := _first + i
			if index >= _rows.size():
				break
			var value := _cell_text(index, col)
			_list.draw_string(font, Vector2(x + 6, HEADER + i * HEIGHT + 16), value, HORIZONTAL_ALIGNMENT_LEFT, width - 6, 13, Color.BLACK)
		x += width
		_list.draw_rect(Rect2(x - 1, 1, 1, 198), Color("f0f0f0"))
		_list.draw_rect(Rect2(x - 1, 1, 1, HEADER - 1), Color("e5e5e5"))
	for i in PAGE:
		_list.draw_rect(Rect2(1, HEADER + (i + 1) * HEIGHT - 1, 298, 1), Color("f0f0f0"))


# 開始位置だけを時分秒で表し、不要な小数点以下のゼロを省く。
func _cell_text(index: int, col: int) -> String:
	var value: float = _rows[index][KEYS[col]]
	if col != 0:
		return String.num(value, 6).trim_suffix(".0")
	var seconds := snappedf(value, 0.000001)
	var whole := floori(seconds)
	var fraction := String.num(seconds - whole, 6).trim_suffix(".0").trim_prefix("0")
	return "%02d:%02d:%02d%s" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60, whole % 60, fraction]


# 空行と見出しでは編集を始めない。
func _grid_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if not _finish_cell():
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		_first = clampi(_first + step, 0, maxi(0, _rows.size() - PAGE))
		_list.queue_redraw()
		return
	if event.button_index != MOUSE_BUTTON_LEFT or not event.double_click:
		return
	var i := floori((event.position.y - HEADER) / HEIGHT)
	if i < 0 or i >= PAGE or _first + i >= _rows.size():
		return
	var x := 1
	for col in WIDTHS.size():
		var width: int = WIDTHS[col]
		if event.position.x >= x and event.position.x < x + width:
			_row = _first + i
			_column = col
			field.position = Vector2(x, HEADER + i * HEIGHT)
			field.size = Vector2(width, HEIGHT)
			field.text = _cell_text(_row, col)
			field.show()
			field.grab_focus()
			field.select_all()
			_list.accept_event()
			return
		x += width


# 秒数と時分秒の両形式を認め、時分秒の桁あふれを拒む。
func _start_seconds(text: String) -> float:
	if text.is_valid_float():
		return text.to_float()
	var parts := text.split(":")
	if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_float():
		return NAN
	var hours := parts[0].to_int()
	var minutes := parts[1].to_int()
	var seconds := parts[2].to_float()
	if hours < 0 or minutes < 0 or minutes >= 60 or seconds < 0 or seconds >= 60:
		return NAN
	return hours * 3600.0 + minutes * 60.0 + seconds


# 不正値では編集を続け、確定していない値のまま窓を閉じない。
func _finish_cell(_submitted: String = "") -> bool:
	if _row < 0:
		return true
	var text := field.text.strip_edges()
	var value := text.to_float() if text.is_valid_float() else NAN
	if _column == 0:
		value = _start_seconds(text)
	var valid := is_finite(value)
	match _column:
		0:
			valid = valid and value >= 0
			for i in _rows.size():
				if i != _row and absf(_rows[i].start - value) < 0.000001:
					valid = false
		1:
			valid = valid and value > 0
		2:
			valid = text.is_valid_int() and text.to_int() > 0
	if not valid:
		field.grab_focus.call_deferred()
		field.select_all()
		return false
	if _column == 2:
		_rows[_row].beat = text.to_int()
	elif text != _cell_text(_row, _column):
		_rows[_row][KEYS[_column]] = value
	_row = -1
	field.hide()
	_list.queue_redraw()
	return true


# セル編集中に直接OKを押した場合も同じ手順で反映する。
func _submit() -> void:
	if visible and _finish_cell():
		_board._timeline.tempo.commit(_board, _rows)
		_dismiss()


# 閉じる操作では作業中の行を破棄する。
func _dismiss() -> void:
	_row = -1
	hide()
	queue_free()


# 入力欄にフォーカスがあっても窓全体を取り消す。
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_dismiss()
