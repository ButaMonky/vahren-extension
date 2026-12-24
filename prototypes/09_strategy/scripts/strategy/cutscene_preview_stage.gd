# プレビュー編集の余白。操作枠は切り抜きの外にある兄弟ノードに描く。
extends ColorRect

var grid := preload("cutscene_xy_grid.gd").new()
# カメラ制御の格子・編集視点の図・クリッピングの視覚化（#1563）。
var camera_guides := preload("cutscene_camera_view_guides.gd").new()
var _clip := Control.new()
var _canvas: Control
var _placement_guide := PlacementGuide.new()
var _transparency_checker: TransparencyChecker


func mount(canvas: Control) -> void:
	_canvas = canvas
	color = Color("404040")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.add_child(canvas)
	# 別窓プレイヤーは共用Canvasを使うので、この信号を持たない。
	if canvas.has_signal(&"author_transparency_changed"):
		canvas.connect(&"author_transparency_changed", _show_author_checker)
	_clip.add_child(grid)
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip.add_child(camera_guides)
	camera_guides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera_guides.hide()
	_clip.add_child(_placement_guide)
	_placement_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(sync_clip)
	canvas.output_changed.connect(sync_clip)


# #1189：親の薄い絵は、下見の絵のすぐ上（格子や目安の線より下）に重ねる。
func mount_overlay(overlay: Control) -> void:
	_clip.add_child(overlay)
	_clip.move_child(overlay, _canvas.get_index() + 1)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(overlay.queue_redraw)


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


# 共用Stageでも、作者専用Canvasからだけ棋盤の表示を受ける。
func set_author_transparency_preview(active: bool) -> bool:
	return bool(_canvas.call(&"set_author_transparency_preview", active)) \
		if is_instance_valid(_canvas) and _canvas.has_method(&"set_author_transparency_preview") else false


func author_transparency_active() -> bool:
	return is_instance_valid(_transparency_checker) and _transparency_checker.visible


func _show_author_checker(active: bool) -> void:
	if active and _transparency_checker == null:
		_transparency_checker = TransparencyChecker.new()
		_clip.add_child(_transparency_checker)
		_clip.move_child(_transparency_checker, 0)
		_transparency_checker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _transparency_checker != null:
		_transparency_checker.visible = active
		if active:
			_transparency_checker.queue_redraw()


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


class TransparencyChecker extends Control:
	const CELL := 12.0
	const DARK := Color("#313844")
	const LIGHT := Color("#414a58")

	func _init() -> void:
		name = &"StoryAuthorTransparencyChecker"
		mouse_filter = MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	# Atlasの下見と同じ2色。切り抜き内の見える部分だけを描く。
	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_rect(area, DARK)
		for y in ceili(size.y / CELL):
			for x in ceili(size.x / CELL):
				if (x + y) % 2 == 0:
					draw_rect(Rect2(Vector2(x, y) * CELL, Vector2.ONE * CELL).intersection(area), LIGHT)
