# プレビュー編集の余白。操作枠は切り抜きの外にある兄弟ノードに描く。
extends ColorRect

var grid := preload("cutscene_xy_grid.gd").new()
# カメラ制御の格子・編集視点の図・クリッピングの視覚化（#1563）。
var camera_guides := preload("cutscene_camera_view_guides.gd").new()
var _clip := Control.new()
var _canvas: Control
var _placement_guide := PlacementGuide.new()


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
	_clip.add_child(camera_guides)
	camera_guides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera_guides.hide()
	_clip.add_child(_placement_guide)
	_placement_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(sync_clip)
	canvas.output_changed.connect(sync_clip)


# 映像と操作枠の座標系は共通のまま、映像の描画範囲だけを作品面に制限する。
func sync_clip() -> void:
	if not is_inside_tree() or not size.x or not size.y:
		return
	_canvas.size = size
	# 作品面はシーンの設定の解像度の枠。
	var output: Rect2 = _canvas.output_rect()
	var area := output.intersection(Rect2(Vector2.ZERO, size))
	_clip.position = area.position
	_clip.size = area.size
	_canvas.position = -area.position
	grid.queue_redraw()
	_placement_guide.set_output_frame(Rect2(output.position - area.position, output.size))


# 作者画面だけの表示。作品のカメラや描画データには渡さない。
func set_placement_guide_visible(active: bool) -> void:
	_placement_guide.visible = active
	if active:
		_placement_guide.queue_redraw()


class PlacementGuide extends Control:
	const INSET := 0.05
	const EDGE_SHADOW := Color(0.08, 0.08, 0.08, 0.85)
	const OUTPUT_LINE := Color(0.95, 0.95, 0.95, 0.85)
	const INSET_LINE := Color(1.0, 0.84, 0.33, 0.95)
	var _frame := Rect2()

	func _init() -> void:
		name = &"StoryPreviewPlacementGuide"
		mouse_filter = MOUSE_FILTER_IGNORE
		hide()

	func set_output_frame(frame: Rect2) -> void:
		if _frame != frame:
			_frame = frame
			if visible:
				queue_redraw()

	func placement_rects() -> Array[Rect2]:
		var inset := _frame.size * INSET
		return [_frame, Rect2(_frame.position + inset, _frame.size - 2.0 * inset)]

	func _draw() -> void:
		if not _frame.has_area():
			return
		var frames := placement_rects()
		for index in frames.size():
			draw_rect(frames[index], EDGE_SHADOW, false, 3.0, true)
			draw_rect(frames[index], OUTPUT_LINE if index == 0 else INSET_LINE, false, 1.0, true)
