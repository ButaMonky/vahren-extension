# 技の説明をアイコン一覧の直下に固定する。編成と一時停止中の情報パネルで共用。
# 表示名が同じ技も、押したマスに結び付けた行のデータをそのまま使う。
extends PanelContainer

var _title := Label.new()
var _cost := Label.new()
var _description := Label.new()
var _selected: Control
var _outline: Panel
var _font: Font


func _init(font: Font = null) -> void:
	name = "SkillDetail"
	visible = false
	_font = font
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#25211d")
	style.border_color = Color("#a58759")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(9)
	add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	add_child(body)
	var head := HBoxContainer.new()
	body.add_child(head)
	_prepare_label(_title, 16, Color("#ffda91"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var dismiss := Button.new()
	dismiss.name = "Dismiss"
	dismiss.text = "閉じる"
	dismiss.add_theme_font_size_override("font_size", 13)
	if _font != null:
		dismiss.add_theme_font_override("font", _font)
	dismiss.pressed.connect(_close)
	head.add_child(dismiss)
	_prepare_label(_cost, 14, Color("#a6dafa"))
	body.add_child(_cost)
	_prepare_label(_description, 14, Color("#f3eee4"))
	body.add_child(_description)


func _prepare_label(label: Label, size_px: int, tint: Color) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	if _font != null:
		label.add_theme_font_override("font", _font)


func bind_cell(cell: Control, skill: Dictionary) -> void:
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cell.gui_input.connect(_handle_input.bind(cell, skill))


func _handle_input(event: InputEvent, cell: Control, skill: Dictionary) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	cell.accept_event()
	if not event.pressed:
		return
	if cell == _selected:
		_close()
		return
	_close()
	_selected = cell
	_outline = Panel.new()
	_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.border_color = Color("#ffda91")
	border.set_border_width_all(2)
	_outline.add_theme_stylebox_override("panel", border)
	cell.add_child(_outline)
	_outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.text = skill.name if not String(skill.name).is_empty() else "技の詳細"
	var info: Dictionary = skill.get("detail", {})
	_cost.text = _numbers(info)
	_cost.visible = not _cost.text.is_empty()
	# 本文は作品の改行だけを変換する。角括弧は装飾用のタグとして解釈しない。
	_description.text = str(info.get("help", "")).replace("$", "\n").strip_edges()
	if _description.text.is_empty():
		_description.text = "説明文はありません。"
	show()


# 詳細を開いたときだけ、明示された消費・回復量を表示する。自動生成の射程は
# hide_help=on の本文にある発動距離や最低射程と食い違うことがあるので重ねない。
func _numbers(info: Dictionary) -> String:
	var values := PackedStringArray()
	var mp := str(info.get("mp", ""))
	if mp.is_valid_int() and int(mp) != 0:
		values.append(("MP回復 %d" % -int(mp)) if int(mp) < 0 else ("消費MP %d" % int(mp)))
	var reach := str(info.get("range", ""))
	if info.get("hide_help") != "on" and reach.is_valid_int() and int(reach) > 0:
		values.append("射程 %s" % reach)
	return "　".join(values)


func _close() -> void:
	if is_instance_valid(_outline):
		_outline.hide()
		_outline.queue_free()
	_outline = null
	_selected = null
	hide()
