# 地点（名前つきの点）を置く道具。地点そのものは何もしない。イベントなどが名前で呼ぶための目印
extends "res://scripts/editor/editor_tool.gd"

var selected := ""
var _name_edit: LineEdit
var _list: VBoxContainer


func _init() -> void:
	title = "地点"
	hint = "[左クリック] 選んでいる地点をそこへ動かす（選んでいなければ新しく置く）　[右クリック] 近くの地点を選ぶ"
	key = KEY_P


func uses_brush() -> bool:
	return false


func build_options(box: VBoxContainer) -> void:
	box.add_child(editor.make_note("地点は名前つきの目印です。「援軍は北の門から出る」「祭壇に着いたら勝ち」のように、イベントが名前で呼びます"))
	box.add_child(editor.make_label("新しく置く地点の名前"))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "例：北の門"
	box.add_child(_name_edit)
	var new_b := Button.new()
	new_b.text = "新しい地点を置く（選ぶのをやめる）"
	new_b.pressed.connect(func() -> void:
		selected = ""
		_refresh())
	box.add_child(new_b)
	box.add_child(editor.make_label("地点の一覧"))
	_list = VBoxContainer.new()
	box.add_child(_list)
	_refresh()


func _refresh() -> void:
	if _list == null:
		return
	for ch in _list.get_children():
		ch.queue_free()
	var names: Array = editor.map.points.keys()
	names.sort()
	for n in names:
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = ("▶ " if n == selected else "") + String(n)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			selected = n
			editor.look_at_cell(editor.map.points[n])
			_refresh())
		row.add_child(b)
		var del := Button.new()
		del.text = "消す"
		del.pressed.connect(func() -> void:
			editor.begin_meta_edit()
			editor.map.points.erase(n)
			editor.end_meta_edit()
			if selected == n:
				selected = ""
			_refresh())
		row.add_child(del)
		_list.add_child(row)


func apply(cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	var p := Vector2(cells[0]) + Vector2(0.5, 0.5)
	if selected == "" or not editor.map.points.has(selected):
		var n := _name_edit.text.strip_edges() if _name_edit != null else ""
		if n == "":
			n = "地点"
		selected = editor.unique_name(n, editor.map.points.keys())
		if _name_edit != null:
			_name_edit.text = ""
	editor.map.points[selected] = p
	editor.meta_changed()
	_refresh()


func pick(c: Vector2i) -> void:
	var best := ""
	var bd := 3.0
	for n in editor.map.points:
		var d: float = (editor.map.points[n] as Vector2).distance_to(Vector2(c) + Vector2(0.5, 0.5))
		if d < bd:
			bd = d
			best = n
	selected = best
	_refresh()
