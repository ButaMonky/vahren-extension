# 高さの道具の修飾キーと直線。下見と実際の筆跡で同じ始点・終点を使う。
# 一本のドラッグを、一回で戻せる地図の編集として扱う。
extends RefCounted

const MapBrush := preload("map_brush.gd")
const NATIVE_TOOLS := ["pencil","brush","eraser","ink"]
const TARGET_TOOLS := ["pencil","brush","eraser","ink","airbrush","fill","gradient"]
var stroke := preload("height_stroke.gd").new()
var native_active := false
var anchor := Vector2i(-1, -1)
var guide := Vector2i(-1, -1)
var angle := 0.0
var holding_shift := false
var holding_ctrl := false
var space := false
var panning := false
var drawing := false
var selecting := false
var selection_modifiers := {}


# 地図やモードを離れる前に、続いていた一筆を確定して始点を忘れる。
func reset(ed) -> void:
	finish(ed)
	anchor = Vector2i(-1, -1)
	guide = anchor
	holding_shift = false
	holding_ctrl = false
	space = false
	panning = false
	selecting = false
	selection_modifiers.clear()


# 修飾キーを押しただけでも直線の下見や移動状態を更新する。
func modifier(ed, key: InputEventKey) -> bool:
	match key.keycode:
		KEY_SPACE:
			space = key.pressed
			if not space: panning = false
			return true
		KEY_SHIFT: holding_shift = key.pressed
		KEY_CTRL: holding_ctrl = key.pressed
		_: return false
	if selecting:
		selection_modifiers.constrain = holding_shift and not selection_modifiers.shift_at_start
		selection_modifiers.center = holding_ctrl and not selection_modifiers.ctrl_at_start
	update_guide(ed, ed._hover, holding_shift, holding_ctrl)
	return false


# マス上の距離を保ち、必要な時だけ最も近い15度の向きに終点を合わせる。
func update_guide(ed, cell: Vector2i, shift: bool, ctrl: bool) -> void:
	guide = Vector2i(-1, -1)
	if not shift or anchor.x < 0 or not ed.map.in_bounds(cell): return
	if ed._height_ui.selected_id not in TARGET_TOOLS and ed._height_ui.selected_id != "brush": return
	var delta := Vector2(cell - anchor)
	angle = rad_to_deg(delta.angle())
	if ctrl:
		angle = snappedf(angle, 15.0)
		delta = Vector2.from_angle(deg_to_rad(angle)) * delta.length()
	var reach := 1.0
	if delta.x > 0: reach = minf(reach, (ed.map.width - 1 - anchor.x) / delta.x)
	elif delta.x < 0: reach = minf(reach, -anchor.x / delta.x)
	if delta.y > 0: reach = minf(reach, (ed.map.height - 1 - anchor.y) / delta.y)
	elif delta.y < 0: reach = minf(reach, -anchor.y / delta.y)
	guide = anchor + Vector2i((delta * reach).round())


# 断面やメニューに重なる前に、操作中の左ボタンを解放する。
func finish(ed) -> void:
	if drawing:
		drawing = false
		if native_active:
			stroke.finish(ed)
			ed._finish_click_record()
			native_active = false
		else:
			ed.end_edit(str(ed._height_ui.Catalog.NAMES[ed._height_ui.selected_id]))
	panning = false
	selecting = false


# クリックした筆先と、前回の筆先との間を同じ値・同じ太さで塗る。
func _paint(ed, a: Vector2i, b: Vector2i) -> void:
	var cells := MapBrush.line(a, b, ed.brush_diameter, ed.map)
	var target: int = 0 if ed._height_ui.selected_id == "eraser" else ed._height_ui.foreground_height
	for cell in ed.symmetry_cells(cells):
		ed.set_cell(cell, "", target, -1)
	ed.flush()


