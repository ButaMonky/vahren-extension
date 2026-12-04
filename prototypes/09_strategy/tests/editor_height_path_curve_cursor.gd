# 高さパスの既存画面を開き、曲線の点・取っ手・空白のマウス操作を確かめる。
extends "res://tests/editor_paint_engine.gd"

const Paths := preload("res://scripts/editor/path_model.gd")
const Chart := preload("res://scripts/editor/curve_editor.gd")

# 窓に入力し、実際の Control の当たり判定を通す。
func _move(dialog: Window, chart: Chart, point: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = Vector2(dialog.position) + dialog.get_final_transform() * (chart.canvas.get_global_transform_with_canvas() * point)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)

func _left(dialog: Window, chart: Chart, point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(dialog.position) + dialog.get_final_transform() * (chart.canvas.get_global_transform_with_canvas() * point)
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)

func _cursor(chart: Chart, shape: Control.CursorShape) -> bool:
	return chart.canvas.mouse_default_cursor_shape == shape

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await start_editor()
	await fresh_map()
	ed._height_ui.select_tool("path")
	var tool = ed.path_tool
	tool.command("新規")
	tool.active().lines = [{"closed": false, "nodes": [
		Paths.node(Vector2(8.5, 11.5)), Paths.node(Vector2(15.5, 11.5)), Paths.node(Vector2(22.5, 11.5))]}]
	tool.line_index = 0
	ed.look_at_cell(Vector2(15.5, 11.5))
	tool.open_height_profile()
	await settle()
	var dialog = tool.profile_window
	check("通常の高さパスから縦断の編集面が開く", is_instance_valid(dialog) and dialog.active)
	if not is_instance_valid(dialog):
		quit(1)
		return
	var chart: Chart = dialog.longitudinal
	var points := PackedVector2Array([Vector2(0, 0.2), Vector2(0.4, 0.55), Vector2(1, 0.72)])
	chart.curve.configure(points, PackedByteArray([1, 1, 1]))
	chart.curve.set_control(1, 1, Vector2(0.61, 0.77))
	chart.selected = 1
	chart.update_curve()
	await settle()
	var plot := chart.plot_rect()
	var blank := plot.position + plot.size * Vector2(0.25, 0.17)
	var node := chart._pos(chart.curve.nodes[1])
	var handle := chart._pos(chart.curve.control(1, 1))
	var before: Dictionary = chart.curve.to_dict()
	_move(dialog, chart, blank)
	check("空白では通常の矢印", _cursor(chart, Control.CURSOR_ARROW))
	_move(dialog, chart, node)
	check("曲線の点に重ねると移動カーソル", _cursor(chart, Control.CURSOR_MOVE))
	_move(dialog, chart, handle)
	check("制御ハンドルに重ねても移動カーソル", _cursor(chart, Control.CURSOR_MOVE))
	check("ホバーだけでは曲線を変更しない", chart.curve.to_dict() == before)
	var capture := OS.get_environment("VAHREN_HEIGHT_PATH_CURSOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check("高さパス編集の画面を撮影", root.get_texture().get_image().save_png(capture) == OK)
	_left(dialog, chart, handle, true)
	check("押した瞬間につかむ手", _cursor(chart, Control.CURSOR_DRAG))
	var handle_end := handle + Vector2(20, -9)
	_move(dialog, chart, handle_end, true)
	check("手を離すまでハンドルとカーソルが追従",
		_cursor(chart, Control.CURSOR_DRAG) and chart._pos(chart.curve.control(1, 1)).distance_to(handle_end) < 1.5)
	_left(dialog, chart, handle_end, false)
	check("ハンドルを離すと移動カーソルに戻る", _cursor(chart, Control.CURSOR_MOVE))
	_move(dialog, chart, blank)
	check("ハンドルを離れて空白へ行くと矢印に戻る", _cursor(chart, Control.CURSOR_ARROW))
	_move(dialog, chart, node)
	_left(dialog, chart, node, true)
	var node_end := node + Vector2(0, -16)
	_move(dialog, chart, node_end, true)
	check("点をつかんで動かせる",
		_cursor(chart, Control.CURSOR_DRAG) and chart._pos(chart.curve.nodes[1]).distance_to(node_end) < 1.5)
	_left(dialog, chart, node_end, false)
	check("点を離しても点の上なら移動カーソル", _cursor(chart, Control.CURSOR_MOVE))
	_move(dialog, chart, Vector2(10, chart.canvas.size.y + 10))
	check("曲線を離れると通常の矢印", _cursor(chart, Control.CURSOR_ARROW))

	dialog.tracks_panel.compare.button_pressed = true
	await settle()
	plot = chart.plot_rect()
	node = chart._pos(chart.curve.nodes[1])
	_move(dialog, chart, node)
	check("比較表示の編集中の段も同じカーソル", _cursor(chart, Control.CURSOR_MOVE))
	var other_rect: Rect2 = dialog.tracks_panel.lane_rect("width")
	var other := Vector2(node.x, other_rect.get_center().y)
	_move(dialog, chart, other)
	check("比較表示の別の段では矢印のまま", _cursor(chart, Control.CURSOR_ARROW))
	_move(dialog, chart, node)
	_left(dialog, chart, node, true)
	check("比較表示でも押した時点でつかむ手", _cursor(chart, Control.CURSOR_DRAG))
	_move(dialog, chart, node + Vector2(0, 9), true)
	_left(dialog, chart, node + Vector2(0, 9), false)
	_move(dialog, chart, other)
	check("比較表示のドラッグ後も空いている段で矢印", _cursor(chart, Control.CURSOR_ARROW))
	dialog.finish(false)
	await settle()
	ed.queue_free()
	await settle()
	print("高さパス曲線のカーソル　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
