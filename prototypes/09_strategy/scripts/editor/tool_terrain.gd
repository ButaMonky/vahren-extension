# 地形を塗る道具
extends "res://scripts/editor/shape_tool.gd"

var current := "grass"
var _buttons := {}


func _init() -> void:
	field = "terrain"
	title = "地形を塗る"
	hint = "[左ドラッグ] 塗る　[右クリック] その場所の地形を拾う"
	key = KEY_T


func build_options(box: VBoxContainer) -> void:
	super(box)
	_buttons.clear()
	box.add_child(editor.make_label("塗る地形"))
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	var group := ButtonGroup.new()
	for id in editor.terrain_ids():
		var def: Dictionary = editor.data["terrains"][id]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = String(def.get("name", id))
		b.icon = editor.swatch(Color(String(def.get("color", "#888888"))))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(118, 34)
		b.button_pressed = id == current
		b.pressed.connect(func() -> void: current = id)
		grid.add_child(b)
		_buttons[id] = b


func apply(cells: Array[Vector2i]) -> void:
	for c in cells:
		editor.set_cell(c, current, -1, -1)


func pick(c: Vector2i) -> void:
	current = editor.map.terrain[editor.map.idx(c)]
	if _buttons.has(current):
		_buttons[current].button_pressed = true
