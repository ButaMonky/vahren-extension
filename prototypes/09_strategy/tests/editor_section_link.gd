# TASK-047。窓と地図の同じマスを指し、印・数値・編集前の形を実入力で検査する。
extends "res://tests/editor_section_line.gd"

const W := 32
const H := 16
const ROW := 6


# どの試験も同じ地形を共有し、表示だけの操作が高さや履歴に影響しないことを確かめる。
func _initialize() -> void:
	view = "地図と断面"
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	root.add_child(ed)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await settle()
	var old_pointer := root.get_mouse_position()
	ed.set_mode("height")
	ed._open_dict(ed.BattleMap.blank_dict(W, H))
	ed.set_view_mode("top")
	section = ed.find_child("SectionView", true, false)
	ed.camera.position = ed.to_screen(15.5, ROW + 0.5, 4)
	ed.camera.force_update_scroll()
	await settle()
	await point(pixel(Vector2i(15, ROW)))
	await key(KEY_MASK_ALT | KEY_I)
	ed.begin_edit()
	ed.set_cell(Vector2i(0, ROW), "", 11, -1)
	ed.set_cell(Vector2i(11, ROW), "", 9, -1)
	ed.set_cell(Vector2i(12, ROW), "sand", 16, -1)
	ed.set_cell(Vector2i(13, ROW), "", 2, -1)
	ed.end_edit()
	ed.flush()
	await settle()
	var available := true
	for id in ["map_marker_cell", "plot_marker_index", "shadow_heights", "selected_map_cells"]:
		var found: bool = section.has_method(id)
		check(id + "を取得できる", found, true)
		available = available and found
	var details: Label = section.find_child("HoverDetails", true, false)
	check("左下の詳細表示がある", details != null, true)
	if available and details != null:
		await test_hover(details)
		await test_shadow_and_range()
		await test_map_double_click()
	root.warp_mouse(old_pointer)
	ed.queue_free()
	await settle()
	check("編集画面と窓を解放", is_instance_valid(ed), false)
	print("地図と断面の連動の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 窓内の高さ・番号をウィンドウの入力位置にする。
func graph(k: int, h: int) -> Vector2:
	return section.get_global_transform_with_canvas() * section.point_of(k, h)


# 画面内の一つの点の近くで白い線の実画素を探す。
func white_near(img: Image, pos: Vector2) -> bool:
	var at := Vector2i(pos * Vector2(img.get_size()) / root.get_visible_rect().size)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var c := img.get_pixelv(at + Vector2i(x, y))
			if minf(c.r, minf(c.g, c.b)) > 0.88: return true
	return false


# 真上のマスの内側で、断面の中央線・縁・番号が描かれない画素を採る。
func tile_tint(img: Image, k: int) -> Color:
	var pos: Vector2 = ed.get_canvas_transform() * ed.to_screen(k + 0.25, ROW + 0.25, 4)
	return img.get_pixelv(Vector2i(pos * Vector2(img.get_size()) / root.get_visible_rect().size))


# 座標・地形名・高さ・符号付きの差を、表記の空白と全角の違いを除いて確認する。
func check_readout(details: Label, location: Vector2i, height: int, terrain: String, difference: int) -> void:
	var shown := details.text.replace(" ", "").replace("　", "").replace("＋", "+").replace("−", "-")
	check("左下に正しいマス座標 %s" % location, shown.contains(str(location).replace(" ", "")), true)
	check("左下に地形名 " + terrain, shown.contains(terrain), true)
	var number := RegEx.new()
	number.compile("高さ[^0-9]*" + str(height) + "(?![0-9])")
	check("左下にそのマスの高さ %d" % height, number.search(shown) != null, true)
	check("左下に隣との差 %+d" % difference, shown.contains("%+d" % difference), true)


# 窓から地図、地図から窓の両方向で表示を調べ、マウスが外れる場合も検査する。
func test_hover(details: Label) -> void:
	var c := Vector2i(12, ROW)
	var history: int = ed.history.undo_count()
	await point(graph(c.x, 31))
	check("窓の12番を指すと地図に同じマスの枠", section.map_marker_cell(), c)
	check("窓を指している間は地図から来る縦線がない", section.plot_marker_index(), -1)
	check_readout(details, c, 16, "砂浜", 7)
	var layout: Rect2 = section.get_global_rect()
	check("詳細は断面の左下に表示", details.is_visible_in_tree() and details.get_global_rect().position.x < layout.get_center().x and details.get_global_rect().get_center().y > layout.get_center().y, true)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var upper_edge: Vector2 = ed.get_canvas_transform() * ed.to_screen(12.5, ROW, 16)
	check("地図の対象マスの辺に白枠を描く", white_near(img, upper_edge), true)
	await point(pixel(c))
	check("地図の同じマスを指すと窓の12番に縦線", section.plot_marker_index(), 12)
	check("地図を指すと窓から来る白枠が消える", section.map_marker_cell(), Vector2i(-1, -1))
	check_readout(details, c, 16, "砂浜", 7)
	await RenderingServer.frame_post_draw
	img = root.get_texture().get_image()
	check("断面の指した列に実際の白い縦線", white_near(img, graph(12, 45)), true)
	await point(graph(0, 25))
	check_readout(details, Vector2i(0, ROW), 11, "草地", 7)
	await point(graph(13, 25))
	check_readout(details, Vector2i(13, ROW), 2, "草地", -14)
	await point(pixel(Vector2i(12, ROW + 2)))
	check("断面の外のマスに動くと窓の縦線が消える", section.plot_marker_index(), -1)
	check("マウスを動かしても編集履歴を作らない", ed.history.undo_count(), history)


# 準備した高低差から、一筆を始める前の断面を独立に作る。
func original_profile() -> PackedInt32Array:
	var values := PackedInt32Array()
	values.resize(W)
	values.fill(4)
	values[0] = 11
	values[11] = 9
	values[12] = 16
	values[13] = 2
	return values


# ドラッグ中の地面が変わっても、一筆前の形と選んだ区間の位置を正しく持つ。
func test_shadow_and_range() -> void:
	var before: PackedInt32Array = ed.map.heights.duplicate()
	await click(button_with("なぞる").get_global_rect().get_center())
	var start := graph(12, 22)
	var end := graph(14, 30)
	await point(start)
	mouse(start, true)
	await point(end, true)
	check("描いた途中で元の16を消し新しい地面が見える", ed.map.h_at(Vector2i(12, ROW)), 22)
	check("影は変更済みの箇所も含め押す前の全32点", section.shadow_heights(), original_profile())
	mouse(end, false)
	await settle()
	check("ボタンを離すと影が消える", section.shadow_heights(), PackedInt32Array())
	ed.undo()
	check("一筆を戻すと元の地形", ed.map.heights == before, true)
	await click(button_with("選んで動かす").get_global_rect().get_center())
	await point(pixel(Vector2i(6, ROW + 2)))
	await RenderingServer.frame_post_draw
	var unselected: Image = root.get_texture().get_image()
	start = graph(17, 4)
	end = graph(14, 4)
	await drag(start, end)
	var selected := [Vector2i(14, ROW), Vector2i(15, ROW), Vector2i(16, ROW), Vector2i(17, ROW)]
	check("右から左へ選んだ区間14～17番の4マスを地図でも表示", section.selected_map_cells(), selected)
	await point(pixel(Vector2i(6, ROW + 2)))
	check("マウスが離れても選んだ範囲を表示", section.selected_map_cells(), selected)
	await RenderingServer.frame_post_draw
	var highlighted: Image = root.get_texture().get_image()
	check("地図の選択範囲の両端を実際に着色", [tile_tint(highlighted, 14) != tile_tint(unselected, 14), tile_tint(highlighted, 17) != tile_tint(unselected, 17)], [true, true])
	check("離れたマスの色は同じ", tile_tint(highlighted, 5), tile_tint(unselected, 5))
	await point(graph(15, 4))
	mouse(graph(15, 4), true)
	await point(graph(15, 12), true)
	check("選んだ範囲を動かす途中も開始時の全点が影に残る", section.shadow_heights(), original_profile())
	mouse(graph(15, 12), false)
	await settle()
	check("範囲の移動が終わると影を消す", section.shadow_heights(), PackedInt32Array())
	ed.undo()


# 通常クリックの押下・解放の後、二回目の押下にダブルクリックの印を付ける。
func map_double(c: Vector2i) -> void:
	var pos: Vector2 = ed.get_canvas_transform() * ed._g(c.x + 0.5, c.y + 0.5)
	await point(pos)
	mouse(pos, true)
	mouse(pos, false)
	var second := InputEventMouseButton.new()
	second.position = pos
	second.global_position = pos
	second.button_index = MOUSE_BUTTON_LEFT
	second.button_mask = MOUSE_BUTTON_MASK_LEFT
	second.pressed = true
	second.double_click = true
	root.push_input(second, true)
	mouse(pos, false)
	await settle()


# 断面の両端にも余白を作れることを、全体表示から両視点で確かめる。
func test_map_double_click() -> void:
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count: int = ed.history.undo_count()
	for pair in [["top", "横の列", Vector2i(16, 7), 16], ["top", "横の列", Vector2i(0, 9), 0], ["iso", "縦の列", Vector2i(18, 15), 15]]:
		view = pair[0]
		ed.set_view_mode(view)
		var c: Vector2i = pair[2]
		ed.camera.position = ed.to_screen(c.x + 0.5, c.y + 0.5, 4)
		ed.camera.force_update_scroll()
		await click(button_with(pair[1]).get_global_rect().get_center())
		await key(KEY_HOME)
		await map_double(c)
		var index: int = pair[3]
		var path: Array = section.cells()
		check("二回クリックしたマス %s を通る断面" % c, path[index], c)
		var plot: Rect2 = section._plot()
		check("指定マス %s が窓の横の中央" % c, absf(section.point_of(index, 4).x - plot.get_center().x) < 1.0, true)
		check("地図を二回クリックしても地面を塗らない", ed.map.heights == before, true)
		check("断面を移すだけの操作は編集履歴を増やさない", ed.history.undo_count(), count)
