# 配置区域の札を画面のピクセル座標で並べる。単独画面と分割の各画面で共用する。
# 選んだ区域、マウスの下の区域を優先し、残りは隣の札に重なるときだけ省く。
extends RefCounted

const FONT_SIZE := 14
const PADDING := Vector2(6, 3)
const SELECTED := Color("#ffe38c")
const HOVER := Color("#9ce8fb")
var boxes := {}
var hovered := -1
var _paragraphs := {}
var _text_width := 0.0

# 道具・役割の設定は読むだけで、地図や選択は変更しない。
func draw(ed, surface, node: Node2D) -> void:
	boxes.clear()
	hovered = -1
	if ed.map.deploy.is_empty(): return
	var single: bool = surface == ed
	var pane: Rect2 = ed._map_space.get_global_rect() if single else surface.get_global_rect()
	pane = pane.grow(-3)
	if pane.size.x < 30 or pane.size.y < 24: return
	var canvas := node.get_global_transform_with_canvas()
	var pointer := node.get_viewport().get_mouse_position()
	var tool = ed.tools[ed._tool_numbers.tool_deploy]
	var selected: int = tool.selected if ed.tools[ed.tool_i] == tool else -1
	var cell := Vector2i(-1, -1)
	if pane.has_point(pointer) and node.get_viewport().gui_get_hovered_control() == null:
		if single:
			cell = ed.ground_cell_at(canvas.affine_inverse() * pointer)
		else:
			cell = surface.pick(pointer - surface.global_position)
	var zones: Array = ed.map.deploy
	for i in range(zones.size() - 1, -1, -1):
		if zones[i].rect.has_point(cell):
			hovered = i
			break
	var order: Array[int] = []
	if selected >= 0 and selected < zones.size(): order.append(selected)
	if hovered >= 0 and hovered != selected: order.append(hovered)
	for i in zones.size():
		if i != selected and i != hovered: order.append(i)
	var occupied: Array[Rect2] = []
	if is_instance_valid(tool._role_picker) and tool._role_picker.is_visible_in_tree():
		occupied.append(tool._role_picker.get_global_rect().grow(2))
	if ed.minimap.is_visible_in_tree():
		occupied.append(ed.minimap.get_global_rect().grow(2))
	var font: Font = ed._font
	var width := maxf(1, pane.size.x - PADDING.x * 2)
	if width != _text_width:
		_text_width = width
		_paragraphs.clear()
	var visible_text := {}
	var captions: Array[Dictionary] = []
	node.draw_set_transform_matrix(canvas.affine_inverse())
	for i in order:
		var zone: Dictionary = zones[i]
		var r: Rect2i = zone.rect
		var corners := PackedVector2Array()
		for at: Vector2i in [r.position, Vector2i(r.end.x, r.position.y), r.end, Vector2i(r.position.x, r.end.y)]:
			corners.append(canvas * surface._g(at.x, at.y))
		var extent := Rect2(corners[0], Vector2.ZERO)
		for corner in corners: extent = extent.expand(corner)
		if not extent.intersects(pane): continue
		var active := i == selected or i == hovered
		var anchor := corners[0].clamp(pane.position, pane.end)
		var text: String = ed.deploy_caption(zone)
		var paragraph: TextParagraph = _paragraphs.get(text)
		if paragraph == null:
			paragraph = TextParagraph.new()
			paragraph.width = width
			paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			paragraph.add_string(text, font, FONT_SIZE)
		visible_text[text] = paragraph
		var size_px := paragraph.get_size().ceil() + PADDING * 2
		var box := _place(anchor, size_px, pane, occupied, active)
		if not box.has_area(): continue
		boxes[i] = box
		occupied.append(box.grow(2))
		var accent := SELECTED if i == selected else HOVER
		if active:
			if single:
				# 単独の斜め画面では、元の区域枠と同じ地形に沿った辺をなぞる。
				node.draw_set_transform_matrix(Transform2D.IDENTITY)
				ed.draw_ground_rect(node, r, accent, Color.TRANSPARENT)
				node.draw_set_transform_matrix(canvas.affine_inverse())
			else:
				corners.append(corners[0])
				node.draw_polyline(corners, accent, 2.0)
			node.draw_line(anchor, anchor.clamp(box.position, box.end), accent, 1.0)
		captions.append({"paragraph": paragraph, "box": box, "active": active, "color": accent})
	# 別の区域の枠や引き出し線が文字の上を横切らないよう、札を最後に描く。
	for caption in captions:
		var box: Rect2 = caption.box
		var opacity := 1.0 if ed.tools[ed.tool_i] == tool or caption.active else 0.45
		var background := Color("#202329ed") if caption.active else Color("#22252bce")
		background.a *= opacity
		node.draw_rect(box, background)
		if caption.active: node.draw_rect(box, caption.color, false, 1.0)
		caption.paragraph.draw(node.get_canvas_item(), box.position + PADDING, Color(Color.WHITE, opacity))
	node.draw_set_transform_matrix(Transform2D.IDENTITY)
	_paragraphs = visible_text

# 通常は枠のそばに置く。優先する札がぶつかったときだけ、読める位置を画面内に探す。
func _place(anchor: Vector2, size_px: Vector2, pane: Rect2, occupied: Array[Rect2], priority: bool) -> Rect2:
	if size_px.x > pane.size.x or size_px.y > pane.size.y: return Rect2()
	var origin := (anchor + Vector2(3, 3)).round().clamp(pane.position, pane.end - size_px)
	var box := Rect2(origin, size_px)
	if _fits(box, occupied): return box
	if priority:
		# 障害物の上下左右に接する候補の組合せから、元の枠にいちばん近い空きを選ぶ。
		var xs: Array[float] = [origin.x, pane.position.x, pane.end.x - size_px.x]
		var ys: Array[float] = [origin.y, pane.position.y, pane.end.y - size_px.y]
		for other in occupied:
			xs.append(other.position.x - size_px.x - 1)
			xs.append(other.end.x + 1)
			ys.append(other.position.y - size_px.y - 1)
			ys.append(other.end.y + 1)
		var best := Rect2()
		var distance := INF
		for x in xs:
			for y in ys:
				box.position = Vector2(x, y).clamp(pane.position, pane.end - size_px)
				var shift := box.position.distance_squared_to(origin)
				if shift < distance and _fits(box, occupied):
					best = box
					distance = shift
		return best
	return Rect2()

# 簡易設定の小窓と、既に置いた札のどちらにも重ねない。
func _fits(box: Rect2, occupied: Array[Rect2]) -> bool:
	for other in occupied:
		if box.intersects(other): return false
	return true
