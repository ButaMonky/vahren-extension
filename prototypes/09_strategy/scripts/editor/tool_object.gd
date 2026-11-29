# 物（城壁・塔・階段・足場・橋・家・木など）を置く道具。
#   分類で絞り込んで選ぶ。高さを変えられる物（城壁など）は高さを、向きのある物（階段）は向きを決める
#   足場の物（城壁・塔・足場・橋）の上には、さらに物を積める（松明・旗・塔など）。上に乗ったユニットは高所に立つ
#   やり方：置く（クリック・ドラッグで続けて）／取り除く（いちばん上の物）／階段を引く（ドラッグした向きに、だんだん高くなる階段）
# カーソルの所に、置く物の絵を薄く出す
extends "res://scripts/editor/editor_tool.gd"

var current := ""
const Auto := preload("auto_object_actions.gd")
const Shapes := preload("shapes.gd")
enum Mode { PLACE, REMOVE, STAIRS, LINE, MOVE }
var mode := Mode.PLACE
var spacing := 1
var _moving := -1
var _auto_move := false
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
	hint = "[左ドラッグ] 配置・直線・移動　[右クリック] 物を拾う　[Q] 回転　[Esc] 直線・移動の取消"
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
	var toggle := CheckButton.new()
	toggle.name = "ShowAutoObjects"
	toggle.text = "自動の物を表示"
	toggle.button_pressed = editor.map.show_auto_objects
	toggle.toggled.connect(func(on: bool): Auto.show_objects(editor,on))
	box.add_child(toggle)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	var select := Button.new()
	select.text = "自動の物を選ぶ"
	select.pressed.connect(func(): Auto.select_all(editor))
	buttons.add_child(select)
	var fix := Button.new()
	fix.text = "すべて固定"
	fix.pressed.connect(func(): Auto.fix(editor,Vector2i.ZERO,true))
	buttons.add_child(fix)
	box.add_child(editor.make_label("やり方"))
	var modes := OptionButton.new()
	for caption in ["置く", "取り除く", "階段を引く", "直線に並べる", "物を移す"]:
		modes.add_item(caption)
	modes.select(mode)
	modes.item_selected.connect(func(i: int) -> void:
		mode = i
		if mode == Mode.STAIRS:
			current = "stairs_stone"
			height = -1
		editor._select_tool(editor.tool_i))
	box.add_child(modes)
	if mode == Mode.MOVE:
		box.add_child(editor.make_note("移したい物をつかみ、移動先で離します。Esc で取消。上に別の物が載っている土台は、上の物から移します。"))
		return
	if mode == Mode.LINE:
		box.add_child(editor.make_label("配置間隔（マス）"))
		var interval: SpinBox = editor._spin(1, 64, spacing)
		interval.value_changed.connect(func(v: float) -> void: spacing = int(v))
		box.add_child(interval)
		box.add_child(editor.make_note("始点から終点へドラッグ。置ける場所に順に並べます。Esc で取消。"))
	if mode == 2:
		box.add_child(editor.make_note("階段を引く：下の端から上の端へドラッグします。上の端の高さは下の「高さ」で決めます（城壁と同じ高さにすると、そのまま城壁に登れます）。1段の差は登れる差（%d）以下になるよう、長さを決めてください" % int(editor.data["rules"]["max_step"])))
	# 高さと向き
	var d := _def()
	if bool(d.get("adjustable", false)) or mode == 2:
		var hr := HBoxContainer.new()
		hr.add_child(editor.make_label("高さ"))
		_h_spin = preload("number_slider.gd").new()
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
			if mode in [Mode.REMOVE, Mode.STAIRS]:
				mode = Mode.PLACE
			editor._select_tool(editor.tool_i))
		grid.add_child(b)


func _h() -> int:
	return height if height >= 0 else int(_def().get("height", 6))


func begin_stroke(start: Vector2i) -> void:
	_stairs_start = start
	_moving = editor._object_at(start) if mode == Mode.MOVE else -1
	_auto_move = mode == Mode.MOVE and _moving < 0 and editor.map.show_auto_objects and editor.map.auto_source_at(start) >= 0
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


