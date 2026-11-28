# TASK-046。断面の目盛り・移動・数値入力を、TASK-045 と同じウィンドウ入力で調べる。
extends "res://tests/editor_section_line.gd"

const WIDTH := 64
const ROW := 6


# 編集を開始する。下の横一列に高さ37の山を一つ用意する。
func _initialize() -> void:
	view = "断面"
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await settle()
	var original_pointer := root.get_mouse_position()
	ed.set_mode("height")
	ed._open_dict(ed.BattleMap.blank_dict(WIDTH, 16))
	ed.set_view_mode("top")
	section = ed.find_child("SectionView", true, false)
	ed.camera.position = ed.to_screen(20.5, 6.5, 4)
	ed.camera.force_update_scroll()
	await settle()
	await point(pixel(Vector2i(20, ROW)))
	await key(KEY_MASK_ALT | KEY_I)
	ed.set_cell(Vector2i(42, ROW), "", 37, -1)
	ed.flush()
	await settle()
	var available := true
	for id in ["ScaleLower", "ScaleUpper"]:
		var found := section.find_child(id, true, false) is SpinBox
		check(id + "の数値欄がある", found, true)
		available = available and found
	for method in ["grid_heights", "visible_indices"]:
		var found: bool = section.has_method(method)
		check(method + "を取得できる", found, true)
		available = available and found
	check("一度だけ合わせる「自動」ボタン", button_with("自動") != null, true)
	if available and button_with("自動") != null:
		await test_limits_and_grid()
		await test_zoom_and_pan()
		await test_grips_at_scale()
		await test_point_entry()
	root.warp_mouse(original_pointer)
	ed.queue_free()
	await settle()
	check("断面と編集画面を解放", is_instance_valid(ed), false)
	print("断面の目盛りの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 数値欄をクリックして数字を入れる。上下が逆転する入力は、順序が保たれるか別に確かめる。
func enter_bound(id: String, value: int) -> void:
	var spin: SpinBox = section.find_child(id, true, false)
	await click(spin.get_line_edit().get_global_rect().get_center())
	await key(KEY_A, false, true)
	for digit in str(value):
		var code: int = digit.unicode_at(0)
		await key(code as Key, false, false, code)
	await key(KEY_ENTER)


# 目盛りの位置が2・6・10の格子に並び、倍率を変えると3種類すべてが現れることを確かめる。
func test_limits_and_grid() -> void:
	check("高さ37の山があっても初期の縦軸は0～64", section.value_range(), Vector2i(0, 64))
	await type_number("ScaleUpper", 53)
	await type_number("ScaleLower", 11)
	check("上下を手入力すると11～53", section.value_range(), Vector2i(11, 53))
	await enter_bound("ScaleLower", 99)
	var bounds: Vector2i = section.value_range()
	check("下に上限より高い値を入れても正の範囲", bounds.x >= 0 and bounds.x < bounds.y and bounds.y <= 255, true)
	await enter_bound("ScaleUpper", 0)
	bounds = section.value_range()
	check("上に0を入れても正の範囲", bounds.x >= 0 and bounds.x < bounds.y and bounds.y <= 255, true)
	await click(button_with("自動").get_global_rect().get_center())
	check("自動で現在の高さ37を含む従来の縦軸", section.value_range(), Vector2i(0, 50))
	ed.set_cell(Vector2i(42, ROW), "", 73, -1)
	ed.flush()
	await settle()
	check("山が高くなっても自動で合わせた軸を保つ", section.value_range(), Vector2i(0, 50))
	var previous := 0
	var steps: Array[int] = []
	for maximum in [10, 24, 36, 48, 64, 96, 160, 255]:
		await type_number("ScaleUpper", maximum)
		if maximum == 10:
			await test_grid_drawing()
		var ticks: Array = section.grid_heights()
		var tick: int = ticks[1] - ticks[0] if ticks.size() >= 2 else 0
		var expected: Array[int] = []
		if tick in [2, 6, 10]:
			for h in range(0, maximum + 1, tick):
				expected.append(h)
		check("上限%dの主線は等間隔の全目盛り" % maximum, ticks, expected)
		check("縮小すると目盛りの間隔は同じか広くなる", tick >= previous and tick in [2, 6, 10], true)
		if tick != previous: steps.append(tick)
		previous = tick
	check("拡大から縮小までの目盛りの間隔", steps, [2, 6, 10])
	await type_number("ScaleUpper", 64)


# 指定した小領域で一番明るい画素を採る。画像と窓の座標系は別々に換算する。
func brightest(img: Image, local: Vector2, radius: Vector2i) -> float:
	var scale := Vector2(img.get_size()) / root.get_visible_rect().size
	var start := Vector2i((screen_at(local) - Vector2(radius)) * scale)
	var end := Vector2i((screen_at(local) + Vector2(radius)) * scale)
	var high := 0.0
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			high = maxf(high, img.get_pixel(x, y).get_luminance())
	return high


# 縦の6ごとの強調、横の各マスの細線、5マスごとの数字を実画面で比較する。
func test_grid_drawing() -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var sixth := brightest(img, section.point_of(20, 6), Vector2i(1, 1))
	var minor := brightest(img, section.point_of(20, 8), Vector2i(1, 1))
	var clear := brightest(img, section.point_of(20, 7), Vector2i(1, 1))
	check("6刻みの線は2刻みの線より強く、どちらも背景から見分けられる", sixth > minor and minor > clear, true)
	var pitch: float = section.point_of(21, 7).x - section.point_of(20, 7).x
	var boundary := brightest(img, section.point_of(20, 7) + Vector2(pitch * 0.5, 0), Vector2i(1, 1))
	check("横の1マスの境界に細線がある", boundary > clear, true)
	var plot: Rect2 = section._plot()
	var mark := Vector2(section.point_of(20, 7).x, plot.end.y + 8)
	var numbered := brightest(img, mark, Vector2i(6, 5))
	var plain := brightest(img, mark + Vector2(pitch, 0), Vector2i(6, 5))
	check("横軸は20番に数字を表示し、次の21番は空く", numbered > plain + 0.15, true)


# 断面のローカル座標をウィンドウのイベント座標にする。
func screen_at(local: Vector2) -> Vector2:
	return section.get_global_transform_with_canvas() * local


# GUIがホイールの送り先を解放するところまで、押下と解放を対にして送る。
func zoom_wheel(local: Vector2, up: bool, ctrl: bool, alt: bool) -> void:
	var pos := screen_at(local)
	await point(pos)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.position = pos
		event.global_position = pos
		event.ctrl_pressed = ctrl
		event.alt_pressed = alt
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 中ボタンを押してドラッグする。移動中のボタンと、移動した実距離をイベントに載せる。
func pan(local: Vector2, delta: Vector2) -> void:
	var origin := screen_at(local)
	var target := screen_at(local + delta)
	await point(origin)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_MIDDLE
		event.button_mask = MOUSE_BUTTON_MASK_MIDDLE if down else 0
		event.position = origin if down else target
		event.global_position = event.position
		event.pressed = down
		root.push_input(event, true)
		if down:
			var motion := InputEventMouseMotion.new()
			motion.position = target
			motion.global_position = target
			motion.relative = target - origin
			motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
			root.push_input(motion, true)
	await settle()


# 表示領域に少しでも入るマスを独立に求め、地図を明るくする全点を比較する。
func test_visible_segment(plot: Rect2) -> void:
	var centers := PackedVector2Array()
	var indices: Array[int] = []
	var pitch: float = section.point_of(1, 24).x - section.point_of(0, 24).x
	for k in WIDTH:
		var x: float = section.point_of(k, 24).x
		if x + pitch * 0.5 > plot.position.x + 0.001 and x - pitch * 0.5 < plot.end.x - 0.001:
			indices.append(k)
			centers.append(ed.to_screen(k + 0.5, ROW + 0.5, 0))
	check("横拡大すると全64マスの一部分だけが見える", indices.size() > 1 and indices.size() < WIDTH, true)
	if indices.is_empty(): return
	check("見える番号の両端は窓に入るマス", section.visible_indices(), Vector2i(indices.front(), indices.back()))
	var geometry: Dictionary = section.map_overlay_geometry()
	check("地図の線に明るく描く各点は表示中のマスだけ", geometry.get("visible_points"), centers)


# マウスを中央から外し、拡大の基準点・横の移動・画面と地形座標の往復を確かめる。
func test_zoom_and_pan() -> void:
	var plot: Rect2 = section._plot()
	var anchor: Vector2 = section.point_of(18, 24)
	var old_pitch: float = section.point_of(19, 24).x - anchor.x
	await zoom_wheel(anchor, true, true, false)
	var narrowed: Vector2i = section.value_range()
	check("Ctrl+ホイール上で縦を拡大", narrowed.y - narrowed.x < 64, true)
	check("縦の拡大でカーソル下の高さ24を保つ", section.height_at(anchor.y), 24)
	check("縦だけ拡大すると横の幅は同じ", is_equal_approx(section.point_of(19, 24).x - section.point_of(18, 24).x, old_pitch), true)
	await zoom_wheel(anchor, false, true, false)
	var expanded: Vector2i = section.value_range()
	check("Ctrl+ホイール下で縦を縮小", expanded.y - expanded.x > narrowed.y - narrowed.x, true)
	await zoom_wheel(anchor, true, true, false)
	for i in 2:
		await zoom_wheel(anchor, true, false, true)
	var pitch: float = section.point_of(19, 24).x - section.point_of(18, 24).x
	check("Alt+ホイール上で1マスの幅が広がる", pitch > old_pitch, true)
	check("横を拡大しても中心にしたマスの位置を保つ", absf(section.point_of(18, 24).x - anchor.x) < 1.0, true)
	test_visible_segment(plot)
	var before: Vector2 = section.point_of(18, 24)
	var heights_before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	await pan(before, Vector2(pitch * 2, 12))
	var after: Vector2 = section.point_of(18, 24)
	check("中ドラッグで横に2マス分移る", absf(after.x - before.x - pitch * 2) < 1.0, true)
	check("中ドラッグで縦にも表示が動く", after.y > before.y + 3, true)
	check("軸を動かしても地図と履歴を保つ", [ed.map.heights == heights_before, ed.history.undo_count()], [true, history])
	for pair: Vector2i in [Vector2i(16, 18), Vector2i(19, 24), Vector2i(23, 30)]:
		var local: Vector2 = section.point_of(pair.x, pair.y)
		check("拡大・移動後のマスと高さの往復 %s" % pair, [plot.has_point(local), section.index_at(local.x), section.height_at(local.y)], [true, pair.x, pair.y])
	await zoom_wheel(anchor, false, false, true)
	check("Alt+ホイール下で横を縮小", section.point_of(19, 24).x - section.point_of(18, 24).x < pitch, true)
	await key(KEY_HOME)
	check("Homeで縦は0～最高73＋10", section.value_range(), Vector2i(0, 83))
	check("Homeで横は全64マス", section.visible_indices(), Vector2i(0, 63))
	ed.set_cell(Vector2i(42, ROW), "", 255, -1)
	ed.flush()
	await key(KEY_HOME)
	check("最高255でもHomeは上に10の余白を残す", section.value_range(), Vector2i(0, 265))
	check("Homeの表示余白で地形の高さは変わらない", ed.map.h_at(Vector2i(42, ROW)), 255)


# 横はHome後の64マス、縦は手入力した8～32として、イベント位置を独立に計算する。
func fixed_point(k: int, height: int) -> Vector2:
	var plot: Rect2 = section._plot()
	return screen_at(Vector2(plot.position.x + plot.size.x * (k + 0.5) / WIDTH,
		plot.end.y - plot.size.y * (height - 8) / 24.0))


# なぞる・引っぱる・選んで動かすを同じ手入力の目盛りで操作する。
func test_grips_at_scale() -> void:
	await type_number("ScaleLower", 8)
	await type_number("ScaleUpper", 32)
	ed.begin_edit()
	for k in range(8, 40):
		ed.set_cell(Vector2i(k, ROW), "", 16, -1)
	ed.end_edit()
	ed.flush()
	await click(button_with("なぞる").get_global_rect().get_center())
	var before: int = ed.history.undo_count()
	await drag(fixed_point(12, 18), fixed_point(14, 22))
	check("なぞると拡大した目盛りの高さ18・20・22に描ける",
		[ed.map.h_at(Vector2i(12, ROW)), ed.map.h_at(Vector2i(13, ROW)), ed.map.h_at(Vector2i(14, ROW))], [18, 20, 22])
	check("なぞった線は一件", ed.history.undo_count(), before + 1)
	ed.undo()
	await click(button_with("引っぱる").get_global_rect().get_center())
	await drag(fixed_point(24, 16), fixed_point(24, 26))
	check("引っぱると縦軸に合わせて10上がる", ed.map.h_at(Vector2i(24, ROW)), 26)
	ed.undo()
	await click(button_with("選んで動かす").get_global_rect().get_center())
	await drag(fixed_point(27, 16), fixed_point(29, 16))
	await drag(fixed_point(28, 16), fixed_point(28, 10))
	var actual: Array[int] = []
	for k in range(27, 30):
		actual.append(ed.map.h_at(Vector2i(k, ROW)))
	check("選んで動かすと3マスとも縦軸に合わせて6下がる", actual, [10, 10, 10])
	ed.undo()


# 通常の一回目の押下と解放、二回目のダブルクリックと解放を送る。
func double_click_point(k: int, height: int) -> LineEdit:
	var pos := fixed_point(k, height)
	await point(pos)
	mouse(pos, true)
	mouse(pos, false)
	var again := InputEventMouseButton.new()
	again.button_index = MOUSE_BUTTON_LEFT
	again.button_mask = MOUSE_BUTTON_MASK_LEFT
	again.pressed = true
	again.double_click = true
	again.position = pos
	again.global_position = pos
	root.push_input(again, true)
	mouse(pos, false)
	await settle()
	var field: LineEdit = section.find_child("PointHeight", true, false)
	check("ダブルクリックした点に高さの入力欄を表示", is_instance_valid(field) and field.is_visible_in_tree(), true)
	return field


# 決定と取り消しで変わる全マスと、元に戻す記録の数を照合する。
func test_point_entry() -> void:
	await click(button_with("なぞる").get_global_rect().get_center())
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	var field := await double_click_point(32, 16)
	if not is_instance_valid(field) or not field.is_visible_in_tree(): return
	check("数字を打つ前は元の高さ16", int(field.text), 16)
	await key(KEY_A, false, true)
	await key(KEY_4, false, false, 52)
	await key(KEY_7, false, false, 55)
	await key(KEY_ENTER)
	var expected := before.duplicate()
	expected[ed.map.idx(Vector2i(32, ROW))] = 47
	check("目盛りを越えた47を指定した点だけに入力", ed.map.heights == expected, true)
	check("数値確定は一件", ed.history.undo_count(), history + 1)
	ed.undo()
	check("一回で数値入力前の全マスに戻る", [ed.map.heights == before, ed.history.undo_count()], [true, history])
	field = await double_click_point(32, 16)
	if not is_instance_valid(field) or not field.is_visible_in_tree(): return
	await key(KEY_A, false, true)
	await key(KEY_2, false, false, 50)
	await key(KEY_8, false, false, 56)
	await key(KEY_ESCAPE)
	check("Escで数値欄が閉じる", field.is_visible_in_tree(), false)
	check("Escでは地図にも履歴にも変化がない", [ed.map.heights == before, ed.history.undo_count()], [true, history])
