# TASK-038。断面の計算・地図上での線引き・窓内の描画操作を確認する。
extends SceneTree

var ed
var dock: PanelContainer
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


func find_section():
	for child in dock.find_children("*", "Control", true, false):
		if child.has_method("cells") and child.has_method("paint"):
			return child
	return null


func _initialize() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	var mouse_before := root.get_mouse_position()
	ed.set_mode("height")
	await settle()
	dock = ed.find_child("BottomDock", true, false)
	section = find_section()
	check("高さの下の窓に断面の部品がある", section != null, true)
	if section != null:
		await run_tests()
	root.warp_mouse(mouse_before)
	ed.queue_free()
	await settle()
	check("終了前にエディターと断面の窓を解放", not is_instance_valid(ed) and not is_instance_valid(section), true)
	print("断面の窓の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func run_tests() -> void:
	# 1：下の窓の中にある部品そのものの表示を調べる。
	check("高さモードで断面を表示", section.is_visible_in_tree(), true)
	ed.set_mode("terrain")
	await settle()
	check("地形モードでは断面を隠す", section.is_visible_in_tree(), false)
	ed.set_mode("height")
	await settle()
	section = find_section()
	for view in ["iso", "top"]:
		ed.set_view_mode(view)
		ed._open_dict(ed.BattleMap.blank_dict(30, 20))
		await settle()
		check("断面を検査する視点：" + view, ed.view_mode, view)
		test_flat_and_paint(view)
	test_profile()
	await test_drag()
	await test_lock_and_line()


func row(y: int) -> void:
	section.locked = true
	section.line_mode = "row"
	section._row = y


func test_flat_and_paint(view: String) -> void:
	# 2・8・14：同じ期待値で、斜めと真上の両方を丸ごと検査する。
	row(5)
	var row_cells := []
	var flat := PackedInt32Array()
	for x in 30:
		row_cells.append(Vector2i(x, 5))
		flat.append(4)
	check(view + "の横の列の長さ", section.cells().size(), 30)
	check(view + "の横の列は左端から右端まで順に並ぶ", section.cells(), row_cells)
	check(view + "の横の列は全部高さ４", section.heights(), flat)
	check(view + "の平地は登れない段差がない", section.steep(), [])
	section.line_mode = "column"
	section._col = 7
	var col_cells := []
	for y in 20:
		col_cells.append(Vector2i(7, y))
	check(view + "の縦の列の長さ", section.cells().size(), 20)
	check(view + "の縦の列は上端から下端まで順に並ぶ", section.cells(), col_cells)

	row(5)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count: int = ed.history.undo_count()
	section.paint(3, 4, 8, 14)
	var actual := []
	for x in range(3, 9):
		actual.append(ed.map.h_at(Vector2i(x, 5)))
	check(view + "の３番～８番の高さを直線で埋める", actual, [4, 6, 8, 10, 12, 14])
	check(view + "の断面の記録が一件増える", ed.history.undo_count(), count + 1)
	check(view + "の記録名", ed.history.undo_label(), "断面で描く")
	ed.undo()
	check(view + "で一回戻すと地図全体が編集前の高さ", ed.map.heights == before, true)
	check(view + "で戻した後の記録数", ed.history.undo_count(), count)


func test_profile() -> void:
	# 3：線を一端だけ選んだ途中では断面を作らない。
	section.line_mode = "line"
	section.line_a = Vector2i(-1, -1)
	section.line_b = Vector2i(-1, -1)
	check("線の両端がないと空", section.cells(), [])
	section.line_a = Vector2i(2, 2)
	check("線の始点だけでは空", section.cells(), [])
	section.line_b = Vector2i(12, 7)
	var line: Array = section.cells()
	check("線は指定した始点から終点まで", not line.is_empty() and line.front() == Vector2i(2, 2) and line.back() == Vector2i(12, 7), true)

	# 4～7：段差、縦軸の上限、断面の点と番号・高さの往復。
	row(5)
	check("高さ４の縦軸", section.value_range(), Vector2i(0, 20))
	var peak := Vector2i(10, 5)
	ed.set_cell(peak, "", 30, -1)
	ed.flush()
	check("山の両側に登れない段差", section.steep(), [9, 10])
	check("高さ30の縦軸", section.value_range(), Vector2i(0, 40))
	ed.set_cell(peak, "", 41, -1)
	ed.flush()
	check("高さ41の縦軸", section.value_range(), Vector2i(0, 60))
	for pair in [Vector2i(0, 0), Vector2i(7, 13), Vector2i(18, 41), Vector2i(29, 60)]:
		var p: Vector2 = section.point_of(pair.x, pair.y)
		check("窓の点から元の番号へ %s" % pair, section.index_at(p.x), pair.x)
		check("窓の点から元の高さへ %s" % pair, section.height_at(p.y), pair.y)

	var wall := Vector2i(14, 5)
	ed.begin_edit()
	check("石の城壁を足場として配置", ed.place_object("wall_stone", wall), true)
	ed.end_edit()
	var idx: int = ed.map.idx(wall)
	var surface: int = ed.map.surface_at(idx)
	check("城壁には地面より高い歩ける面がある", ed.map.obj_walk[idx] == 1 and surface > ed.map.h_at(wall), true)
	check("断面は城壁上の歩ける高さになる", section.heights()[wall.x], surface)

	# 9～10：一点を塗るときの刻みと守り。
	ed.tools[ed.tool_i].snap_step = 6
	section.paint(0, 4, 0, 13)
	check("刻み６で目標13は12", ed.map.h_at(Vector2i(0, 5)), 12)
	ed.tools[ed.tool_i].snap_step = 1
	var protected_cell := Vector2i(1, 5)
	var mask: Array[Vector2i] = [protected_cell]
	ed.mask_set(mask, true)
	section.paint(1, 16, 2, 16)
	check("守ったマスは４のまま", ed.map.h_at(protected_cell), 4)
	check("守りのとなりのマスは16", ed.map.h_at(Vector2i(2, 5)), 16)


func send_motion(pixel: Vector2, held := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	if held:
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)


func move_pointer(pixel: Vector2) -> void:
	root.warp_mouse(pixel)
	send_motion(pixel)
	await settle()


func send_button(pixel: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)


func click(pixel: Vector2) -> void:
	await move_pointer(pixel)
	send_button(pixel, true)
	send_button(pixel, false)
	await settle()


func test_drag() -> void:
	# 11：断面に左押し→離れた点への一回の移動→左離しを送る。
	ed._open_dict(ed.BattleMap.blank_dict(30, 20))
	await settle()
	row(5)
	var start: Vector2 = section.get_global_transform_with_canvas() * section.point_of(6, 5)
	var finish: Vector2 = section.get_global_transform_with_canvas() * section.point_of(11, 10)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var want := before.duplicate()
	for k in range(6, 12):
		want[ed.map.idx(Vector2i(k, 5))] = k - 1
	var count: int = ed.history.undo_count()
	await move_pointer(start)
	check("断面の上では地図の道具の対象がない", ed._hover, Vector2i(-1, -1))
	send_button(start, true)
	send_motion(finish, true)
	send_button(finish, false)
	await settle()
	check("一度の移動で飛び越えた番号を補間し、別の場所を塗らない", ed.map.heights == want, true)
	check("ドラッグの履歴が一件増える", ed.history.undo_count(), count + 1)
	check("ドラッグの履歴の名前", ed.history.undo_label(), "断面で描く")
	ed.undo()
	check("ドラッグ全体を一回で取り消す", ed.map.heights == before, true)


func find_button(caption: String) -> Button:
	for button: Button in dock.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree():
			return button
	return null


func map_pixel(c: Vector2i) -> Vector2:
	var world: Vector2 = ed.to_screen(c.x + 0.5, c.y + 0.5, ed.map.h_at(c))
	return ed.get_canvas_transform() * world


func test_lock_and_line() -> void:
	# 12～13：小さな帯のボタンも地図も、同じウィンドウの通常入力で操作。
	var row_button := find_button("横の列")
	var column_button := find_button("縦の列")
	var lock_button := find_button("固定")
	var line_button := find_button("線を引く")
	check("横の列・縦の列・固定・線を引くのボタンを表示", row_button != null and column_button != null and lock_button != null and line_button != null, true)
	if row_button == null or column_button == null or lock_button == null or line_button == null:
		return
	await click(column_button.get_global_rect().get_center())
	check("縦の列ボタンで断面の方向を変更", section.line_mode, "column")
	await click(row_button.get_global_rect().get_center())
	check("横の列ボタンで断面の方向を変更", section.line_mode, "row")
	if lock_button.button_pressed:
		await click(lock_button.get_global_rect().get_center())
	section.locked = false
	ed.camera.position = ed.to_screen(12.5, 8.5, 4)
	ed.camera.force_update_scroll()
	var a := Vector2i(9, 6)
	var b := Vector2i(13, 10)
	await move_pointer(map_pixel(a))
	check("固定前はマウスがある横の列", [ed._hover, section._row], [a, a.y])
	await click(lock_button.get_global_rect().get_center())
	check("固定チェックを入れた", section.locked, true)
	await move_pointer(map_pixel(b))
	check("固定中に別のマスへ移動した", ed._hover, b)
	check("固定中は横の列を維持", section._row, a.y)
	await click(lock_button.get_global_rect().get_center())
	await move_pointer(map_pixel(b))
	check("固定を外すと新しい横の列", [section.locked, section._row], [false, b.y])

	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count: int = ed.history.undo_count()
	check("地図をクリックする道具は高さ", ed.tools[ed.tool_i].title, "高さ")
	await click(line_button.get_global_rect().get_center())
	await click(map_pixel(a))
	check("地図の一回目のクリックで始点を選ぶ", section.line_a, a)
	check("始点を選んでも地図を塗らない", ed.map.heights == before, true)
	await click(map_pixel(b))
	check("二回のクリックで断面の線を決める", [section.line_mode, section.line_a, section.line_b], ["line", a, b])
	check("終点を選んでも地図を塗らない", ed.map.heights == before, true)
	check("線を引く二回のクリックは地図の編集履歴を増やさない", ed.history.undo_count(), count)
	await RenderingServer.frame_post_draw
