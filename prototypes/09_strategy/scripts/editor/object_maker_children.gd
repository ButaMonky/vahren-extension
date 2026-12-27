extends RefCounted
# 「物を作る」の子の物とエフェクト（定義の children）の欄と下見。決まりは res://scripts/object_children.gd。
#   一行に一つ：種類（物・煙・火）、物の ID、ずれ（右下がり・左下がり）、持ち上げ、出る時、向きに合わせる、壊れても残す、消す。

const ObjectChildren := preload("res://scripts/object_children.gd")

var maker
var box := VBoxContainer.new()
var _art := {}   # 物の ID → [ImageTexture, 足元]


func _init(p_maker) -> void:
	maker = p_maker


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("子の物とエフェクト"))
	form.add_child(maker.editor.make_note("煙突の煙・門の上の旗・夜だけ灯る窓など、見た目だけの物を親に付けます。親と一緒に置かれ、向きに合わせて回り、親が壊れると消えます（残すこともできます）。占めるマス・通り方・体力には効きません。"))
	box = VBoxContainer.new()
	box.name = "ObjectMakerChildren"
	form.add_child(box)
	_fill()


func list() -> Array:
	var v: Variant = maker.draft.get("children")
	return (v as Array).duplicate(true) if v is Array else []


func _store(rows: Array, key := "children") -> void:
	if rows.is_empty(): maker.draft.erase("children")
	else: maker.draft["children"] = rows
	maker._changed(key)


func add_child_row(spec: Dictionary) -> void:
	var rows := list()
	rows.append(spec)
	_store(rows)
	_fill()


func set_field(index: int, key: String, value: Variant) -> void:
	var rows := list()
	if index < 0 or index >= rows.size(): return
	var spec: Dictionary = rows[index]
	if value == null: spec.erase(key)
	else: spec[key] = value
	rows[index] = spec
	_store(rows, "children.%d.%s" % [index, key])


func remove_row(index: int) -> void:
	var rows := list()
	if index < 0 or index >= rows.size(): return
	rows.remove_at(index)
	_store(rows)
	_fill()


func _fill() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var rows := list()
	for i in rows.size():
		box.add_child(_row(i, rows[i]))
	var add := Button.new()
	add.name = "ObjectMakerChildAdd"
	add.text = "子を足す"
	add.pressed.connect(func(): add_child_row({"effect": "smoke", "dx": 0.0, "dy": 0.0, "lift": 10}))
	box.add_child(add)