# 配置予定のマスを、始点から指定した間隔で拾う。
func _line_sites(last: Vector2i) -> Array[Vector2i]:
	var sites: Array[Vector2i] = []
	var path := Shapes.line_cells(_stairs_start, last, 0, editor.map)
	for i in range(0, path.size(), spacing):
		sites.append(path[i])
	return sites


# 下書きを消し、ボタンを離しても配置しない。
func handle_key(event: InputEventKey) -> bool:
	if editor._painting and event.keycode == KEY_ESCAPE and mode in [Mode.LINE, Mode.STAIRS, Mode.MOVE]:
		_stairs_start = Vector2i(-1, -1)
		return true
	return false


func end_stroke() -> void:
	if mode == Mode.MOVE:
		if _auto_move and _stairs_start.x >= 0:
			if editor._hover != _stairs_start and not Auto.move(editor,_stairs_start,editor._hover):
				editor._message("移せません。空きと地図の端を確認してください")
		elif _moving >= 0 and _stairs_start.x >= 0 and editor.map.in_bounds(editor._hover) and editor._hover != _stairs_start:
			if not editor.move_object(_moving, editor._hover - _stairs_start):
				editor._message("移せません。空き・地図の端・上に載った物を確認してください")
		_moving = -1
		return
	if mode == Mode.LINE and _stairs_start.x >= 0 and editor.map.in_bounds(editor._hover):
		var sites := _line_sites(editor._hover)
		var placed: int = editor.place_object_line(current, sites, height if _def().get("adjustable", false) else -1, dir)
		editor._message("%d 個配置・%d か所見送り" % [placed, sites.size() - placed])
		_stairs_start = Vector2i(-1, -1)
		return
	if mode != 2 or _stairs_start.x < 0:
		return
	if editor.map.in_bounds(editor._hover):
		_stairs_end = editor._hover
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


# Alt では最上段の物の種類を採り、高さ・向きの設定を保つ。
func sample_cell(c: Vector2i) -> void:
	var k: int = editor._object_at(c)
	if k < 0: return
	current = editor.map.objects[k]["id"]
	if category != "すべて": category = _def().get("category", "その他")
	editor._select_tool(editor.tool_i)


func pick(c: Vector2i) -> void:
	var k: int = editor._object_at(c)
	if k < 0:
		if editor.map.show_auto_objects and editor.map.auto_source_at(c) >= 0:
			var menu := PopupMenu.new()
			menu.add_item("固定にする")
			var map_ref: WeakRef = weakref(editor.map)
			menu.id_pressed.connect(func(_id):
				if map_ref.get_ref() == editor.map: Auto.fix(editor,c))
			menu.popup_hide.connect(menu.queue_free)
			editor._ui.add_child(menu)
			menu.position = Vector2i(editor.get_viewport().get_mouse_position())
			menu.popup()
		return
	var o: Dictionary = editor.map.objects[k]
	mode = Mode.PLACE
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
	if mode == Mode.MOVE:
		if editor._painting and _auto_move and _stairs_start.x >= 0:
			var ob: Dictionary = editor.map.auto_object_at(editor.map.auto_source_at(_stairs_start))
			if not ob.is_empty():
				var pos := Vector2i(ob.x,ob.y) + c - _stairs_start
				if editor.map.in_bounds(pos): _ghost(node,ob.id,pos,ob.h,ob.dir)
		elif editor._painting and _moving >= 0 and _stairs_start.x >= 0:
			var ob: Dictionary = editor.map.objects[_moving]
			var dest := Vector2i(ob.x, ob.y) + c - _stairs_start
			if editor.map.in_bounds(dest): _ghost(node, ob.id, dest, ob.h, ob.dir)
		return
	if mode == Mode.LINE and editor._painting:
		if _stairs_start.x >= 0:
			for site in _line_sites(c):
				_ghost(node, current, site, height if _def().get("adjustable", false) else -1, dir)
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
	var support := 0
	for offset in def.get("cells", [[0, 0]]):
		var cell := c + Vector2i(offset[0], offset[1])
		if editor.map.in_bounds(cell):
			support = maxi(support, editor.map.obj_add[editor.map.idx(cell)])
	var base: float = editor.view.renderer.ground_at(p.x, p.y) + support
	var at: Vector2 = editor.to_screen(p.x, p.y, base) - editor.object_foot(id, h, d)
	node.draw_texture(tex, at, Color(1, 1, 1, 0.55))
