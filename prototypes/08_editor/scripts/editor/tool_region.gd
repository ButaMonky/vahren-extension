# 四角（や円）を引いて作る道具のひな形。区域・効果範囲・配置区域がこれを使う。
# 左ドラッグで四角を引いて新しく作る。一覧で選んで、名前を変えたり消したりできる。
extends "res://scripts/editor/editor_tool.gd"

var selected := -1                # 一覧の中の番号
var _start := Vector2i(-1, -1)
var _end := Vector2i(-1, -1)
var _list: VBoxContainer
var _name_edit: LineEdit
var circle := false               # true なら、押した所を中心に円を引く


func uses_brush() -> bool:
	return false


# ---- 子の道具が決めるもの ----
func items() -> Array:            # 編集する物の配列（地図のもの）
	return []


func item_label(_it) -> String:
	return ""


func make_item(_rect: Rect2i, _center: Vector2, _radius: float):
	return null


func item_name(it) -> String:
	return String(it.get("name", ""))


func set_item_name(it, n: String) -> void:
	it["name"] = n


# 物の四角（円なら囲む四角）
func item_rect(it) -> Rect2i:
	if it.has("rect"):
		return it["rect"]
	var c: Vector2 = it["center"]
	var r: float = it["radius"]
	return Rect2i(floori(c.x - r), floori(c.y - r), ceili(r * 2), ceili(r * 2))


func add_item(it) -> int:
	items().append(it)
	return items().size() - 1


func remove_item(i: int) -> void:
	items().remove_at(i)


func default_name() -> String:
	return "区域"


# 新しく作った物に名前を付ける（戻り値を一覧に足す）
func name_new_item(it, n: String):
	set_item_name(it, n)
	return it


# 選んだ物の設定（効果・役割など）。子の道具が足す
func build_item_options(_box: VBoxContainer) -> void:
	pass


# ---- 共通 ----
func build_common(box: VBoxContainer, note: String) -> void:
	box.add_child(editor.make_note(note))
	build_item_options(box)
	box.add_child(editor.make_label("選んでいる物の名前"))
	_name_edit = LineEdit.new()
	_name_edit.text_submitted.connect(func(t: String) -> void: _rename(t))
	_name_edit.focus_exited.connect(func() -> void: _rename(_name_edit.text))
	box.add_child(_name_edit)
	box.add_child(editor.make_label("一覧"))
	_list = VBoxContainer.new()
	box.add_child(_list)
	refresh()


func _rename(t: String) -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size() or t.strip_edges() == "" or t == item_name(arr[selected]):
		return
	editor.begin_meta_edit()
	set_item_name(arr[selected], t.strip_edges())
	editor.end_meta_edit()
	refresh()


func refresh() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	for ch in _list.get_children():
		ch.queue_free()
	var arr := items()
	if selected >= arr.size():
		selected = -1
	for i in arr.size():
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = ("▶ " if i == selected else "") + item_label(arr[i])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.pressed.connect(func() -> void:
			selected = i
			editor.look_at_rect(item_rect(arr[i]))
			_sync()
			refresh())
		row.add_child(b)
		var del := Button.new()
		del.text = "消す"
		del.pressed.connect(func() -> void:
			editor.begin_meta_edit()
			remove_item(i)
			editor.end_meta_edit()
			selected = -1
			refresh())
		row.add_child(del)
		_list.add_child(row)
	if _name_edit != null and is_instance_valid(_name_edit):
		_name_edit.text = item_name(arr[selected]) if selected >= 0 else ""
		_name_edit.editable = selected >= 0


# 選んだ物が変わったとき、設定の欄をその物に合わせる（子の道具が使う）
func _sync() -> void:
	pass


func begin_stroke(start: Vector2i) -> void:
	_start = start
	_end = start


func apply(cells: Array[Vector2i]) -> void:
	if not cells.is_empty():
		_end = cells[0]


func end_stroke() -> void:
	if _start.x < 0:
		return
	var a := Vector2i(mini(_start.x, _end.x), mini(_start.y, _end.y))
	var b := Vector2i(maxi(_start.x, _end.x), maxi(_start.y, _end.y))
	var rect := Rect2i(a, b - a + Vector2i.ONE)
	var center := Vector2(_start) + Vector2(0.5, 0.5)
	var radius := maxf(0.7, center.distance_to(Vector2(_end) + Vector2(0.5, 0.5)))
	var it = make_item(rect, center, radius)
	_start = Vector2i(-1, -1)
	if it == null:
		return
	var names: Array = []
	for o in items():
		names.append(item_name(o))
	it = name_new_item(it, editor.unique_name(default_name(), names))
	selected = add_item(it)
	editor.meta_changed()
	refresh()


func draw_preview(node: Node2D) -> void:
	if _start.x < 0 or not editor._painting:
		return
	if circle:
		var c := Vector2(_start) + Vector2(0.5, 0.5)
		editor.draw_ground_circle(node, c, maxf(0.7, c.distance_to(Vector2(_end) + Vector2(0.5, 0.5))), Color(1, 1, 0.6, 0.9), Color(1, 1, 0.6, 0.15))
	else:
		var a := Vector2i(mini(_start.x, _end.x), mini(_start.y, _end.y))
		var b := Vector2i(maxi(_start.x, _end.x), maxi(_start.y, _end.y))
		editor.draw_ground_rect(node, Rect2i(a, b - a + Vector2i.ONE), Color(1, 1, 0.6, 0.9), Color(1, 1, 0.6, 0.15))


func pick(c: Vector2i) -> void:
	var arr := items()
	selected = -1
	for i in range(arr.size() - 1, -1, -1):
		if item_rect(arr[i]).has_point(c):
			selected = i
			break
	_sync()
	refresh()