func _row(i: int, spec: Dictionary) -> Control:
	var panel := VBoxContainer.new()
	panel.name = "ObjectMakerChild_%d" % i
	var top := HBoxContainer.new()
	var kind := OptionButton.new()
	kind.name = "Kind"
	var current := "object" if spec.has("id") else String(spec.get("effect", "smoke"))
	for item in [["別の物", "object"], ["煙（粒）", "smoke"], ["火と煙（粒）", "fire"]]:
		kind.add_item(item[0])
		kind.set_item_metadata(kind.item_count - 1, item[1])
		if item[1] == current: kind.select(kind.item_count - 1)
	kind.item_selected.connect(func(k: int):
		var v := String(kind.get_item_metadata(k))
		var rows := list()
		var s: Dictionary = rows[i]
		s.erase("id")
		s.erase("effect")
		if v == "object": s["id"] = _first_object()
		else: s["effect"] = v
		rows[i] = s
		_store(rows)
		_fill())
	top.add_child(kind)
	if spec.has("id"):
		var pick := OptionButton.new()
		pick.name = "Object"
		pick.clip_text = true
		pick.custom_minimum_size = Vector2(180, 0)
		var ids: Array = maker.all_defs().keys()
		ids.sort()
		for id: String in ids:
			if id == maker.selected_id: continue
			var d: Dictionary = maker.all_defs()[id]
			if d.has("children"): continue
			pick.add_item("%s（%s）" % [d.get("name", id), id])
			pick.set_item_metadata(pick.item_count - 1, id)
			if id == String(spec.id): pick.select(pick.item_count - 1)
		pick.item_selected.connect(func(k: int): set_field(i, "id", String(pick.get_item_metadata(k))))
		top.add_child(pick)
	var remove := Button.new()
	remove.name = "Remove"
	remove.text = "消す"
	remove.pressed.connect(func(): remove_row(i))
	top.add_child(remove)
	panel.add_child(top)
	var nums := HBoxContainer.new()
	for f in [["Dx", "右下がり", "dx", -8.0, 8.0, 0.25], ["Dy", "左下がり", "dy", -8.0, 8.0, 0.25], ["Lift", "持ち上げ", "lift", 0.0, 200.0, 1.0]]:
		nums.add_child(maker.editor.make_label(f[1]))
		var s := SpinBox.new()
		s.name = f[0]
		s.min_value = f[3]
		s.max_value = f[4]
		s.step = f[5]
		s.value = float(spec.get(f[2], 0.0))
		var key: String = f[2]
		s.value_changed.connect(func(v: float): set_field(i, key, int(v) if key == "lift" else v))
		nums.add_child(s)
	panel.add_child(nums)
	var opts := HBoxContainer.new()
	opts.add_child(maker.editor.make_label("出る時"))
	var when := OptionButton.new()
	when.name = "When"
	for w: String in ObjectChildren.WHEN:
		when.add_item(ObjectChildren.WHEN_NAMES[w])
		when.set_item_metadata(when.item_count - 1, w)
		if w == String(spec.get("when", "always")): when.select(when.item_count - 1)
	when.item_selected.connect(func(k: int):
		var w := String(when.get_item_metadata(k))
		set_field(i, "when", null if w == "always" else w))
	opts.add_child(when)
	var follow := CheckBox.new()
	follow.name = "Follow"
	follow.text = "向きに合わせる"
	follow.button_pressed = bool(spec.get("follow_dir", true))
	follow.toggled.connect(func(on: bool): set_field(i, "follow_dir", null if on else false))
	opts.add_child(follow)
	var keep := CheckBox.new()
	keep.name = "Keep"
	keep.text = "壊れても残す"
	keep.button_pressed = bool(spec.get("keep_on_break", false))
	keep.toggled.connect(func(on: bool): set_field(i, "keep_on_break", true if on else null))
	opts.add_child(keep)
	panel.add_child(opts)
	panel.add_child(HSeparator.new())
	return panel


func _first_object() -> String:
	var ids: Array = maker.all_defs().keys()
	ids.sort()
	for id: String in ids:
		if id != maker.selected_id and not (maker.all_defs()[id] as Dictionary).has("children"): return id
	return ""


# 下見：子の絵 [ImageTexture, 足元] と、親の置き位置からの画面のずれ（下見の 1 倍の画素）。粒の子は印だけ
func preview_items(state: String, cell: Vector2) -> Array:
	var out: Array = []
	var parent := {"state": "" if state == "normal" else ("broken" if state == "burnt" else state), "_burnt": state == "burnt", "def": maker.draft}
	for spec: Dictionary in list():
		var child := {"_parent": parent, "_spec": spec}
		var lit := ObjectChildren.visible(child, 0.0) or ObjectChildren.visible(child, 1.0)
		if not lit: continue
		var off := ObjectChildren.offset_of(spec)
		var screen := Vector2((off.x - off.y) * cell.x * 0.5, (off.x + off.y) * cell.y * 0.5) - Vector2(0, float(spec.get("lift", 0)) * 2.0)
		if spec.has("id"):
			var id := String(spec.id)
			if not _art.has(id):
				var d: Dictionary = maker.all_defs().get(id, {})
				var art: Array = maker._def_art(id, d) if not d.is_empty() else [null, Vector2.ZERO]
				_art[id] = [ImageTexture.create_from_image(art[0]) if art[0] != null and not (art[0] as Image).is_empty() else null, art[1]]
			if _art[id][0] != null: out.append({"texture": _art[id][0], "foot": _art[id][1], "offset": screen, "when": String(spec.get("when", "always"))})
		else:
			out.append({"effect": String(spec.effect), "offset": screen, "when": String(spec.get("when", "always"))})
	return out
