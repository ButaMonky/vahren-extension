# 地形を塗る道具
extends "res://scripts/editor/shape_tool.gd"

var current := "grass":
	set(value):
		if editor!=null and "_height_ui" in editor and not value.is_empty():
			var palette=editor._height_ui.palette
			if palette.selected!=value and not palette.add(value):return
		current=value
const Tips := preload("height_workbench_catalog.gd")
var tip_index := 0
var _tip_row: HBoxContainer
const KINDS := ["brush","pencil","airbrush","fill","gradient","eraser","stamp"]
const AIR_INTERVAL := 0.1
var paint_engine := preload("terrain_paint_engine.gd").new()
var settings: Dictionary:
	get: return paint_engine.config
var paint_kind := "brush"
var erasing: bool:
	get: return paint_kind == "eraser"
	set(on):
		if on == erasing: return
		var old_shape := shape
		select_kind("eraser" if on else "brush")
		shape = old_shape
		_sync_options()
var _kind_choice: OptionButton
var _shape_box: VBoxContainer
var _eraser: CheckButton
var _buttons := {}
var _categories: OptionButton
var _grid: GridContainer
const ORIGINAL := "従来の地形"


func _init() -> void:
	field = "terrain"
	title = "地形を塗る"
	hint = "左ドラッグで塗る。Ctrl＋クリックで地形を拾う。スタンプではその場所をコピー元にする。"
	key = KEY_T


# 消しゴムは現在のレイヤーの地形だけを消す。
func build_quick(bar: HBoxContainer) -> void:
	_eraser = CheckButton.new()
	_eraser.name = "TerrainEraser"
	_eraser.text = "消しゴム"
	_eraser.tooltip_text = "背景では未設定に、上のレイヤーでは地形を消す（Shift+E）"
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
	preload("terrain_paint_options.gd").build(editor,editor._height_ui,box,settings,_options_changed)
	_kind_choice = box.find_child("TerrainPaintKind",true,false)
	_shape_box = VBoxContainer.new()
	box.add_child(_shape_box)
	super.build_options(_shape_box)
	_tip_row = HBoxContainer.new()
	box.add_child(_tip_row)
	_tip_row.add_child(editor.make_label("筆先"))
	var choice := OptionButton.new()
	choice.name = "TerrainBrushTip"
	for label in Tips.BRUSHES: choice.add_item(label)
	choice.select(tip_index)
	choice.item_selected.connect(func(i: int): tip_index = i)
	_tip_row.add_child(choice)
	_sync_options()

func _choose(i: int) -> void:
	super._choose(i)
	_sync_options()


# 設定欄と道具箱は同じ描画道具を切り替える。従来の四角・直線はブラシの形として扱う。
func select_kind(id: String) -> void:
	if id not in KINDS: return
	if paint_kind != id and editor != null and editor._painting: editor._end_stroke()
	paint_kind = id
	settings["tool"] = id
	shape = 0
	_sync_options()
	if editor != null: editor._height_ui.terrain_kind_changed(id)


# 道具の設定画面で種類を変えた場合だけ、筆跡の作り方を切り替える。
func _options_changed() -> void:
	var id := String(settings.get("tool","brush"))
	if id != paint_kind: select_kind(id)


# 図形を使える道具だけに形のボタンを出し、消しゴムの上帯にも反映する。
func _sync_options() -> void:
	if is_instance_valid(_eraser): _eraser.set_pressed_no_signal(erasing)
	var selected := KINDS.find(paint_kind)
	if is_instance_valid(_kind_choice) and _kind_choice.selected != selected:
		_kind_choice.select(selected)
		_kind_choice.item_selected.emit(selected)
	if is_instance_valid(_shape_box):
		_shape_box.visible = paint_kind in ["brush","pencil","eraser"]
		var buttons := _shape_box.find_children("*","Button",true,false)
		if shape < buttons.size(): buttons[shape].set_pressed_no_signal(true)
	if is_instance_valid(_tip_row):
		_tip_row.visible = shape == 0 and paint_kind not in ["gradient","fill"]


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
		b.set_drag_forwarding(func(_at):return {"terrain_id":id},Callable(),Callable())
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


# 塗りつぶしとグラデーションは、一筆の終わりに一回だけ計算する。
func uses_shape() -> bool:
	return paint_kind in ["fill","gradient"] or super.uses_shape()


# エアブラシは同じマスで止めていても一定間隔で地形を重ねる。
func repeat_interval() -> float:
	return AIR_INTERVAL if paint_kind == "airbrush" else 0.0


# 一筆の始点と種を固定し、同じ一筆のドラッグには同じ条件を使う。
func begin_stroke(c: Vector2i) -> void:
	super.begin_stroke(c)
	paint_engine.begin()
	_dug.clear()
	_dig_level = 256


