# 地形を塗る道具
extends "res://scripts/editor/shape_tool.gd"

var current := "grass":
	set(value):
		current = value
		if editor != null and "_height_ui" in editor:
			editor._height_ui.refresh_paint_values()
const Tips := preload("height_workbench_catalog.gd")
var tip_index := 0
var _tip_row: HBoxContainer
var erasing := false
var _eraser: CheckButton
var _buttons := {}
var _categories: OptionButton
var _grid: GridContainer
const ORIGINAL := "従来の地形"


func _init() -> void:
	field = "terrain"
	title = "地形を塗る"
	hint = "[左ドラッグ] 塗る　[右クリック] その場所の地形を拾う"
	key = KEY_T


# 地形の消しゴムは、同じブラシや図形で背景の地形を書き戻す。
func build_quick(bar: HBoxContainer) -> void:
	_eraser = CheckButton.new()
	_eraser.name = "TerrainEraser"
	_eraser.text = "消しゴム"
	_eraser.tooltip_text = "背景の地形に戻す（Shift+E）"
	_eraser.button_pressed = erasing
	_eraser.toggled.connect(func(on: bool) -> void: erasing = on)
	bar.add_child(_eraser)


# 地形を塗る道具でのみ消しゴムを切り替える。
func handle_key(event: InputEventKey) -> bool:
	if event.keycode != KEY_E or not event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	erasing = not erasing
	if is_instance_valid(_eraser): _eraser.set_pressed_no_signal(erasing)
	return true


func build_options(box: VBoxContainer) -> void:
	super.build_options(box)
	_tip_row = HBoxContainer.new()
	box.add_child(_tip_row)
	_tip_row.add_child(editor.make_label("筆先"))
	var choice := OptionButton.new()
	choice.name = "TerrainBrushTip"
	for label in Tips.BRUSHES: choice.add_item(label)
	choice.select(tip_index)
	choice.item_selected.connect(func(i: int): tip_index = i)
	_tip_row.add_child(choice)
	_tip_row.visible = shape == 0

func _choose(i: int) -> void:
	super._choose(i)
	if is_instance_valid(_tip_row): _tip_row.visible = shape == 0

func tip_options() -> Dictionary:
	return {"tool":"terrain","diameter":editor.brush_diameter,"shape":Tips.BRUSH_IDS[tip_index],"aspect":1.0,"angle":0.0}

# 形の選択には、図形道具に共通の設定を使う。
func sections() -> Array:
	return [["形", build_options], ["地形", _build_terrain], ["説明", _build_help]]


# 道具の操作方法を詳しい設定からも読めるようにする。
func _build_help(box: VBoxContainer) -> void:
	box.add_child(editor.make_note(hint))


# 地形を分類ごとに選べる一覧を作る。
func _build_terrain(box: VBoxContainer) -> void:
	_buttons.clear()
	box.add_child(editor._button("画像から地形を作る",preload("image_layer_dialog.gd").choose.bind(editor,true)))
	box.add_child(editor.make_label("塗る地形"))
	_categories = OptionButton.new()
	box.add_child(_categories)
	for id in editor.terrain_ids():
		var category := _category_of(id)
		if _category_index(category) == -1:
			_categories.add_item(category)
	_categories.select(_category_index(_category_of(current)))
	_categories.item_selected.connect(_show_category)
	_grid = GridContainer.new()
	box.add_child(_grid)
	_show_category(_categories.selected)


# 地形定義からパレットの分類を引く。
func _category_of(id: String) -> String:
	return String(editor.data.terrains.get(id, {}).get("category", ORIGINAL))


func _category_index(category: String) -> int:
	for i in _categories.item_count:
		if _categories.get_item_text(i) == category:
			return i
	return -1


# 選んだ分類の地形を実際のチップで表示する。
func _show_category(index: int) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_grid.columns = 2 if _categories.get_item_text(index) == ORIGINAL else 1
	var group := ButtonGroup.new()
	for id in editor.terrain_ids():
		if _category_of(id) != _categories.get_item_text(index):
			continue
		var def: Dictionary = editor.data.terrains[id]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = String(def.get("name", id))
		b.icon = ImageTexture.create_from_image(editor.tileset.layer_tiles[editor.tileset.layer_of(id)][15])
		b.tooltip_text = b.text
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(118 if _grid.columns == 2 else 240, 30)
		b.button_pressed = id == current
		b.pressed.connect(func() -> void: current = id)
		_grid.add_child(b)
		_buttons[id] = b


# 選択した地形の台本を下書きし、検査を通ったときだけ履歴に加える。
func apply(cells: Array[Vector2i]) -> void:
	var terrain: String = editor._height_ui.background_terrain if erasing else current
	for c in editor.symmetry_cells(cells):
		editor.set_cell(c, terrain, -1, -1)


# 地形を採る二通りの操作で、同じ分類と地形をパレットに表示する。
func sample_cell(c: Vector2i) -> void:
	pick(c)


func pick(c: Vector2i) -> void:
	var stack = editor.layer_stack
	if stack.layers.size() > 1 and not stack.sample_merged:
		var layer: Dictionary = stack.layers[stack.selected]
		var i: int = stack.local_index(layer,c)
		var id: String = layer.terrain[i] if i >= 0 else ""
		select_terrain(id if not id.is_empty() else "unset")
	else: select_terrain(editor.map.terrain[editor.map.idx(c)])


# 二つの四角・スポイト・パレットで同じ地形を選び、表示中の分類もそろえる。
func select_terrain(id: String) -> void:
	current = id
	if not is_instance_valid(_categories) or not is_instance_valid(_grid): return
	if not _buttons.has(current):
		var index := _category_index(_category_of(current))
		_categories.select(index)
		_show_category(index)
	if _buttons.has(current):
		_buttons[current].button_pressed = true
