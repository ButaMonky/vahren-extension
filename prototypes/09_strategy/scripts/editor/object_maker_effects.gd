# 「物を作る」の絵のエフェクト（定義の image_effects）：上から順に重ねがけする。足す・切る・並べ替え・消す・項目を変える。
#   かけ方と形は res://scripts/object_image_effects.gd（イベントの画面のフィルタ効果と同じ名前・項目・範囲・初期値）。
#   読み込むときに絵へかけるので、戦闘の重さは変わらない。下見も同じ作り方で描く。
extends RefCounted

const ImageEffects := preload("res://scripts/object_image_effects.gd")
const COLOR_OPTIONS := ["色", "光色", "縁色", "影色"]
const BOOL_OPTIONS := ["輝度を保持する", "輝度反転", "色相反転", "透明度反転"]

var maker
var box := VBoxContainer.new()


func _init(p_maker) -> void:
	maker = p_maker


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("絵のエフェクト（上から順にかける）"))
	form.add_child(maker.editor.make_note("色調補正・単色化・縁取り・影などを重ねます。読み込むときに絵へかけるので、戦闘の重さは変わりません。状態・季節・向きの絵にも同じようにかけます。"))
	box = VBoxContainer.new()
	box.name = "ObjectMakerEffects"
	form.add_child(box)
	_fill()


func list() -> Array:
	return (maker.draft.get("image_effects", []) as Array).duplicate(true) if maker.draft.get("image_effects") is Array else []


func _store(items: Array, key: String) -> void:
	if items.is_empty(): maker.draft.erase("image_effects")
	else: maker.draft["image_effects"] = items
	maker._changed(key)


func add(name: String) -> void:
	if not name in ImageEffects.SUPPORTED: return
	var items := list()
	items.append(ImageEffects.make(name))
	_store(items, "image_effects")
	_fill()


func remove(i: int) -> void:
	var items := list()
	if i < 0 or i >= items.size(): return
	items.remove_at(i)
	_store(items, "image_effects")
	_fill()


func move(i: int, d: int) -> void:
	var items := list()
	var j := i + d
	if i < 0 or j < 0 or i >= items.size() or j >= items.size(): return
	var t: Variant = items[i]
	items[i] = items[j]
	items[j] = t
	_store(items, "image_effects")
	_fill()


func set_enabled(i: int, on: bool) -> void:
	var items := list()
	if i < 0 or i >= items.size(): return
	items[i]["enabled"] = on
	_store(items, "image_effects.%d.enabled" % i)


func set_number(i: int, key: String, value: float) -> void:
	var items := list()
	if i < 0 or i >= items.size(): return
	var props: Dictionary = items[i].get("properties", {}) if items[i].get("properties") is Dictionary else {}
	props[key] = value
	items[i]["properties"] = props
	_store(items, "image_effects.%d.%s" % [i, key])


func set_option(i: int, key: String, value: Variant) -> void:
	var items := list()
	if i < 0 or i >= items.size(): return
	var opts: Dictionary = items[i].get("filter_options", {}) if items[i].get("filter_options") is Dictionary else {}
	opts[key] = value
	items[i]["filter_options"] = opts
	_store(items, "image_effects.%d.%s" % [i, key])


func _fill() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if maker.draft.is_empty(): return
	var shown := ImageEffects.effects_of(maker.draft)
	for i in shown.size():
		var e: Dictionary = shown[i]
		var head := HBoxContainer.new()
		head.name = "Effect_%d" % i
		var on := CheckBox.new()
		on.name = "EffectEnabled"
		on.text = String(e.filter_name)
		on.button_pressed = bool(e.enabled)
		on.toggled.connect(func(b: bool) -> void: set_enabled(i, b))
		head.add_child(on)
		for spec in [["EffectUp", "↑", -1], ["EffectDown", "↓", 1]]:
			var b := Button.new()
			b.name = spec[0]
			b.text = spec[1]
			b.disabled = (spec[2] < 0 and i == 0) or (spec[2] > 0 and i == shown.size() - 1)
			b.pressed.connect(func() -> void: move(i, spec[2]))
			head.add_child(b)
		var del := Button.new()
		del.name = "EffectRemove"
		del.text = "消す"
		del.pressed.connect(func() -> void: remove(i))
		head.add_child(del)
		box.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 2
		for f in ImageEffects.number_fields(e.filter_name):
			grid.add_child(maker.editor.make_label("　" + String(f[1])))
			var s := SpinBox.new()
			s.name = "EffectNumber_" + String(f[0])
			s.min_value = float(f[2])
			s.max_value = float(f[3])
			s.step = maxf(0.01, float(f[4]))
			s.value = float(e.properties.get(f[0], f[5]))
			s.custom_minimum_size.x = 110
			var key: String = f[0]
			s.value_changed.connect(func(v: float) -> void: set_number(i, key, v))
			grid.add_child(s)
		for key: String in e.filter_options:
			if key in COLOR_OPTIONS:
				grid.add_child(maker.editor.make_label("　" + key))
				var pick := ColorPickerButton.new()
				pick.name = "EffectColor_" + key
				pick.custom_minimum_size = Vector2(80, 26)
				var text := String(e.filter_options[key])
				pick.color = ImageEffects._color(text, Color(1, 1, 1, 0) if text == "" else Color.WHITE)
				pick.color_changed.connect(func(c: Color) -> void: set_option(i, key, c.to_html(false)))
				grid.add_child(pick)
			elif key in BOOL_OPTIONS:
				grid.add_child(maker.editor.make_label(""))
				var c := CheckBox.new()
				c.name = "EffectOption_" + key
				c.text = key
				c.button_pressed = bool(e.filter_options[key])
				c.toggled.connect(func(b: bool) -> void: set_option(i, key, b))
				grid.add_child(c)
		box.add_child(grid)
	var add_row := HBoxContainer.new()
	var pick := OptionButton.new()
	pick.name = "ObjectMakerEffectKind"
	for n in ImageEffects.SUPPORTED: pick.add_item(n)
	add_row.add_child(pick)
	var add_button := Button.new()
	add_button.name = "ObjectMakerAddEffect"
	add_button.text = "エフェクトを足す"
	add_button.pressed.connect(func() -> void: add(ImageEffects.SUPPORTED[maxi(0, pick.selected)]))
	add_row.add_child(add_button)
	box.add_child(add_row)
