# TASK-048。実際の地図でスポイトを使い、道具を押している間だけ表示されるものさしを調べる。
extends "res://tests/editor_section_line.gd"

const SAMPLE := Vector2i(7, 7)
const SECOND := Vector2i(8, 7)
const FROM := Vector2i(10, 5)
const TO := Vector2i(13, 9)


# 採る対象と、期待値を手計算できる3対4の経路を準備する。
func _initialize() -> void:
	view = "採取と計測"
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await settle()
	var original := root.get_mouse_position()
	ed._open_dict(ed.BattleMap.blank_dict(24, 18))
	ed.set_view_mode("top")
	ed.camera.position = ed.to_screen(11.5, 8.5, 4)
	ed.camera.force_update_scroll()
	ed.begin_edit()
	ed.set_cell(SAMPLE, "sand", 14, -1)
	ed.set_cell(SECOND, "meadow", 19, -1)
	check("高さ9の石壁を採取するマスに置いた", ed.place_object("wall_stone", SAMPLE, 9), true)
	for j in 5:
		for x in range(10, 14):
			ed.set_cell(Vector2i(x, 5 + j), "", [8, 10, 20, 12, 13][j], -1)
	ed.set_cell(Vector2i(11, 12), "", 10, -1)
	ed.set_cell(Vector2i(12, 12), "", 9, -1)
	ed.end_edit()
	ed.flush()
	await settle()
	await test_pick()
	check("ものさしを取得できる", ed.has_method("measurement"), true)
	if ed.has_method("measurement"):
		await test_measure()
	root.warp_mouse(original)
	ed.queue_free()
	await settle()
	check("編集画面を解放", is_instance_valid(ed), false)
	print("スポイトとものさしの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 真上でも斜めでも、地面の見えているマスの中央にマウスを置く。
func map_point(c: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed._g(c.x + 0.5, c.y + 0.5)


# 元に戻すだけでなく、やり直す履歴と地図全体も照合する。
func baseline() -> Array:
	return [ed.map.to_dict().duplicate(true), ed.history.undo_count(), ed.history.redo_count(), ed.dirty]


# Altの付いた左クリックと、以前と同じ右クリックをウィンドウに送る。
func pick_at(c: Vector2i, alt: bool) -> void:
	var pos := map_point(c)
	await point(pos)
	check("地図の採取位置 %s" % c, ed._hover, c)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.global_position = pos
		event.button_index = MOUSE_BUTTON_LEFT if alt else MOUSE_BUTTON_RIGHT
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if alt else MOUSE_BUTTON_MASK_RIGHT) if down else 0
		event.alt_pressed = alt
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 各設定を採取前とは違う値にして、正しいマスから値が入ったことを確認する。
func test_pick() -> void:
	var previous := baseline()
	await key(KEY_T)
	var terrain = ed.tools[ed.tool_i]
	await pick_at(SAMPLE, true)
	check("Altで石壁が乗った砂浜を拾う", terrain.current, "sand")
	check("地形スポイトで地図と履歴を維持", baseline() == previous, true)
	await pick_at(SECOND, false)
	check("右クリックは従来どおり地形を拾う", terrain.current, "meadow")
	await key(KEY_H)
	var height = ed.tools[ed.tool_i]
	await pick_at(SAMPLE, true)
	check("高さの両欄に足場の下の地面14が入る", [height._flat_h, height.end_h], [14, 14])
	check("高さスポイトで地図と履歴を維持", baseline() == previous, true)
	height.mode = height.MODE_RAMP
	await pick_at(SECOND, false)
	check("坂の右クリックは終わりの高さだけを拾う", [height._flat_h, height.end_h], [14, 19])
	await key(KEY_J)
	var shape = ed.tools[ed.tool_i]
	await pick_at(SAMPLE, true)
	check("形の下の高さに地面14を採って使用する", [shape.base_from_click, shape.base_h], [false, 14])
	check("形のスポイトで地図と履歴を維持", baseline() == previous, true)
	# 高さモードの O はスポイト。物を置く道具へは移動先の Alt+O を使う。
	await legacy_key(KEY_O)
	var object_tool = ed.tools[ed.tool_i]
	object_tool.dir = 2
	object_tool.height = 18
	await pick_at(SAMPLE, true)
	check("物の種類だけを石壁にする", [object_tool.current, object_tool.height, object_tool.dir], ["wall_stone", 18, 2])
	check("物のスポイトで地図と履歴を維持", baseline() == previous, true)
	await pick_at(SECOND, true)
	check("物の無い場所のAltクリックで物を置かない", baseline() == previous, true)
	await pick_at(SAMPLE, false)
	check("物の右クリックは従来どおり高さと向きも拾う", [object_tool.current, object_tool.height, object_tool.dir], ["wall_stone", 9, 0])
	await key(KEY_C)
	await pick_at(SAMPLE, true)
	check("選択道具のAltクリックでは範囲も地図も変えない", [ed.selection_tool().rect.has_area(), baseline() == previous], [false, true])


# 地形と高さの道具箱では、従来の道具には Alt を添えて切り替える。
func legacy_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.alt_pressed = true
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 地形の U はファジー選択。従来の一時ものさしは Alt+U の押下と解放を別々に送る。
func hold_ruler(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_U
	event.physical_keycode = KEY_U
	event.alt_pressed = true
	event.pressed = down
	root.push_input(event, true)
	await settle()


# 地図で一本の直線を引き、方角・距離・途中の崖を含めた最大差を照合する。
func measure(a: Vector2i, b: Vector2i, distance: float, difference: int, step: int, can_climb: bool, release_key_first: bool) -> void:
	var from_px := map_point(a)
	var to_px := map_point(b)
	await point(from_px)
	var original: Image
	if a == FROM and b == TO:
		await RenderingServer.frame_post_draw
		original = root.get_texture().get_image()
	await hold_ruler(true)
	mouse(from_px, true)
	await point(to_px, true)
	var reading: Dictionary = ed.measurement()
	if original != null:
		await RenderingServer.frame_post_draw
		var overlay: Image = root.get_texture().get_image()
		for fraction in [0.35, 0.65]:
			var mid := Vector2i(from_px.lerp(to_px, fraction) * Vector2(original.get_size()) / root.get_visible_rect().size)
			var changed := false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var pixel_at := mid + Vector2i(dx, dy)
					changed = changed or original.get_pixelv(pixel_at) != overlay.get_pixelv(pixel_at)
			check("始終点を結ぶ地図上の線が途中にも見える %.2f" % fraction, changed, true)
	check("計測中の始終点 %s→%s" % [a, b], [reading.get("start"), reading.get("end")], [a, b])
	check("マス中心間の距離", is_equal_approx(float(reading.get("distance", -1)), distance), true)
	check("終点の高さ引く始点の高さ", reading.get("height_delta"), difference)
	check("途中を含む絶対段差の最大", reading.get("max_step"), step)
	check("最大段差から登れるか判定", reading.get("climbable"), can_climb)
	var text: String = reading.get("text", "")
	check("地図に出す文字に距離・単位・高さの差がある", text.contains("距離") and text.contains("マス") and text.contains("高さの差"), true)
	check("地図に出す登坂の可否", text.contains("登れる" if can_climb else "登れない"), true)
	if release_key_first:
		await hold_ruler(false)
		check("マウスを押したままUを離して表示を消す", ed.measurement(), {})
		mouse(to_px, false)
	else:
		mouse(to_px, false)
		await settle()
		check("Uを押したまま左ボタンを離して表示を消す", ed.measurement(), {})
		await hold_ruler(false)
	await settle()


# 地形を塗る道具を選んだまま、実測しても地形や履歴が変わらないことを確かめる。
func test_measure() -> void:
	await key(KEY_T)
	ed._set_brush(0)
	var before := baseline()
	check("計測を始める前は表示なし", ed.measurement(), {})
	await measure(FROM, TO, 5.0, 5, 10, false, true)
	await measure(TO, FROM, 5.0, -5, 10, false, false)
	await measure(Vector2i(10, 12), Vector2i(12, 12), 2.0, 5, 6, true, false)
	await measure(SAMPLE, SECOND, 1.0, -4, 4, true, true)
	await measure(Vector2i(10, 12), Vector2i(10, 12), 0.0, 0, 0, true, false)
	check("ものさしはどの方向でも地図と履歴を維持", baseline() == before, true)
	await legacy_key(KEY_M)
	check("Alt+Mで従来のマップギミックを選ぶ", ed.tools[ed.tool_i].key, KEY_M)
