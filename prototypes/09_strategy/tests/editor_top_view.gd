# TASK-037。谷の地図で実際の視点・入力・描画を確かめる。
extends SceneTree

var ed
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


func _initialize() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	check("視点を切り替える関数がある", ed.has_method("set_view_mode"), true)
	if ed.has_method("set_view_mode"):
		await run_tests()
	ed.queue_free()
	await settle()
	check("終了前にエディターと描画部品を解放", not is_instance_valid(ed), true)
	print("真上の画面の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func center_cell() -> Vector2i:
	return Vector2i(ed.to_map(ed.camera.position).floor())


func run_tests() -> void:
	# 1～4：谷の地図の四隅・中央と標高の違う地点を使う。
	var top_script = load("res://scripts/editor/top_view.gd")
	var top: Node2D
	for child in ed.find_children("*", "Node2D", true, false):
		if child.get_script() == top_script:
			top = child
			break
	check("真上の描画を担う部品がある", is_instance_valid(top), true)
	if top == null:
		return
	check("起動時は斜め", ed.view_mode, "iso")
	var original_position: Vector2 = ed.camera.position
	ed.set_view_mode("x")
	check("未知の視点は状態を変えない", [ed.view_mode, ed.camera.position, ed.view.visible, top.visible],
			["iso", original_position, true, false])
	var w: int = ed.map.width
	var h: int = ed.map.height
	var samples := [Vector2i.ZERO, Vector2i(w-1, 0), Vector2i(0, h-1), Vector2i(w-1, h-1),
			Vector2i(w/2, h/2), Vector2i(30, 30)]
	var heights := {}
	for c: Vector2i in samples:
		var z: int = ed.map.h_at(c)
		heights[z] = true
		check("斜めの投影 %s" % c, ed.to_screen(c.x, c.y, z), ed.view.world(c.x, c.y, z))
		check("斜めの四隅 %s" % c, ed.corners(c), ed.view.renderer.corners_of(c))
	check("試したマスに異なる標高を含む", heights.size() >= 2, true)

	# 中央以外の地点を基準に、地図の初期位置へのリセットを検出する。
	ed.camera.position = ed.view.world(30.5, 30.5, ed.view.renderer.ground_at(30.5, 30.5))
	var before := center_cell()
	ed.set_view_mode("top")
	check("真上の地図だけを表示", [ed.view_mode, ed.view.is_visible_in_tree(), top.is_visible_in_tree()], ["top", false, true])
	check("真上の投影では高さを使わない", ed.to_screen(3, 4, 99), Vector2(48, 64))
	check("真上の逆変換", ed.to_map(Vector2(48, 64)), Vector2(3, 4))
	check("真上のマスの四隅は平ら", ed.corners(Vector2i(3, 4)), PackedFloat32Array([0, 0, 0, 0]))
	check("斜めから真上へ中央のマスを保持", center_cell(), before)
	ed.camera.position = Vector2(17.5, 12.5) * 16
	before = center_cell()
	ed.set_view_mode("iso")
	check("真上から斜めへ中央のマスを保持", center_cell(), before)
	check("斜めに戻ると斜めの地図だけを表示", [ed.view.is_visible_in_tree(), top.is_visible_in_tree()], [true, false])
	test_color(top_script)
	await test_mouse()
	await test_overlays()
	await test_toggles()
	await test_replacement(top)


func test_color(top_script) -> void:
	# 5～6：独立した草地の実地図で、隣接マスの差を手で決める。
	var map = ed.BattleMap.new()
	map.setup(ed.BattleMap.blank_dict(5, 5), ed.data.terrains, ed.data.rules, ed.data.objects)
	var c := Vector2i(2, 2)
	check("平らな面の陰影", is_equal_approx(top_script.shade(map, c), 1.0), true)
	var grass := Color(str(ed.data.terrains.grass.color))
	var flat: Color = top_script.cell_color(map, ed.data.terrains, c)
	check("平地の草の色と不透明度", flat.is_equal_approx(Color(grass, 1)), true)
	map.heights[map.idx(c + Vector2i.RIGHT)] = 24
	check("高さの差が＋20の上限", is_equal_approx(top_script.shade(map, c), 1.4), true)
	map.heights[map.idx(c + Vector2i.RIGHT)] = 4
	map.heights[map.idx(c + Vector2i.UP)] = 16
	check("高さの差が－12の斜面", is_equal_approx(top_script.shade(map, c), 0.7), true)
	map.heights[map.idx(c + Vector2i.UP)] = 24
	check("高さの差が－20の下限", is_equal_approx(top_script.shade(map, c), 0.6), true)
	map.heights[map.idx(c + Vector2i.UP)] = 4
	map.heights[map.idx(c + Vector2i.RIGHT)] = 7
	map.heights[map.idx(c + Vector2i.DOWN)] = 9
	var sloped: Color = top_script.cell_color(map, ed.data.terrains, c)
	var expected := Color(minf(grass.r*1.2, 1), minf(grass.g*1.2, 1), minf(grass.b*1.2, 1), 1)
	check("両軸の差の合計が８のとき草の各色を1.2倍", sloped.is_equal_approx(expected), true)
	var bright: Color = top_script.cell_color(map, {"grass": {"color": "#ffffcc"}}, c)
	check("明るい色は１で切り詰める", bright.is_equal_approx(Color(1, 1, 0.96, 1)), true)
	map.heights[0] = 12
	# (0,0) の左と上は自身の12、右と下は4。合計－16で0.6。
	check("地図の端では外側に自分の高さを使う", is_equal_approx(top_script.shade(map, Vector2i.ZERO), 0.6), true)


func choose(title: String) -> void:
	for i in ed.tools.size():
		if ed.tools[i].title == title:
			ed._select_tool(i)
			await settle()
			return
	check("道具がある：" + title, false, true)


func point_at_cell(c: Vector2i) -> void:
	var world: Vector2 = ed.to_screen(c.x + 0.5, c.y + 0.5, 0)
	var pixel: Vector2 = ed.get_canvas_transform() * world
	root.warp_mouse(pixel)
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion, true)
	await settle()