# 選択範囲に合わせて一筆分の結果を履歴にまとめる。
func end_stroke() -> void:
	match paint_kind:
		"fill": paint_engine.fill(editor,start,current)
		"gradient":
			if not current.is_empty() and not editor._height_ui.palette.gradient_end.is_empty() and editor.map.in_bounds(editor._hover) and start != editor._hover:
				var middle := Vector2(0.5,0.5)
				paint_engine.gradient(editor,Vector2(start)+middle,Vector2(editor._hover)+middle,current,editor._height_ui.palette.gradient_end,settings)
		_: super.end_stroke()


# グラデーションの始点と終点を地面に表示する。
func draw_projected_preview(node: Node2D, surface) -> void:
	if paint_kind == "gradient" and editor._painting and editor.map.in_bounds(editor._hover):
		var a: Vector2 = surface._g(start.x+0.5,start.y+0.5)
		var b: Vector2 = surface._g(editor._hover.x+0.5,editor._hover.y+0.5)
		if not a.is_equal_approx(b):
			node.draw_line(a,b,Color.BLACK,3.0/surface.camera.zoom.x)
			node.draw_line(a,b,Color.WHITE,1.0/surface.camera.zoom.x)
	else: super.draw_projected_preview(node,surface)


# 共通の選択と対称ブラシを使い、描画種別に応じて地形だけを書き換える。
func apply(sites: Array[Vector2i]) -> void:
	var targets: Array[Vector2i] = editor.symmetry_cells(sites)
	match paint_kind:
		"airbrush": paint_engine.airbrush(editor,targets,current,AIR_INTERVAL)
		"stamp": paint_engine.stamp(editor,targets,start)
		_: paint_engine.paint(editor,targets,current,erasing)
	if paint_kind in ["brush", "pencil", "airbrush"]: _dig_water(targets)


# エアブラシはフレーム数にかかわらず、各マスに筆先を重ねた時間を記録する。
func spray(sites: Array[Vector2i], seconds: float) -> void:
	var targets: Array[Vector2i] = editor.symmetry_cells(sites)
	paint_engine.airbrush(editor,targets,current,seconds)
	_dig_water(targets)


var _dug := {}         # この一筆で掘ったマス
var _dig_level := 256  # この一筆の水面の高さ

func _liquid(id: String) -> bool:
	var tiles = editor.tileset
	if tiles == null: return false
	var layer: int = tiles.layer_of(id)
	return layer >= 0 and layer < tiles.layer_liquid.size() and tiles.layer_liquid[layer]

# #811：液体を塗ったら、その一筆で塗った所を同じ水面にそろえ、まわりより少し低くする（岸ができる）。
# 水面＝この一筆で塗ったマスの「元の高さ − 掘る深さ」（元から液体だったマスは元の高さ）のいちばん低い値。
func _dig_water(cells: Array[Vector2i]) -> void:
	if erasing or not bool(settings.get("dig_water", true)) or not _liquid(current): return
	if editor.layer_stack.layers.size() > 1: return  # 複数レイヤーでは高さの書き先がちがうので掘らない
	var m = editor.map
	var depth := maxi(1, int(settings.get("dig_depth", 2)))
	var fresh: Array[Vector2i] = []
	var lowered := false
	for c in cells:
		if not m.in_bounds(c) or _dug.has(c) or m.effective_terrain_at(c) != current: continue
		var i: int = m.idx(c)
		var before: Array = editor._stroke.get(i, [])
		var h0: int = int(before[1]) if before.size() > 1 else int(m.heights[i])
		var old_id: String = current
		if before.size() > 0:
			old_id = String(before[3]) if before.size() > 3 and String(before[3]) != "" else String(before[0])
		var level := h0 if _liquid(old_id) else maxi(0, h0 - depth)
		_dug[c] = true
		fresh.append(c)
		if level < _dig_level:
			_dig_level = level
			lowered = true
	if fresh.is_empty(): return
	var targets: Array = _dug.keys() if lowered else fresh
	for c: Vector2i in targets:
		editor.set_cell(c, "", _dig_level, -1)


# Ctrl＋クリックで描画地形を拾う。スタンプでは同じ位置を写し元として記憶する。
func sample_terrain(c: Vector2i) -> void:
	pick(c)
	if paint_kind == "stamp": paint_engine.set_stamp_source(editor,c)


# 地形を採る二通りの操作で、同じ分類と地形をパレットに表示する。
func sample_cell(c: Vector2i) -> void:
	pick(c)


func pick(c: Vector2i) -> void:
	var target = editor._height_ui.terrain_target
	if not target.top and target.face_edges(editor,c).is_empty(): return
	var id: String = target.sample(editor,c,editor.layer_stack.sample_merged,"",true)
	select_terrain(id if not id.is_empty() else "unset")


# パレットと地形一覧で選択をそろえる。
func select_terrain(id: String) -> void:
	current = id
	if id.is_empty() or not is_instance_valid(_categories) or not is_instance_valid(_grid): return
	if not _buttons.has(current):
		var index := _category_index(_category_of(current))
		_categories.select(index)
		_show_category(index)
	if _buttons.has(current):
		_buttons[current].button_pressed = true
