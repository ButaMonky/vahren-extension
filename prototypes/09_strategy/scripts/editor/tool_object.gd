# 物（城壁・塔・階段・足場・橋・家・木など）を置く道具。
#   分類で絞り込んで選ぶ。高さを変えられる物（城壁など）は高さを、向きのある物（階段）は向きを決める
#   足場の物（城壁・塔・足場・橋）の上には、さらに物を積める（松明・旗・塔など）。上に乗ったユニットは高所に立つ
#   やり方：置く（クリック・ドラッグで続けて）／取り除く（いちばん上の物）／階段を引く（ドラッグした向きに、だんだん高くなる階段）
# カーソルの所に、置く物の絵を薄く出す
extends "res://scripts/editor/editor_tool.gd"

var current := ""
var mode := 0                   # 0 置く 1 取り除く 2 階段を引く
var height := -1                # -1 = 物の決まりの高さ
var dir := 0                    # 向き（0 東 1 南 2 西 3 北）
var category := "すべて"
var _stairs_start := Vector2i(-1, -1)
var _stairs_end := Vector2i(-1, -1)
var _list: VBoxContainer
var _h_spin: SpinBox
var _box: VBoxContainer


func _init() -> void:
	title = "物を置く"
	hint = "[左クリック/ドラッグ] 置く　[右クリック] その場所の物を拾う　[Q] 向きを回す"
	key = KEY_O


func uses_brush() -> bool:
	return false


func _def() -> Dictionary:
	return editor.map.object_defs.get(current, {})


