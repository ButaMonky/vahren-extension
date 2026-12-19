# 映像の切り抜き領域に重ねる編集用の線。表示状態は作品に含めない。
extends Control

const TITLE := "グリッド(XY軸)の設定"
const DEFAULT := {"width":200, "height":200, "x":[16,-16], "y":[16,-16]}
const LABELS := {"width":"横幅", "height":"縦幅", "x":"任意X軸", "y":"任意Y軸"}
const INK := Color("808080c0")
var _board: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func toggle(board: Control) -> void:
	if not _board:
		_board = board
		board.history_changed.connect(queue_redraw)
	visible = not visible


# 等間隔の格子は中央が原点。任意線は左・上からの距離、負なら右・下からの距離。
static func positions(length: int, spacing: int, custom: Array) -> Array:
	var lines := {}
	if spacing >= 8:
		var center := length * 0.5
		for distance in range(0, floori(center) + 1, spacing):
			lines[center + distance] = true
			lines[center - distance] = true
	for value in custom:
		var at := float(value)
		if at < 0:
			at += length
		if at >= 0 and at <= length:
			lines[at] = true
	return lines.keys()


func _draw() -> void:
	if not _board or not size.x or not size.y:
		return
	var canvas: Control = _board._canvas
	var view: Transform2D = canvas._stage_view()
	var origin := canvas.position + view.origin
	var data: Dictionary = _board.shot.get("xy_grid", DEFAULT)
	var frame: Vector2 = canvas.FRAME
	for x in positions(int(frame.x), int(data.width), data.x):
		var px := origin.x + float(x) * view.x.x
		draw_line(Vector2(px,0),Vector2(px,size.y),INK)
	for y in positions(int(frame.y), int(data.height), data.y):
		var py := origin.y + float(y) * view.y.y
		draw_line(Vector2(0,py),Vector2(size.x,py),INK)


func settings(board: Control) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "StoryXYGridSettings"
	dialog.title = TITLE
	dialog.ok_button_text = "OK"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var box := GridContainer.new()
	box.columns = 2
	box.add_theme_constant_override("h_separation", 14)
	dialog.add_child(box)
	var fields := {}
	var initial := {}
	var current: Dictionary = board.shot.get("xy_grid", DEFAULT)
	for key: String in LABELS:
		var caption := Label.new()
		caption.text = LABELS[key]
		box.add_child(caption)
		var field := LineEdit.new()
		field.name = "Grid" + key.capitalize()
		field.custom_minimum_size.x = 240
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key in ["width","height"]:
			initial[key] = int(current[key])
			field.text = str(initial[key])
			field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		else:
			initial[key] = current[key].map(func(n): return int(n))
			field.text = ",".join(initial[key].map(func(n): return str(n)))
		fields[key] = field
		box.add_child(field)
		dialog.register_text_enter(field)
	add_child(dialog)
	dialog.confirmed.connect(_apply.bind(board, dialog, fields, board.shot, initial))
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()
	fields.width.grab_focus()
	fields.width.select_all()


func _apply(board: Control, dialog: ConfirmationDialog, fields: Dictionary, opened: Dictionary, initial: Dictionary) -> void:
	if not is_same(board.shot, opened):
		dialog.hide()
		return
	var next := {}
	for key: String in fields:
		var field: LineEdit = fields[key]
		var text := field.text.strip_edges()
		if key in ["width","height"]:
			if not text.is_valid_int() or text.to_int() < 8 or text.to_int() > 10000:
				field.grab_focus()
				field.select_all()
				return
			next[key] = text.to_int()
		else:
			next[key] = []
			for entry in text.split(",", false):
				if not entry.strip_edges().is_valid_int():
					field.grab_focus()
					field.select_all()
					return
				next[key].append(entry.to_int())
	dialog.hide()
	# 分離窓を開いたまま本体で取り消しても、表示した値のままなら書き戻さない。
	if _same_grid(next, initial):
		return
	if not _same_grid(next, board.shot.get("xy_grid", DEFAULT)):
		var before: Dictionary = board._edit_view()
		board.shot.xy_grid = next
		board._changed(TITLE, before)
		queue_redraw()


# JSONを通った値は浮動小数になる。配列・辞書の型を含む比較を避け、数値を一つずつ比較する。
static func _same_grid(a: Dictionary, b: Dictionary) -> bool:
	if a.width != b.width or a.height != b.height:
		return false
	for axis in ["x", "y"]:
		if a[axis].size() != b[axis].size():
			return false
		for i in a[axis].size():
			if a[axis][i] != b[axis][i]:
				return false
	return true
