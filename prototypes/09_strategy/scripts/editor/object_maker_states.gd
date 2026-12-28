extends RefCounted
# 「物を作る」の状態ごとの姿（定義の states）と、移り変わりの図。
#   図：通常 →（壊れかけの割合）→ 壊れかけ →（燃え始めの割合）→ 燃える → 壊れた／燃え尽きた。箱を押すとその状態を下見して直せる。
#   直せるもの：その状態の絵（取り込む・外す・足元の点）、性質（高さ・通れる・上に乗れる）、占めるマス。
#   壊れたの性質（通れる・高さ）は前からの「壊れた後」の欄（定義の broken）で決める。決まりは res://scripts/object_states.gd。
#   足せる状態（定義の custom_states、#3121）：名前と、移る合図（体力の割合・天気・季節・イベント）を決め、姿と性質は同じ欄で直す。

const ObjectStates := preload("res://scripts/object_states.gd")
const Structures := preload("res://scripts/structures.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const GRID := 8

var maker
var editing := "normal"          # 直している状態
var graph: StateGraph
var box := VBoxContainer.new()   # 直す欄（状態を選ぶたびに作り直す）
var custom_box := VBoxContainer.new()   # 足せる状態の一覧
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
	custom_box = VBoxContainer.new()
	custom_box.name = "ObjectMakerCustomStates"
	form.add_child(custom_box)
	box = VBoxContainer.new()
	box.name = "ObjectMakerStateBox"
	form.add_child(box)
	if not graph.shown().has(editing) and not _is_custom(editing): editing = "normal"
	_fill_custom()
	_fill()


func _is_custom(st: String) -> bool:
	return ObjectStates.custom_states(maker.draft).any(func(c: Dictionary) -> bool: return c.id == st)


const WEATHERS := ["rain", "snow", "storm"]
const WEATHER_NAMES := {"rain": "雨", "snow": "雪", "storm": "嵐"}
const SEASONS := ["spring", "summer", "autumn", "winter"]


# 足せる状態の一覧：名前・移る合図・下見・消す、と「状態を足す」
func _fill_custom() -> void:
	for c in custom_box.get_children():
		custom_box.remove_child(c)
		c.queue_free()
	if maker.draft.is_empty(): return
	custom_box.add_child(maker.editor.make_label("足せる状態（倒木・凍る・溶けるなど）"))
	var list := ObjectStates.custom_states(maker.draft)
	for i in list.size():
		var cs: Dictionary = list[i]
		var row := HBoxContainer.new()
		row.name = "CustomState_%s" % cs.id
		var name := LineEdit.new()
		name.name = "CustomStateName"
		name.text = cs.name
		name.custom_minimum_size.x = 90
		name.text_submitted.connect(func(t: String) -> void: set_custom(i, "name", t.strip_edges() if t.strip_edges() != "" else cs.id))
		name.focus_exited.connect(func() -> void:
			if name.text.strip_edges() != "" and name.text.strip_edges() != cs.name: set_custom(i, "name", name.text.strip_edges()))
		row.add_child(name)
		var when := OptionButton.new()
		when.name = "CustomStateWhen"
		for w in ObjectStates.CUSTOM_WHEN:
			when.add_item(ObjectStates.CUSTOM_WHEN_NAMES[w])
		when.select(ObjectStates.CUSTOM_WHEN.find(cs.when))
		when.item_selected.connect(func(k: int) -> void: set_custom(i, "when", ObjectStates.CUSTOM_WHEN[k]))
		row.add_child(when)
		match String(cs.when):
			"hp":
				var below := SpinBox.new()
				below.name = "CustomStateBelow"
				below.min_value = 1
				below.max_value = 99
				below.suffix = "% 未満"
				below.custom_minimum_size.x = 110
				below.value = roundi(float(cs.below))
				below.value_changed.connect(func(v: float) -> void: set_custom(i, "below", int(v)))
				row.add_child(below)
			"weather", "season":
				var pick := OptionButton.new()
				pick.name = "CustomStateWhich"
				var keys: Array = WEATHERS if cs.when == "weather" else SEASONS
				for k in keys: pick.add_item(WEATHER_NAMES[k] if cs.when == "weather" else ObjectStates.LOOK_NAMES[k])
				var cur := String(cs.get(cs.when, ""))
				pick.select(maxi(0, keys.find(cur)))
				pick.item_selected.connect(func(k: int) -> void: set_custom(i, String(cs.when), keys[k]))
				row.add_child(pick)
		var view := Button.new()
		view.name = "CustomStateView"
		view.text = "姿を直す"
		view.pressed.connect(func() -> void: choose(String(cs.id)))
		row.add_child(view)
		var del := Button.new()
		del.name = "CustomStateRemove"
		del.text = "消す"
		del.pressed.connect(func() -> void: remove_custom(i))
		row.add_child(del)
		custom_box.add_child(row)
	var add := Button.new()
	add.name = "ObjectMakerAddState"
	add.text = "状態を足す"
	add.tooltip_text = "名前を付けた状態を足します。体力の割合・天気・季節で移るか、イベントから変えます（イベントからの切り替えは #3120 の関数が決まってから効きます）"
	add.pressed.connect(func() -> void: add_custom())
	custom_box.add_child(add)


# 足せる状態を足す（体力の割合 30% 未満で移る「新しい状態」）。戻り値は id
func add_custom(when := "hp") -> String:
	var all: Array = (maker.draft.get("custom_states", []) as Array).duplicate(true) if maker.draft.get("custom_states") is Array else []
	var n := all.size() + 1
	var used := {}
	for c in all: if c is Dictionary: used[String(c.get("id", ""))] = true
	while used.has("state_%d" % n): n += 1
	var id := "state_%d" % n
	var entry := {"id": id, "name": "新しい状態 %d" % n, "when": when}
	if when == "hp": entry["below"] = 30
	elif when == "weather": entry["weather"] = "snow"
	elif when == "season": entry["season"] = "winter"
	all.append(entry)
	maker.draft["custom_states"] = all
	maker._changed("custom_states")
	_fill_custom()
	return id


func set_custom(i: int, key: String, value: Variant) -> void:
	var all: Array = (maker.draft.get("custom_states", []) as Array).duplicate(true)
	if i < 0 or i >= all.size() or not all[i] is Dictionary: return
	var e: Dictionary = all[i]
	if e.get(key) == value: return
	e[key] = value
	if key == "when":
		for k in ["below", "weather", "season"]: e.erase(k)
		if value == "hp": e["below"] = 30
		elif value == "weather": e["weather"] = "snow"
		elif value == "season": e["season"] = "winter"
	maker.draft["custom_states"] = all
	maker._changed("custom_states.%d.%s" % [i, key])
	if key == "when": _fill_custom()


# 足せる状態を消す（その状態の姿 states[id] も消す）
func remove_custom(i: int) -> void:
	var all: Array = (maker.draft.get("custom_states", []) as Array).duplicate(true)
	if i < 0 or i >= all.size(): return
	var id := String((all[i] as Dictionary).get("id", "")) if all[i] is Dictionary else ""
	all.remove_at(i)
	if all.is_empty(): maker.draft.erase("custom_states")
	else: maker.draft["custom_states"] = all
	if id != "" and maker.draft.get("states") is Dictionary:
		var st: Dictionary = (maker.draft.states as Dictionary).duplicate(true)
		st.erase(id)
		if st.is_empty(): maker.draft.erase("states")
		else: maker.draft["states"] = st
	maker._changed("custom_states")
	if editing == id: editing = "normal"
	_fill_custom()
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
	var name: String = ObjectStates.name_of(maker.draft, st)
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
