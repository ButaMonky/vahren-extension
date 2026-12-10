# TASK-045。斜めと真上の両方で、断面の指定・端のつかみ判定・実際の地図表示を検査する。
extends SceneTree

const SIZE := Vector2i(24, 18)
var ed
var section
var ok := 0
var ng := 0
var view: String


# どの視点・どの操作で失敗したかを出す。
func check(label: String, actual, expected) -> void:
	if actual == expected:
		ok += 1
		print("OK ", view, " ", label)
	else:
		ng += 1
		print("NG ", view, " ", label, "　結果=", actual, "　期待=", expected)


# レイアウト・カメラ・マウス位置が反映されるまで待つ。
func settle() -> void:
	for i in 3:
		await process_frame


# 通常の編集画面を開き、閉じる前に元のマウス位置へ戻す。
func _initialize() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	root.add_child(ed)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await settle()
	var old_pointer := root.get_mouse_position()
	ed.set_mode("height")
	section = ed.find_child("SectionView", true, false)
	for mode in ["iso", "top"]:
		view = mode
		ed._open_dict(ed.BattleMap.blank_dict(SIZE.x, SIZE.y))
		ed.set_view_mode(mode)
		ed.camera.zoom = Vector2(2, 2) if mode == "top" else Vector2.ONE
		ed.camera.position = ed.to_screen(12.5, 8.5, 4)
		ed.camera.force_update_scroll()
		await settle()
		check("表示する視点", ed.view_mode, mode)
		if has_controls():
			await test_rows()
			await test_numbers()
			await test_endpoints()
	root.warp_mouse(old_pointer)
	ed.queue_free()
	await settle()
	check("編集画面を解放", is_instance_valid(ed), false)
	print("断面の位置の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 設定に使うボタンは、実際に見えている日本語の表示名から探す。
func button_with(text: String) -> Button:
	for button: Button in section.find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


# 部品が欠けたときにも異常終了せず、どの条件が失敗したかを記録する。
func has_controls() -> bool:
	if not is_instance_valid(section):
		check("断面の窓がある", false, true)
		return false
	var present := true
	for caption in ["横の列", "縦の列", "線を引く"]:
		var found := button_with(caption) != null
		check(caption + "を表示", found, true)
		present = present and found
	check("固定のチェックを廃止", button_with("固定"), null)
	for id in ["SectionIndex", "StartX", "StartY", "EndX", "EndY", "PreviousSection", "NextSection", "StartCoordinate", "EndCoordinate"]:
		var control = section.find_child(id, true, false)
		var found := is_instance_valid(control)
		check(id + "がある", found, true)
		present = present and found
	var geometry: bool = section.has_method("map_overlay_geometry")
	check("断面を地図に描く点を取得できる", geometry, true)
	return present and geometry


# 平らな草地で独立に求めたマスの中心を画面座標へ移す。
func pixel(c: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(c.x + 0.5, c.y + 0.5, 4)


# 実際のカーソルと入力イベントの座標を合わせる。
func point(pos: Vector2, held := false) -> void:
	root.warp_mouse(pos)
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)
	await settle()


# 左ボタンを押す・離すイベントをウィンドウへ届ける。
func mouse(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)


# 通常のクリックでボタンまたは地図を選ぶ。
func click(pos: Vector2) -> void:
	await point(pos)
	mouse(pos, true)
	mouse(pos, false)
	await settle()


# キーを押して離す。数値入力時は文字と修飾キーも実際の入力と同じにする。
func key(code: Key, shift := false, ctrl := false, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.alt_pressed = bool(code & KEY_MASK_ALT)
		event.keycode = code & ~KEY_MASK_ALT
		event.physical_keycode = event.keycode
		event.unicode = character
		event.pressed = down
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		root.push_input(event, true)
	await settle()


# 現在表示されている数値を選択し、キーで打ち替えて Enter で決定する。
func type_number(id: String, number: int) -> void:
	await enter_number(id, number)
	var spin: SpinBox = section.find_child(id, true, false)
	check(id + "の確定値", int(spin.value), clampi(number, int(spin.min_value), int(spin.max_value)))


# 境界を越える値も実際に打ち込み、補正結果は呼び出し元で照合する。
func enter_number(id: String, number: int) -> void:
	var spin = section.find_child(id, true, false)
	check(id + "の入力欄を表示", spin.is_visible_in_tree(), true)
	# 数字をクリックして横棒を直接入力に切り替えてから、実際のキーで打ち替える。
	var bar: Rect2 = spin.bar.get_global_rect()
	await click(Vector2(bar.end.x - 7, bar.get_center().y))
	check(id + "の数字から直接入力", spin.get_line_edit().has_focus(), true)
	await key(KEY_A, false, true)
	for letter in str(number):
		var code: int = letter.unicode_at(0)
		await key(code as Key, false, false, code)
	await key(KEY_ENTER)


# 座標から横一列または縦一列の期待値を作る。
func expected_axis(index: int, vertical: bool) -> Array[Vector2i]:
	var expected: Array[Vector2i] = []
	for k in (SIZE.y if vertical else SIZE.x):
		expected.append(Vector2i(index, k) if vertical else Vector2i(k, index))
	return expected


# 座標ラベルの文字と左右の配置を、地図のマスから独立に照合する。
func labels(a: Vector2i, b: Vector2i) -> void:
	var left: Label = section.find_child("StartCoordinate", true, false)
	var right: Label = section.find_child("EndCoordinate", true, false)
	check("窓の両端の座標", [left.text, right.text], [str(a), str(b)])
	var left_box := left.get_global_rect()
	var right_box := right.get_global_rect()
	var left_x := left_box.position.x if left.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT else left_box.get_center().x
	var right_x := right_box.end.x if right.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT else right_box.get_center().x
	check("始点は窓の左半分、終点は右半分に表示", left.is_visible_in_tree() and right.is_visible_in_tree() and left_x < section.get_global_rect().get_center().x and right_x > section.get_global_rect().get_center().x, true)


# キー・列ボタン・窓内外の移動で、地図上の全マスの並びを確認する。
func test_rows() -> void:
	await click(button_with("横の列").get_global_rect().get_center())
	await point(pixel(Vector2i(7, 5)))
	await key(KEY_MASK_ALT | KEY_I)
	var expected := expected_axis(5, false)
	check("Alt+Iでマウス下を通る横の列", section.cells(), expected)
	await point(pixel(Vector2i(10, 8)))
	check("別のマスを指しても列を保持", [ed._hover, section.cells()], [Vector2i(10, 8), expected])
	var plot: Vector2 = section.get_global_transform_with_canvas() * section.point_of(7, 8)
	await point(plot)
	check("断面の窓に入っても列を保持", [ed._hover, section.cells()], [Vector2i(-1, -1), expected])
	labels(Vector2i(0, 5), Vector2i(23, 5))
	await test_row_band(plot)
	await point(pixel(Vector2i(11, 9)))
	await key(KEY_MASK_ALT | KEY_I, true)
	check("Alt+Shift+Iで縦の列に切り替わる", section.line_mode, "column")
	await key(KEY_MASK_ALT | KEY_I)
	check("Alt+Iでマウス下を通る縦の列", section.cells(), expected_axis(11, true))
	await key(KEY_PAGEUP)
	check("PageUpで縦の列を一つ戻す", section.cells(), expected_axis(10, true))
	await key(KEY_PAGEDOWN)
	check("PageDownで縦の列を一つ進める", section.cells(), expected_axis(11, true))
	await key(KEY_MASK_ALT | KEY_I, true)
	check("Alt+Shift+Iでもう一度横の列になる", section.line_mode, "row")
	# I は押した時の実マウス位置を読むため、ボタンの確認に使う9行目を改めて指す。
	await point(pixel(Vector2i(11, 9)))
	await key(KEY_MASK_ALT | KEY_I)
	var prev: Button = section.find_child("PreviousSection", true, false)
	var next: Button = section.find_child("NextSection", true, false)
	await click(prev.get_global_rect().get_center())
	check("上のボタンで横の列を一つ戻す", section.cells(), expected_axis(8, false))
	await click(next.get_global_rect().get_center())
	check("下のボタンで横の列を一つ進める", section.cells(), expected_axis(9, false))


# 幅を変えるホイールを断面に送り、地図に描く帯を比較する。
func wheel(pos: Vector2, up: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	event.shift_pressed = true
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 地図上の指定点が、実装の返した外周の線分上にあるか調べる。
func on_boundary(edges: PackedVector2Array, target: Vector2) -> bool:
	for i in range(0, edges.size() - 1, 2):
		var hit := Geometry2D.get_closest_point_to_segment(target, edges[i], edges[i + 1])
		if hit.distance_to(target) < 0.01:
			return true
	return false


# 横一列の幅１では、行4～6が帯になり、外周は格子のy=4とy=7にある。
func test_row_band(plot: Vector2) -> void:
	var geometry: Dictionary = section.map_overlay_geometry()
	check("幅0なら外周線はない", geometry.band_edges.size(), 0)
	await wheel(plot, true)
	geometry = section.map_overlay_geometry()
	var edge: PackedVector2Array = geometry.band_edges
	check("幅1の帯の外周が両側を通る", [on_boundary(edge, ed.to_screen(10.5, 4, 4)), on_boundary(edge, ed.to_screen(10.5, 7, 4))], [true, true])
	check("中央に外周線を重ねない", on_boundary(edge, ed.to_screen(10.5, 5.5, 4)), false)
	await wheel(plot, false)


# 数値欄、キー、ボタンはすべて同じ地図の範囲で止まる。
func test_numbers() -> void:
	var prev: Button = section.find_child("PreviousSection", true, false)
	var next: Button = section.find_child("NextSection", true, false)
	await type_number("SectionIndex", -3)
	check("横の列の負の入力を上端に丸める", section.cells(), expected_axis(0, false))
	await click(prev.get_global_rect().get_center())
	check("上端で前のボタンを押しても止まる", section.cells(), expected_axis(0, false))
	await type_number("SectionIndex", 80)
	check("横の列の大きすぎる入力を下端に丸める", section.cells(), expected_axis(17, false))
	await point(pixel(Vector2i(8, 7)))
	await key(KEY_PAGEDOWN)
	check("下端でPageDownを押しても止まる", section.cells(), expected_axis(17, false))
	await click(button_with("縦の列").get_global_rect().get_center())
	await type_number("SectionIndex", -2)
	await point(pixel(Vector2i(8, 7)))
	await key(KEY_PAGEUP)
	check("縦の列で負の入力とPageUpは左端まで", section.cells(), expected_axis(0, true))
	await type_number("SectionIndex", 41)
	await click(next.get_global_rect().get_center())
	check("縦の列で大きすぎる入力と次のボタンは右端まで", section.cells(), expected_axis(23, true))
	await type_number("SectionIndex", 7)
	check("数値入力で指定した縦の列", section.cells(), expected_axis(7, true))
	labels(Vector2i(7, 0), Vector2i(7, 17))


# 始点の印からの距離を画面ピクセルで決めてドラッグする。
func drag(from: Vector2, to: Vector2) -> void:
	await point(from)
	mouse(from, true)
	await point(to, true)
	mouse(to, false)
	await settle()


# 線の座標入力、両端のドラッグ、地図や窓に表示する座標を検査する。
func test_endpoints() -> void:
	await click(button_with("線を引く").get_global_rect().get_center())
	await click(pixel(Vector2i(7, 5)))
	await click(pixel(Vector2i(13, 9)))
	check("2回のクリックで線の両端を指定", [section.line_a, section.line_b], [Vector2i(7, 5), Vector2i(13, 9)])
	await type_number("StartX", -10)
	await type_number("StartY", 99)
	await type_number("EndX", 99)
	await type_number("EndY", -3)
	check("線の四つの数値欄を地図の端に収める", [section.line_a, section.line_b], [Vector2i(0, 17), Vector2i(23, 0)])
	labels(Vector2i(0, 17), Vector2i(23, 0))
	await type_number("StartX", 7)
	await type_number("StartY", 5)
	await type_number("EndX", 13)
	await type_number("EndY", 9)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count: int = ed.history.undo_count()
	var screen_scale := root.get_screen_transform().get_scale()
	await drag(pixel(Vector2i(7, 5)) + Vector2(8, 0) / screen_scale, pixel(Vector2i(8, 6)))
	check("始点から8pxでつかみ、終点を保つ", [section.line_a, section.line_b], [Vector2i(8, 6), Vector2i(13, 9)])
	await drag(pixel(Vector2i(13, 9)) + Vector2(0, 8) / screen_scale, pixel(Vector2i(12, 10)))
	check("終点から8pxでつかみ、始点を保つ", [section.line_a, section.line_b], [Vector2i(8, 6), Vector2i(12, 10)])
	check("端のドラッグは地形も編集履歴も変えない", [ed.map.heights == before, ed.history.undo_count()], [true, count])
	var expected := [Vector2i(8, 6), Vector2i(9, 7), Vector2i(10, 8), Vector2i(11, 9), Vector2i(12, 10)]
	check("断面の全マスが始から終へ並ぶ", section.cells(), expected)
	labels(Vector2i(8, 6), Vector2i(12, 10))
	var geometry: Dictionary = section.map_overlay_geometry()
	var centers := PackedVector2Array()
	for c: Vector2i in expected:
		centers.append(ed.to_screen(c.x + 0.5, c.y + 0.5, 4))
	check("描画に使う全マス", geometry.cells, expected)
	check("描画の全点が各マスの中心", geometry.points, centers)
	check("地図の「始」と「終」の座標", [geometry.start, geometry.end], [centers[0], centers[4]])
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	check("地図に黄色の断面線が描かれる", has_gold(picture, pixel(Vector2i(9, 7))), true)
	await drag(pixel(Vector2i(8, 6)) + Vector2(9, 0) / screen_scale, pixel(Vector2i(10, 6)))
	check("9px離れると端をつかまない", [section.line_a, section.line_b], [Vector2i(8, 6), Vector2i(12, 10)])


# 実画面の断面色を中心付近で採取し、地面との重なりや丸めの差は許す。
func has_gold(picture: Image, pos: Vector2) -> bool:
	var at := Vector2i(pos * Vector2(picture.get_size()) / root.get_visible_rect().size)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var c := picture.get_pixelv(at + Vector2i(x, y))
			if c.r > 0.85 and c.g > 0.68 and c.g < 0.95 and c.b < 0.45:
				return true
	return false
