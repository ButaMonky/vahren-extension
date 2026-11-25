# 岸の形（段差を残す / なだらか）を決める道具
extends "res://scripts/editor/shape_tool.gd"

var value := 1


func _init() -> void:
	field = "edge"
	title = "岸の形"
	hint = "[左ドラッグ] 岸の形を塗る　[右クリック] その場所の形を拾う"
	key = KEY_E


func build_options(box: VBoxContainer) -> void:
	super(box)
	box.add_child(editor.make_label("塗る形"))
	var group := ButtonGroup.new()
	var names := ["なだらか（登れる差なら斜面）", "段差を残す（低くても段にする）"]
	for i in 2:
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == value
		b.custom_minimum_size = Vector2(0, 32)
		b.pressed.connect(func() -> void: value = i)
		box.add_child(b)
	box.add_child(editor.make_note("川岸や城の土台など、差が小さくても段にしたい所に「段差を残す」を塗ります"))


func apply(cells: Array[Vector2i]) -> void:
	for c in editor.symmetry_cells(cells):
		editor.set_cell(c, "", -1, value)


func pick(c: Vector2i) -> void:
	value = editor.map.edge[editor.map.idx(c)]