func test_mouse() -> void:
	# 7～8：ワールド座標をビューポート座標に変換してマウスを移動する。
	var saved_mouse := root.get_mouse_position()
	ed.set_view_mode("top")
	ed.camera.position = ed.to_screen(11.5, 8.5, 0)
	ed.camera.force_update_scroll()
	await choose("高さ")
	ed._set_brush(0)
	var cell := Vector2i(10, 7)
	var initial: int = ed.map.h_at(cell)
	var adjacent: int = ed.map.h_at(cell + Vector2i.RIGHT)
	await point_at_cell(cell)
	check("高さの道具でマウスの下は (10,7)", ed._hover, cell)
	if ed._hover == cell:
		ed._begin_stroke()
		ed._end_stroke()
	check("真上から (10,7) の高さを上げた", ed.map.h_at(cell) > initial, true)
	check("半径ゼロのとなりは変わらない", ed.map.h_at(cell + Vector2i.RIGHT), adjacent)
	for pair in [["守り", Vector2i(12, 8)], ["地点", Vector2i(9, 6)], ["配置区域", Vector2i(13, 9)]]:
		await choose(pair[0])
		await point_at_cell(pair[1])
		check(pair[0] + "の道具を選択", ed.tools[ed.tool_i].title, pair[0])
		check(pair[0] + "のマウスの下のマス", ed._hover, pair[1])
	root.warp_mouse(saved_mouse)


func test_overlays() -> void:
	# 9：谷の一部に崖・太い線・細い線・守りのすべてが出るようにする。
	var area := Rect2i(8, 6, 8, 6)
	ed.set_cell(Vector2i(12, 8), "", 40, -1)
	ed.set_cell(Vector2i(13, 8), "", 14, -1)
	ed.mask[ed.map.idx(Vector2i(11, 8))] = 1
	ed.flush()
	var d = ed.display
	d.flags = 4 | d.FLAG_MASK | d.FLAG_CONTOUR
	var iso_lines := []
	var iso_points := PackedVector2Array()
	for mode in ["iso", "top"]:
		ed.set_view_mode(mode)
		await settle()
		# 実際の描画が一巡した後で、同じ地図範囲の描画データを比較する。
		await RenderingServer.frame_post_draw
		d._build(ed, area)
		var counts := [d.lines.size(), d.clines.size(), d.cmajor.size()]
		check(mode + "で崖と細・太の等高線がある", counts.min() > 0, true)
		check(mode + "で守りの面がある", d.mesh != null and d.mesh.get_surface_count() > 0, true)
		if mode == "iso":
			iso_lines = counts
			iso_points = d.clines.duplicate()
		else:
			check("同じ範囲の崖・細い等高線・太い等高線の本数", counts, iso_lines)
			check("真上へ投影すると線の位置が変わる", d.clines != iso_points, true)


func click(control: Control) -> void:
	var pixel := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pixel
		event.global_position = pixel
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await settle()


func test_toggles() -> void:
	# 10：実際の上の帯のボタンにクリックを送り、キーもビューポートに送る。
	ed.set_view_mode("iso")
	await settle()
	var toggle: Button
	for button: Button in ed.find_children("*", "Button", true, false):
		if button.text == "真上" and button.is_visible_in_tree():
			toggle = button
			break
	check("上の帯に真上のトグルボタンがある", toggle != null and toggle.toggle_mode, true)
	if toggle != null:
		var tabs: TabBar = ed.find_child("ModeTabs", true, false)
		check("真上のボタンはモードのタブより上", toggle.get_global_rect().end.y <= tabs.get_global_rect().position.y, true)
		await click(toggle)
		check("クリックすると真上", [ed.view_mode, toggle.button_pressed], ["top", true])
		await click(toggle)
		check("もう一度クリックすると斜め", [ed.view_mode, toggle.button_pressed], ["iso", false])
	for expected in ["top", "iso"]:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_F2
			key.physical_keycode = KEY_F2
			key.pressed = down
			root.push_input(key, true)
		await settle()
		check("Ｆ２で視点を切り替える：" + expected, ed.view_mode, expected)


func test_replacement(top: Node2D) -> void:
	# 11～13：城の地図に入れ替え、各モードで描画を待つ。最後は木ごと解放。
	ed.set_view_mode("top")
	var old_map = ed.map
	var castle = ed.DataLoader.load_json("res://data/maps/castle.json")
	ed.replace_map(castle, false)
	await settle()
	check("別の地図に入れ替えた", ed.map != old_map and ed.map.name == castle.name, true)
	check("地図を入れ替えても真上を表示", [ed.view_mode, top.is_visible_in_tree(), ed.view.visible], ["top", true, false])
	for id in ["terrain", "height", "object", "region", "gimmick", "assets"]:
		ed.set_mode(id)
		await settle()
		await RenderingServer.frame_post_draw
		check("真上で作業モードを表示：" + id, [ed.mode, ed.view_mode, top.is_visible_in_tree()], [id, "top", true])
