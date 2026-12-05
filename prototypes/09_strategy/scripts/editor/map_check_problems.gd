# 保存の時に地図の検査で注意があった時、画面の右下に出す「問題」の一覧（#823）。
# 項目を押すと地図のその場所へ飛ぶ（Godot・VS Code の「問題」欄と同じ）。窓ではないので操作を止めない。
extends PanelContainer

const MapPanel := preload("res://scripts/editor/panel_map.gd")

var editor
var results: Array = []
var _list: VBoxContainer
var _title: Label


func _ready() -> void:
	name = "MapCheckProblems"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1d222b")
	style.border_color = Color("#d8a94a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	close.name = "MapCheckProblemsClose"
	close.text = "×"
	close.tooltip_text = "閉じる（データ →「この地図」でもう一度見られます）"
	close.pressed.connect(clear_results)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func _clear_rows() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func clear_results() -> void:
	results = []
	_clear_rows()
	hide()


func show_results(found: Array) -> void:
	_clear_rows()
	results = found
	_title.text = "地図の検査：注意 %d 件（押すとその場所へ）" % found.size()
	for r: Dictionary in found:
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var mark := "✖ " if String(r.get("level", "")) == "error" else "⚠ "
		var cells: Array = r.get("cells", [])
		var where := "" if cells.is_empty() else "（%d, %d%s）" % [cells[0].x, cells[0].y, "" if cells.size() == 1 else " ほか %d マス" % (cells.size() - 1)]
		row.text = mark + String(r.get("message", "")) + where
		row.tooltip_text = row.text
		row.disabled = cells.is_empty()
		row.pressed.connect(focus.bind(r))
		_list.add_child(row)
	var shown: int = mini(found.size(), 6)
	(_list.get_parent() as ScrollContainer).custom_minimum_size.y = 34 * shown
	reset_size()
	show()
	_place()


# 項目の場所へ地図を動かす。動かし方は「この地図」の検査の結果と同じ。
func focus(r: Dictionary) -> void:
	if not visible or not results.has(r):
		return
	var mover := MapPanel.new()
	mover.editor = editor
	mover.focus(r)


func _place() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	var area := parent.size if parent.size != Vector2.ZERO else get_viewport_rect().size
	position = area - size - Vector2(16, 64)
