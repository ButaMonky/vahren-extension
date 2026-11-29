# 地形・高さ・岸で共通の図形選択と下書き。変更内容は各道具の apply で決まる。
extends "editor_tool.gd"
const Shapes := preload("shapes.gd")
const MapBrush := preload("map_brush.gd")
var shape := 0
var field := "terrain"
var start := Vector2i.ZERO
var cached_key: Array = []
var cells: Array[Vector2i] = []
var outline := Rect2i()
var too_large := false

# 図形の選択肢を表示する。
func build_options(box: VBoxContainer) -> void:
	box.add_child(editor.make_label("形"))
	var group := ButtonGroup.new()
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for i in 4:
		var b: Button = editor._button(["ブラシ","四角","直線","塗りつぶし"][i],_choose.bind(i))
		b.button_group = group
		b.toggle_mode = true
		b.button_pressed = shape == i
		grid.add_child(b)

# 形を切り替える。
func _choose(i: int) -> void:
	shape = i
	if editor.mode == "terrain": editor._height_ui.sync_terrain_size(self)

# ブラシ以外は離したときに塗る。
func uses_shape() -> bool:
	return shape != 0

# 形の始点を記録する。
func begin_stroke(c: Vector2i) -> void:
	start = c

# 変化のあるときだけプレビューの対象を計算する。
func _prepare() -> void:
	var at: Vector2i = start if shape == 3 and editor._painting else editor._hover
	var stamp := [editor.revision,shape,at,start,editor.brush_diameter,Input.is_key_pressed(KEY_SHIFT)]
	if stamp == cached_key: return
	cached_key = stamp
	cells.clear()
	too_large = false
	outline = Rect2i()
	if not editor.map.in_bounds(at): return
	match shape:
		1:
			outline = Rect2i(start.min(at),(start-at).abs()+Vector2i.ONE)
		2:
			var end := Shapes.snapped(start,at) if Input.is_key_pressed(KEY_SHIFT) else at
			cells = MapBrush.line(start,end,editor.brush_diameter,editor.map)
		3:
			var values = editor.map.get(field)
			var value = values[editor.map.idx(at)]
			var region := Shapes.flood_cells(editor.map,at,func(i: int): return values[i] == value)
			cells = region.cells
			too_large = region.hit_limit
	if cells.size() > 5000:
		outline = Rect2i(cells[0],Vector2i.ONE)
		for c in cells: outline = outline.merge(Rect2i(c,Vector2i.ONE))

# 確定した範囲に一度だけかける。
func end_stroke() -> void:
	if not uses_shape(): return
	_prepare()
	if shape == 1 and outline.has_area():
		cells = Shapes.rect_cells(outline.position,outline.end-Vector2i.ONE,editor.map)
	if too_large: editor._message("広すぎます（20000 マスまで）")
	elif not cells.is_empty(): apply(cells)

# 大きな下書きは外形だけ描く。
func draw_preview(node: Node2D) -> void:
	draw_projected_preview(node,editor)

func draw_projected_preview(node:Node2D,surface) -> void:
	if shape == 0 or (shape != 3 and not editor._painting): return
	_prepare()
	var fill := Color(Color.YELLOW,0.14)
	if outline.has_area():
		editor.draw_ground_rect(node,outline,Color.YELLOW,fill,surface)
	else:
		for c in cells: editor.draw_ground_rect(node,Rect2i(c,Vector2i.ONE),Color.YELLOW,fill,surface)