# 選択開始前の修飾と、ドラッグの開始後に足された修飾を分けて記録する。
func _start_selection(event: InputEventMouseButton) -> void:
	selecting = true
	var mode := "replace"
	if event.ctrl_pressed and event.shift_pressed: mode = "intersect"
	elif event.shift_pressed: mode = "add"
	elif event.ctrl_pressed: mode = "subtract"
	selection_modifiers = {"mode":mode, "move":event.alt_pressed, "constrain":false, "center":false,
		"shift_at_start":event.shift_pressed, "ctrl_at_start":event.ctrl_pressed}


# 選択前の入力を保存し、描く道具では採取・直線・普通の一筆を扱う。
func press(ed, event: InputEventMouseButton, cell: Vector2i) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed: return false
	if space:
		panning = true
		return true
	if not ed.map.in_bounds(cell): return false
	var id: String = ed._height_ui.selected_id
	if id in ed._height_ui.Catalog.SELECTION:
		_start_selection(event)
		return event.alt_pressed
	if id not in TARGET_TOOLS and id != "brush": return false
	if event.alt_pressed or ed._ruler_held: return false
	update_guide(ed, cell, event.shift_pressed, event.ctrl_pressed)
	if event.ctrl_pressed and not event.shift_pressed:
		ed._height_ui.set_paint_height(ed.map.h_at(cell), id == "eraser")
		return true
	if id in NATIVE_TOOLS:
		if event.shift_pressed and anchor.x >= 0:
			var offset := Vector2.ONE * (1.0 if ed.brush_diameter % 2 == 0 else 0.5)
			if stroke.start(ed,Vector2(anchor)+offset,"直線"):
				stroke.move(ed,Vector2(guide)+offset,false)
				stroke.finish(ed)
			anchor = guide
		else:
			anchor = cell
			native_active = stroke.start(ed,stroke.center(ed,cell,event.position),str(ed._height_ui.Catalog.NAMES[id]))
			drawing = native_active
		return true
	if event.shift_pressed and anchor.x >= 0:
		ed.begin_edit()
		_paint(ed, anchor, guide)
		anchor = guide
		ed.end_edit("直線")
		return true
	anchor = cell
	if id == "brush": return false
	drawing = true
	ed.begin_edit()
	_paint(ed, cell, cell)
	return true


# ポインターの動きで画面・選択・筆跡・次の線分の下見を更新する。
func motion(ed, event: InputEventMouseMotion) -> bool:
	if panning:
		ed.camera.position -= event.relative / ed.camera.zoom.x
		return true
	var cell: Vector2i = ed.ground_cell_at(ed.get_canvas_transform().affine_inverse() * event.position)
	if selecting:
		selection_modifiers.constrain = (event.shift_pressed or holding_shift) and not selection_modifiers.shift_at_start
		selection_modifiers.center = (event.ctrl_pressed or holding_ctrl) and not selection_modifiers.ctrl_at_start
	if drawing and native_active and ed.map.in_bounds(cell):
		stroke.move(ed,stroke.center(ed,cell,event.position),true)
		anchor = cell
	elif drawing and ed.map.in_bounds(cell) and anchor != cell:
		_paint(ed, anchor, cell)
		anchor = cell
	elif ed._painting and ed._height_ui.selected_id == "brush" and ed.map.in_bounds(cell):
		anchor = cell
	update_guide(ed, cell, event.shift_pressed or holding_shift, event.ctrl_pressed or holding_ctrl)
	return drawing


# 地図上のマスの中心から中心へ次の一筆を描く。地図の値は下見では変更しない。
func draw_guide(node: Node2D, ed) -> void:
	if guide.x < 0 or anchor == guide or not ed.map.in_bounds(anchor) or not ed.map.in_bounds(ed._hover): return
	var a: Vector2 = ed.to_screen(anchor.x + 0.5, anchor.y + 0.5, ed.map.h_at(anchor))
	var b: Vector2 = ed.to_screen(guide.x + 0.5, guide.y + 0.5, ed.map.h_at(guide))
	node.draw_line(a, b, Color.BLACK, 3.0 / ed.camera.zoom.x)
	node.draw_line(a, b, Color.WHITE, 1.0 / ed.camera.zoom.x)
