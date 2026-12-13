# プレビュー編集の余白。操作枠は切り抜きの外にある兄弟ノードに描く。
extends ColorRect

var grid := preload("cutscene_xy_grid.gd").new()
var _clip := Control.new()
var _canvas: Control


func mount(canvas: Control) -> void:
	_canvas = canvas
	color = Color("404040")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.add_child(canvas)
	_clip.add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(sync_clip)


# 映像と操作枠の座標系は共通のまま、映像の描画範囲だけを作品面に制限する。
func sync_clip() -> void:
	if not is_inside_tree() or not size.x or not size.y:
		return
	_canvas.size = size
	var view: Transform2D = _canvas._stage_view()
	var area := Rect2(view.origin, _canvas.FRAME * view.x.x).intersection(Rect2(Vector2.ZERO, size))
	_clip.position = area.position
	_clip.size = area.size
	_canvas.position = -area.position
	grid.queue_redraw()
