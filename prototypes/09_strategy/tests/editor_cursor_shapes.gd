# 乗せた所でできる操作に合わせてカーソルの形を変える（#493）：ギミックの台本の時間軸とミニマップ。
extends SceneTree

const CURSOR_FOR := {"mark": Control.CURSOR_HSIZE, "end": Control.CURSOR_HSIZE, "move": Control.CURSOR_MOVE,
	"seek": Control.CURSOR_ARROW, "": Control.CURSOR_ARROW}
var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	await process_frame
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for frame in 4:
		await process_frame
	var tool_number: int = editor._tool_numbers.tool_gimmick
	editor._select_tool(tool_number)
	var tool = editor.tools[tool_number]
	var timeline = tool._timeline
	tool.tracks().assign([{"type": "flood", "t0": 1.0, "t1": 3.0, "ease": "inout", "area": [[0, 0], [3, 3]], "rise": 2, "terrain": "shallow", "splash": true},
		{"type": "screen", "darken": [[0.0, 0.0], [1.5, 1.0]], "tint": [[0.0, "#ffffff"]]}])
	timeline.size = Vector2(1050, 200)
	timeline.px_per_sec = 120.0
	timeline.scroll = 0.0
	tool.select(0)
	timeline.queue_redraw()
	await process_frame
	var rows: Array = timeline._rows()
	var flood_row: int = rows.find([0, ""])
	var y: float = timeline.RULER_H + (flood_row - timeline.scroll_row) * timeline.ROW_H + timeline.ROW_H * 0.5
	var span: Vector2 = preload("res://scripts/editor/gimmick_schema.gd").span(tool.tracks()[0])
	var inside := Vector2(timeline.t_to_x((span.x + span.y) * 0.5), y)
	var end_edge := Vector2(timeline.t_to_x(span.y), y)
	var outside := Vector2(timeline.t_to_x(span.y + 1.5), y)
	var ruler := Vector2(timeline.t_to_x(0.5), timeline.RULER_H * 0.5)
	check("帯の中は「移動」のカーソル", timeline.update_cursor(inside) == "move"
		and timeline.mouse_default_cursor_shape == Control.CURSOR_MOVE)
	check("帯の終わりは「左右の矢印」", timeline.update_cursor(end_edge) == "end"
		and timeline.mouse_default_cursor_shape == Control.CURSOR_HSIZE)
	check("帯の外と目盛りはふつうの矢印", timeline.update_cursor(outside) == "seek" and timeline.update_cursor(ruler) == "seek"
		and timeline.mouse_default_cursor_shape == Control.CURSOR_ARROW)
	check("乗せた所の操作をツールチップで説明する", not timeline.tooltip_text.is_empty())
	timeline.update_cursor(inside)
	check("操作の説明が帯の移動に変わる", timeline.tooltip_text.contains("帯ごと"))
	timeline._press(inside)
	check("帯をつかんでいる間は「つかむ手」", timeline.mouse_default_cursor_shape == Control.CURSOR_DRAG)
	timeline._release(inside)
	check("帯の上で離すと「移動」に戻る", timeline.mouse_default_cursor_shape == Control.CURSOR_MOVE)
	timeline._press(inside)
	timeline._release(Vector2(timeline.LABEL_W * 0.5, y))
	check("行の名前の上で離すと、移動のカーソルを残さない", timeline.mouse_default_cursor_shape == Control.CURSOR_ARROW)
	for away: Vector2 in [Vector2(timeline.size.x + 30, y), Vector2(timeline.t_to_x(1.0), timeline.size.y + 30), Vector2(-20, y)]:
		timeline._press(inside)
		timeline._release(away)
		check("欄の外 %s で離すとふつうの矢印で説明も消える" % away, timeline.mouse_default_cursor_shape == Control.CURSOR_ARROW
			and timeline.tooltip_text.is_empty())
	timeline.update_cursor(inside)
	check("欄の中へ戻ると、乗せた所のカーソルに戻る", timeline.mouse_default_cursor_shape == Control.CURSOR_MOVE)
	# 押したときの動作が、乗せたときのカーソルとそろう。
	for point: Vector2 in [inside, end_edge, outside]:
		var kind: String = timeline.update_cursor(point)
		timeline._press(point)
		var acted: String = timeline._drag
		timeline._release(point)
		check("「%s」のカーソルの所を押すと同じ操作になる" % kind, acted == kind)
	# マウスを止めたまま拡大すると、下の物に合わせてカーソルを直す。
	timeline.update_cursor(inside)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.ctrl_pressed = true
	wheel.position = Vector2(timeline.LABEL_W + 4, y)
	for i in 12:
		timeline._gui_input(wheel)
	check("拡大・縮小のあと、止めたマウスの下の物でカーソルを合わせ直す",
		timeline.mouse_default_cursor_shape == CURSOR_FOR[timeline.hit_kind(wheel.position)])
	timeline.set_display_mode("keys")
	await process_frame
	rows = timeline._rows()
	var dark: int = rows.find([1, "darken"])
	if dark >= 0:
		var key := Vector2(timeline.t_to_x(1.5), timeline.RULER_H + (dark - timeline.scroll_row) * timeline.ROW_H + 5)
		tool.select(1)
		check("◆は「左右の矢印」", timeline.update_cursor(key) == "mark" and timeline.mouse_default_cursor_shape == Control.CURSOR_HSIZE)
	else:
		check("暗さのキーの行がある", false)
	var minimap = editor.minimap
	check("ミニマップはふだん「指」で、説明がある", minimap.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND
		and not minimap.tooltip_text.is_empty())
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = minimap.size * 0.5
	minimap._gui_input(press)
	check("ミニマップをつかんでいる間は「つかむ手」", minimap.mouse_default_cursor_shape == Control.CURSOR_DRAG)
	press.pressed = false
	minimap._gui_input(press)
	check("離すと「指」に戻る", minimap.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
	editor.queue_free()
	await process_frame
	print("カーソルの形　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
