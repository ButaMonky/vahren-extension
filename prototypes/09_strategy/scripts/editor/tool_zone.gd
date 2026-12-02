# 効果範囲（その中にいるユニットに効果がかかる場所）を作る道具。四角か円
extends "res://scripts/editor/tool_region.gd"

var effect := "guard"
var _effect_buttons := {}


func _init() -> void:
	title = "効果範囲"
	hint = "[左ドラッグ] 四角を引く（円のときは押した所が中心）　[右クリック] その場所の効果範囲を選ぶ"
	key = KEY_Z


func build_options(box: VBoxContainer) -> void:
	build_common(box, "効果範囲の中にいるユニットに効果がかかります（入っている間だけ）。地形そのものの効果（毒沼の毒など）と合わせてかかります")


func build_item_options(box: VBoxContainer) -> void:
	box.add_child(editor.make_label("新しく作る形"))
	var row := HBoxContainer.new()
	var g := ButtonGroup.new()
	for i in 2:
		var b := Button.new()
		b.text = ["四角", "円"][i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = circle == (i == 1)
		b.pressed.connect(func() -> void: circle = i == 1)
		row.add_child(b)
	box.add_child(row)
	box.add_child(editor.make_label("効果（選んでいる物にも反映）"))
	var grid := GridContainer.new()
	grid.columns = 2
	var g2 := ButtonGroup.new()
	_effect_buttons.clear()
	for id in editor.data["effects"]:
		var def = editor.data["effects"][id]
		if typeof(def) != TYPE_DICTIONARY:
			continue
		var b := Button.new()
		b.text = String(def.get("name", id))
		b.toggle_mode = true
		b.button_group = g2
		b.icon = editor.swatch(editor.view.effect_color(String(id)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.button_pressed = id == effect
		b.custom_minimum_size = Vector2(118, 30)
		b.pressed.connect(func() -> void:
			effect = id
			var arr := items()
			if selected >= 0 and selected < arr.size() and arr[selected]["effect"] != id:
				editor.begin_meta_edit()
				arr[selected]["effect"] = id
				editor.end_meta_edit()
				refresh())
		grid.add_child(b)
		_effect_buttons[id] = b
	box.add_child(grid)


func _sync() -> void:
	var arr := items()
	if selected >= 0 and selected < arr.size():
		effect = arr[selected]["effect"]
		if _effect_buttons.has(effect):
			_effect_buttons[effect].button_pressed = true


func items() -> Array:
	return editor.map.zones


func item_label(it) -> String:
	var def = editor.data["effects"].get(it["effect"], {})
	return "%s：%s（%s）" % [it["name"], String(def.get("name", it["effect"])) if typeof(def) == TYPE_DICTIONARY else it["effect"], "円" if it["shape"] == "circle" else "四角"]


func make_item(rect: Rect2i, center: Vector2, radius: float):
	var z := {"name": "", "effect": effect}
	if circle:
		z["shape"] = "circle"
		z["center"] = center
		z["radius"] = snappedf(radius, 0.5)
	else:
		z["shape"] = "rect"
		z["rect"] = rect
	editor.map.refresh_zone_cells(z)
	return z


func default_name() -> String:
	return "効果範囲"
