extends RefCounted
# 「物を作る」の状態ごとの姿（定義の states）と、移り変わりの図。
#   図：通常 →（壊れかけの割合）→ 壊れかけ →（燃え始めの割合）→ 燃える → 壊れた／燃え尽きた。箱を押すとその状態を下見して直せる。
#   直せるもの：その状態の絵（取り込む・外す・足元の点）、性質（高さ・通れる・上に乗れる）、占めるマス。
#   壊れたの性質（通れる・高さ）は前からの「壊れた後」の欄（定義の broken）で決める。決まりは res://scripts/object_states.gd。

const ObjectStates := preload("res://scripts/object_states.gd")
const Structures := preload("res://scripts/structures.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const GRID := 8

var maker
var editing := "normal"          # 直している状態
var graph: StateGraph
var box := VBoxContainer.new()   # 直す欄（状態を選ぶたびに作り直す）
var dialog := FileDialog.new()
var _textures := {}              # 絵のパス → [ImageTexture, 大きさ]


func _init(p_maker) -> void:
	maker = p_maker
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	dialog.title = "この状態の絵を選ぶ"
	dialog.file_selected.connect(func(path: String): import_image(editing, path))
	maker.add_child(dialog)


# 状態の移り変わりを図で描く。maker.draft を読むだけ
class StateGraph extends Control:
	var section
	const BOX := Vector2(112, 46)
	const GAP := Vector2(34, 26)

	func _init() -> void:
		custom_minimum_size = Vector2(4 * BOX.x + 3 * GAP.x + 16, 2 * BOX.y + GAP.y + 16)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func shown() -> Array:
		var d: Dictionary = section.maker.draft
		if int(d.get("hp", 0)) <= 0: return ["normal"]
		return ["normal", "damaged", "burning", "broken", "burnt"] if bool(d.get("burnable", false)) else ["normal", "damaged", "broken"]

	func box_of(st: String) -> Rect2:
		var list := shown()
		var col := list.find(st)
		var row := 0
		if st == "burnt":
			col = list.find("broken")
			row = 1
		return Rect2(Vector2(8, 8) + Vector2(col * (BOX.x + GAP.x), row * (BOX.y + GAP.y)), BOX)

	func _arrow(a: Rect2, b: Rect2, text: String) -> void:
		var from := Vector2(a.end.x, a.get_center().y) if absf(a.position.y - b.position.y) < 1.0 else Vector2(a.get_center().x, a.end.y)
		var to := Vector2(b.position.x, b.get_center().y) if absf(a.position.y - b.position.y) < 1.0 else Vector2(b.position.x, b.get_center().y)
		if a.position.y < b.position.y - 1.0: from = Vector2(a.end.x - 12, a.end.y)
		var c := Color("#c9d1d9")
		draw_line(from, to, c, 2.0)
		var dir := (to - from).normalized()
		draw_colored_polygon(PackedVector2Array([to, to - dir * 8 + dir.orthogonal() * 4, to - dir * 8 - dir.orthogonal() * 4]), c)
		var font := get_theme_default_font()
		draw_string(font, (from + to) * 0.5 + Vector2(-GAP.x * 0.5 + 2, -4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e6c07b"))

	func _draw() -> void:
		var d: Dictionary = section.maker.draft
		if d.is_empty(): return
		var list := shown()
		var font := get_theme_default_font()
		if list.size() == 1:
			draw_string(font, Vector2(8, 24), "体力が0なので、状態は変わりません（体力を入れると図が出ます）", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#c9d1d9"))
			return
		var burnable := bool(d.get("burnable", false))
		_arrow(box_of("normal"), box_of("damaged"), "%d%%" % roundi(Structures.damaged_ratio(d) * 100))
		if burnable:
			_arrow(box_of("damaged"), box_of("burning"), "%d%%" % roundi(Structures.burning_ratio(d) * 100))
			_arrow(box_of("burning"), box_of("broken"), "0")
			_arrow(box_of("burning"), box_of("burnt"), "0")
		else:
			_arrow(box_of("damaged"), box_of("broken"), "0")
		for st: String in list:
			var r := box_of(st)
			var on: bool = st == section.editing
			draw_rect(r, Color("#2f6f8f") if on else Color("#30363d"))
			draw_rect(r, Color("#58a6ff") if on else Color("#6e7681"), false, 2.0 if on else 1.0)
			draw_string(font, r.position + Vector2(8, 18), ObjectStates.NAMES[st], HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 12, 14, Color.WHITE)
			draw_string(font, r.position + Vector2(8, 37), section.caption(st), HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 12, 11, Color("#c9d1d9"))

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT: return
		for st: String in shown():
			if box_of(st).has_point(click.position):
				section.choose(st)
				accept_event()
				return


# 箱の二行目：差し替え・自分の絵・自動の絵
func caption(st: String) -> String:
	if st == "normal": return "もとの姿"
	var transitions: Variant = maker.draft.get("transitions", {})
	var key := "broken" if st == "burnt" else st
	if transitions is Dictionary and String(transitions.get(key, "")) != "":
		return "→ " + String(transitions[key])
	var e := ObjectStates.extra(maker.draft, st)
	var parts: Array = []
	parts.append("絵あり" if e.has("image") else ("壊れたと同じ" if st == "burnt" else "自動の絵"))
	for k in ObjectStates.SHAPE_KEYS:
		if e.has(k):
			parts.append("形も")
			break
	return "・".join(parts)


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("状態ごとの姿と移り変わり"))
	form.add_child(maker.editor.make_note("箱を押すと、その状態を下見して、絵・高さ・通り方・占めるマスを変えられます。書かない所は自動（暗くする・瓦礫）か、通常と同じです。"))
	graph = StateGraph.new()
	graph.name = "ObjectMakerStateGraph"
	graph.section = self
	form.add_child(graph)
	box = VBoxContainer.new()
	box.name = "ObjectMakerStateBox"
	form.add_child(box)
	if not graph.shown().has(editing): editing = "normal"
	_fill()


# 状態を選ぶ：下見と直す欄を合わせる
func choose(st: String) -> void:
	editing = st
	maker.show_state(st)
	var button: Button = maker.find_child("ObjectMakerState_" + st, true, false)
	if button != null: button.set_pressed_no_signal(true)
	_fill()


func _fill() -> void:
	if graph != null: graph.queue_redraw()
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if editing == "normal" or maker.draft.is_empty(): return
	var st := editing
	var e := ObjectStates.extra(maker.draft, st)
	var name: String = ObjectStates.NAMES[st]
	var row := HBoxContainer.new()
	var pick := Button.new()
	pick.name = "ObjectMakerStateImage"
	pick.text = "「%s」の絵を取り込む…" % name
	pick.pressed.connect(func(): dialog.popup_centered_ratio(0.6))
	row.add_child(pick)
	if e.has("image"):
		var clear := Button.new()
		clear.name = "ObjectMakerStateImageClear"
		clear.text = "絵を外す（自動の絵に戻す）"
		clear.pressed.connect(func(): set_value(st, "image", null); set_value(st, "foot", null); _fill())
		row.add_child(clear)
	box.add_child(row)
	if e.has("image"):
		var foot: Array = e.get("foot", maker.draft.get("foot", [0, 0]))
		for axis in 2:
			_spin(["ObjectMakerStateFootX", "ObjectMakerStateFootY"][axis], ["この絵の足元（横）", "この絵の足元（縦）"][axis], float(foot[axis]), -512, 2048,
				func(v: float):
					var f: Array = ObjectStates.extra(maker.draft, st).get("foot", maker.draft.get("foot", [0, 0])).duplicate()
					f[axis] = int(v)
					set_value(st, "foot", f))
	if st == "broken":
		box.add_child(maker.editor.make_note("壊れたときの通れる・上に乗れる・高さは、下の「壊れた後」で決めます。"))
	else:
		var own := e.has("height") or e.has("passable") or e.has("walkable")
		var shape := CheckBox.new()
		shape.name = "ObjectMakerStateShape"
		shape.text = "高さ・通り方を通常から変える"
		shape.button_pressed = own
		shape.toggled.connect(func(on: bool):
			var base: Dictionary = ObjectStates.props(maker.draft, "broken") if st == "burnt" else maker.draft
			for k in ["height", "passable", "walkable"]:
				set_value(st, k, base.get(k, {"height": 0, "passable": true, "walkable": false}[k]) if on else null)
			_fill())
		box.add_child(shape)
		if own:
			var p := ObjectStates.props(maker.draft, st)
			_spin("ObjectMakerStateHeight", "高さ", float(p.get("height", 0)), 0, 120, func(v: float): set_value(st, "height", int(v)))
			for spec in [["ObjectMakerStatePassable", "通れる", "passable", true], ["ObjectMakerStateWalkable", "上に乗れる（足場）", "walkable", false]]:
				var c := CheckBox.new()
				c.name = spec[0]
				c.text = spec[1]
				c.button_pressed = bool(p.get(spec[2], spec[3]))
				c.toggled.connect(func(on: bool): set_value(st, spec[2], on))
				box.add_child(c)
	var cells_own := e.has("cells")
	var cells_check := CheckBox.new()
	cells_check.name = "ObjectMakerStateCells"
	cells_check.text = "占めるマスを通常から変える（倒れた木・崩れた塔など）"
	cells_check.button_pressed = cells_own
	cells_check.toggled.connect(func(on: bool):
		set_value(st, "cells", (maker.draft.get("cells", [[0, 0]]) as Array).duplicate(true) if on else null)
		_fill())
	box.add_child(cells_check)
	if cells_own:
		var grid := GridContainer.new()
		grid.name = "ObjectMakerStateCellGrid"
		grid.columns = GRID
		var on := {}
		for c in e.cells: on[Vector2i(int(c[0]), int(c[1]))] = true
		for y in GRID:
			for x in GRID:
				var b := Button.new()
				b.name = "StateCell_%d_%d" % [x, y]
				b.toggle_mode = true
				b.custom_minimum_size = Vector2(24, 20)
				b.button_pressed = on.has(Vector2i(x, y))
				var lit := StyleBoxFlat.new()
				lit.bg_color = Color("#c08a4a")
				b.add_theme_stylebox_override("pressed", lit)
				b.add_theme_stylebox_override("hover_pressed", lit)
				b.toggled.connect(func(pressed: bool): toggle_cell(st, Vector2i(x, y), pressed))
				grid.add_child(b)
		box.add_child(grid)


func _spin(node_name: String, caption_text: String, value: float, lo: float, hi: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(maker.editor.make_label(caption_text))
	var s := SpinBox.new()
	s.name = node_name
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.value_changed.connect(on_change)
	row.add_child(s)
	box.add_child(row)


# states[st][key] を value にする（null なら消す）。空になった状態・states は消す
func set_value(st: String, key: String, value: Variant) -> void:
	var all: Dictionary = (maker.draft.get("states", {}) as Dictionary).duplicate(true) if maker.draft.get("states") is Dictionary else {}
	var e: Dictionary = all.get(st, {}) if all.get(st) is Dictionary else {}
	if value == null:
		if not e.has(key): return
		e.erase(key)
	else: e[key] = value
	if e.is_empty(): all.erase(st)
	else: all[st] = e
	if all.is_empty(): maker.draft.erase("states")
	else: maker.draft["states"] = all
	maker._state_textures.clear()
	maker._changed("states.%s.%s" % [st, key])
	if graph != null: graph.queue_redraw()


func toggle_cell(st: String, c: Vector2i, pressed: bool) -> void:
	var cells: Array = (ObjectStates.extra(maker.draft, st).get("cells", []) as Array).duplicate(true)
	var found := -1
	for i in cells.size():
		if int(cells[i][0]) == c.x and int(cells[i][1]) == c.y: found = i
	if pressed and found < 0: cells.append([c.x, c.y])
	elif not pressed and found >= 0: cells.remove_at(found)
	cells.sort_custom(func(a, b): return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	set_value(st, "cells", cells)


# 状態の絵を世界のフォルダ objects/<ID>_<状態>.png に写し、足元は絵の下の真ん中にする
func import_image(st: String, source: String) -> bool:
	if st == "normal" or maker.selected_id == "": return false
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null or img.is_empty():
		maker._message.text = "画像を読めません：" + source
		return false
	var dir: String = maker.root.path_join(maker.world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var file := "%s_%s.png" % [maker.selected_id, st]
	if img.save_png(dir.path_join(file)) != OK:
		maker._message.text = "画像を保存できません"
		return false
	_textures.erase(dir.path_join(file))
	set_value(st, "image", "objects/" + file)
	set_value(st, "foot", [img.get_width() / 2, img.get_height() - 2])
	maker._message.text = "「%s」の絵を取り込みました" % ObjectStates.NAMES[st]
	_fill()
	return true


# 下見用：状態の絵 [ImageTexture, 足元]。無ければ空
func texture(st: String) -> Array:
	var e := ObjectStates.extra(maker.draft, st)
	if not e.has("image") and st == "burnt": e = ObjectStates.extra(maker.draft, "broken")
	if not e.has("image"): return []
	var path := String(e.image)
	if not path.begins_with("res://") and not path.is_absolute_path(): path = maker.root.path_join(maker.world).path_join(path)
	if not _textures.has(path):
		if not FileAccess.file_exists(path): return []
		var img := TilesetRes.load_png(path)
		if img == null: return []
		_textures[path] = ImageTexture.create_from_image(img)
	var f: Array = e.get("foot", maker.draft.get("foot", [0, 0]))
	return [_textures[path], Vector2(float(f[0]), float(f[1]))]