func build_options(box: VBoxContainer) -> void:
	_box = box
	var defs: Dictionary = editor.map.object_defs
	if current == "" or not defs.has(current):
		for id in defs:
			current = id
			break
	box.add_child(editor.make_label("やり方"))
	var row := HBoxContainer.new()
	var g := ButtonGroup.new()
	for i in 3:
		var b := Button.new()
		b.text = ["置く", "取り除く", "階段を引く"][i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == mode
		b.pressed.connect(func() -> void:
			mode = i
			if mode == 2 and not _def().get("block", {}).get("pattern", "") == "steps":
				current = "stairs_stone"
			editor._select_tool(editor.tool_i))
		row.add_child(b)
	box.add_child(row)
	if mode == 2:
		box.add_child(editor.make_note("階段を引く：下の端から上の端へドラッグします。上の端の高さは下の「高さ」で決めます（城壁と同じ高さにすると、そのまま城壁に登れます）。1段の差は登れる差（%d）以下になるよう、長さを決めてください" % int(editor.data["rules"]["max_step"])))
	# 高さと向き
	var d := _def()
	if bool(d.get("adjustable", false)) or mode == 2:
		var hr := HBoxContainer.new()
		hr.add_child(editor.make_label("高さ"))
		_h_spin = SpinBox.new()
		_h_spin.min_value = 1
		_h_spin.max_value = 120
		_h_spin.value = height if height >= 0 else int(d.get("height", 6))
		_h_spin.suffix = "（%d px）" % int(_h_spin.value * 2)
		_h_spin.value_changed.connect(func(v: float) -> void:
			height = int(v)
			_h_spin.suffix = "（%d px）" % int(v * 2))
		hr.add_child(_h_spin)
		box.add_child(hr)
	if bool(d.get("directional", false)) or mode == 2:
		box.add_child(editor.make_label("向き（上る向き）"))
		var dr := HBoxContainer.new()
		var g2 := ButtonGroup.new()
		for i in 4:
			var b := Button.new()
			b.text = ["東", "南", "西", "北"][i]
			b.toggle_mode = true
			b.button_group = g2
			b.button_pressed = i == dir
			b.pressed.connect(func() -> void: dir = i)
			dr.add_child(b)
		box.add_child(dr)
	if not d.is_empty():
		var info := "足場（上に乗れる）" if bool(d.get("walkable", false)) else ("通れる" if bool(d.get("passable", true)) else "通れない")
		box.add_child(editor.make_note("%s：%s。占めるマス %d" % [String(d.get("name", current)), info, d.get("cells", [[0, 0]]).size()]))
	box.add_child(HSeparator.new())
	# 分類と一覧
	var cats := ["すべて"]
	for id in defs:
		var c := String(defs[id].get("category", "その他"))
		if not cats.has(c):
			cats.append(c)
	var ob := OptionButton.new()
	for i in cats.size():
		ob.add_item(cats[i])
		if cats[i] == category:
			ob.selected = i
	ob.item_selected.connect(func(i: int) -> void:
		category = cats[i]
		_fill_list())
	box.add_child(ob)
	_list = VBoxContainer.new()
	box.add_child(_list)
	_fill_list()


func _fill_list() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	var defs: Dictionary = editor.map.object_defs
	var grid := GridContainer.new()
	grid.columns = 2
	_list.add_child(grid)
	var g := ButtonGroup.new()
	for id in defs:
		var def: Dictionary = defs[id]
		if category != "すべて" and String(def.get("category", "その他")) != category:
			continue
		var b := Button.new()
		b.text = String(def.get("name", id))
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = id == current
		b.icon = editor.object_icon(id)
		b.expand_icon = false
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(124, 40)
		b.tooltip_text = "%s（%s）" % [String(def.get("name", id)), String(def.get("world", ""))]
		b.pressed.connect(func() -> void:
			current = id
			height = -1
			if mode == 1:
				mode = 0
			editor._select_tool(editor.tool_i))
		grid.add_child(b)


func _h() -> int:
	return height if height >= 0 else int(_def().get("height", 6))


func begin_stroke(start: Vector2i) -> void:
	_stairs_start = start
	_stairs_end = start


func apply(cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	match mode:
		0:
			editor.place_object(current, cells[0], height if bool(_def().get("adjustable", false)) else -1, dir)
		1:
			editor.remove_object_at(cells[0])
		2:
			_stairs_end = cells[0]


func end_stroke() -> void:
	if mode != 2 or _stairs_start.x < 0:
		return
	var line := _line(_stairs_start, _stairs_end)
	var n := line.size()
	if n == 0:
		return
	# 上る向き：ドラッグの向き
	var d := _stairs_end - _stairs_start
	var up := 0
	if absi(d.x) >= absi(d.y):
		up = 0 if d.x >= 0 else 2
	else:
		up = 1 if d.y >= 0 else 3
	var top := _h()
	for k in n:
		var hk := maxi(1, int(round(float(top) * float(k + 1) / float(n))))
		editor.place_object("stairs_stone", line[k], hk, up)
	_stairs_start = Vector2i(-1, -1)


# 縦か横のまっすぐな線（長い方の向きにそろえる）
func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := b - a
	if absi(d.x) >= absi(d.y):
		var s := 1 if d.x >= 0 else -1
		for i in absi(d.x) + 1:
			out.append(Vector2i(a.x + i * s, a.y))
	else:
		var s := 1 if d.y >= 0 else -1
		for i in absi(d.y) + 1:
			out.append(Vector2i(a.x, a.y + i * s))
	return out


func pick(c: Vector2i) -> void:
	var k: int = editor._object_at(c)
	if k < 0:
		return
	var o: Dictionary = editor.map.objects[k]
	current = o["id"]
	height = int(o.get("h", -1))
	dir = int(o.get("dir", 0))
	editor._select_tool(editor.tool_i)


func status_text() -> String:
	if mode == 2:
		return "階段を引く：下の端から上の端へドラッグ（上の端の高さ %d）" % _h()
	return ""


# カーソルの所に、置く物の絵を薄く出す
func draw_preview(node: Node2D) -> void:
	var c: Vector2i = editor._hover
	if c.x < 0 or current == "":
		return
	if mode == 2 and editor._painting and _stairs_start.x >= 0:
		var line := _line(_stairs_start, _stairs_end)
		for k in line.size():
			var hk := maxi(1, int(round(float(_h()) * float(k + 1) / float(line.size()))))
			_ghost(node, "stairs_stone", line[k], hk, 0)
		return
	if mode == 1:
		return
	var d := _def()
	_ghost(node, current, c, height if bool(d.get("adjustable", false)) else -1, dir)


func _ghost(node: Node2D, id: String, c: Vector2i, h: int, d: int) -> void:
	var def: Dictionary = editor.map.object_defs[id]
	var tex: Texture2D = editor.object_texture(id, h, d)
	if tex == null:
		return
	var anchor: Array = def.get("anchor", [0.5, 0.5])
	var p := Vector2(c.x + float(anchor[0]), c.y + float(anchor[1]))
	var i: int = editor.map.idx(c)
	var base: float = editor.view.renderer.ground_at(p.x, p.y) + float(editor.map.obj_add[i])
	var at: Vector2 = editor.view.world(p.x, p.y, base) - editor.object_foot(id, h, d)
	node.draw_texture(tex, at, Color(1, 1, 1, 0.55))
