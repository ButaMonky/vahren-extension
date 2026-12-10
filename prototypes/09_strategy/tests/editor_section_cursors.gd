# #493：断面の窓で、乗せた所と道具に合わせてカーソルの形が変わる（docs/editor-cursor-rules.md）。
extends SceneTree

var ed
var section
var ok := 0
var ng := 0


func check(label: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


func settle() -> void:
	for frame in 3:
		await process_frame


func find_section(dock: Node):
	for child in dock.find_children("*", "Control", true, false):
		if child.has_method("cells") and child.has_method("paint"):
			return child
	return null


func motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	section._gui_input(event)


func button(pos: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = index
	event.pressed = pressed
	section._gui_input(event)


func _initialize() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	root.add_child(ed)
	await settle()
	root.size = Vector2i(1920, 1080)
	ed.set_mode("height")
	ed._open_dict(ed.BattleMap.blank_dict(30, 20))
	await settle()
	section = find_section(ed.find_child("BottomDock", true, false))
	check("断面の部品がある", section != null, true)
	if section != null:
		await run()
	ed.queue_free()
	await settle()
	print("断面のカーソルの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func run() -> void:
	section.locked = true
	section.line_mode = "row"
	section._row = 5
	await settle()
	var plot: Rect2 = section._plot()
	var inside := plot.get_center()
	var outside := plot.position - Vector2(20, 20)
	check("図の中の点が列の中", section._occupied_plot_index(inside) >= 0, true)
	check("図の外の点は列の外", section._occupied_plot_index(outside), -1)

	section._choose_grip("draw")
	motion(outside)
	check("図の外はふつうの矢印", section.mouse_default_cursor_shape, Control.CURSOR_ARROW)
	motion(inside)
	check("なぞる：十字", section.mouse_default_cursor_shape, Control.CURSOR_CROSS)
	var undo_before: int = ed.history.undo_count()
	button(inside, true)
	check("なぞっている間も十字", section.mouse_default_cursor_shape, Control.CURSOR_CROSS)
	motion(inside + Vector2(10, -10))
	button(inside + Vector2(10, -10), false)
	check("離したら乗せている所の形（十字）", section.mouse_default_cursor_shape, Control.CURSOR_CROSS)
	check("なぞりは1回の履歴", ed.history.undo_count(), undo_before + 1)

	section._choose_grip("pull")
	check("道具を替えたらすぐ形が変わる：引っぱる＝上下の矢印", section.mouse_default_cursor_shape, Control.CURSOR_VSIZE)
	button(inside, true)
	check("引っぱっている間はつかむ手", section.mouse_default_cursor_shape, Control.CURSOR_DRAG)
	motion(inside + Vector2(0, -20))
	button(inside + Vector2(0, -20), false)
	check("離したら上下の矢印に戻る", section.mouse_default_cursor_shape, Control.CURSOR_VSIZE)

	section._choose_grip("range")
	section._selected = section.UNSET
	motion(inside)
	check("選んで動かす（範囲の外）：左右の矢印", section.mouse_default_cursor_shape, Control.CURSOR_HSIZE)
	var k: int = section._occupied_plot_index(inside)
	section._selected = Vector2i(k - 1, k + 1)
	motion(inside)
	check("選んで動かす（範囲の中）：上下の矢印", section.mouse_default_cursor_shape, Control.CURSOR_VSIZE)
	motion(outside)
	check("範囲があっても図の外は矢印", section.mouse_default_cursor_shape, Control.CURSOR_ARROW)

	button(inside, true, MOUSE_BUTTON_MIDDLE)
	check("中ボタンで図を動かす間はつかむ手", section.mouse_default_cursor_shape, Control.CURSOR_DRAG)
	button(inside, false, MOUSE_BUTTON_MIDDLE)
	check("中ボタンを離したら戻る", section.mouse_default_cursor_shape, Control.CURSOR_VSIZE)
