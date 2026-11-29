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
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920, 1080)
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
		var old_pixel: Vector2 = ed.view.world(c.x + 0.5, c.y + 0.5, z)
		check("斜めの逆変換 %s" % c, ed.to_map(old_pixel), ed.view.screen_to_map(old_pixel))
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
	await test_castle_captions()
	await test_rendered_map(top_script)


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
	map.heights[0] = 4
	map.heights[1] = 8
	map.heights[map.width] = 6
	check("角の外側を自身の高さで補う（切り詰めのない値）", is_equal_approx(top_script.shade(map, Vector2i.ZERO), 1.15), true)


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
		button_at(root.get_mouse_position(), true)
		button_at(root.get_mouse_position(), false)
		await settle()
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
	var protected_cells: Array[Vector2i] = [Vector2i(11, 8)]
	ed.mask_set(protected_cells, true)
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
		button_at(pixel, down)
	await settle()


func button_at(pixel: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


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


# 描画された結果をマス座標で読む。期待位置には試験対象の to_screen を使わない。
func actual_frame() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func sample(image: Image, cell_position: Vector2) -> Color:
	var pixel: Vector2 = ed.get_canvas_transform() * (16.0 * cell_position)
	return image.get_pixelv(Vector2i(pixel.floor()))


func close_color(actual: Color, expected: Color) -> bool:
	# 8ビット画像への丸めを許容する。
	return maxf(absf(actual.r-expected.r), maxf(absf(actual.g-expected.g), absf(actual.b-expected.b))) <= 2.0/255.0


func test_rendered_map(top_script) -> void:
	# 小さな絵の違いをカメラ中心付近で比較するため、平地に実物を置く。
	var terrain: Dictionary = ed.BattleMap.blank_dict(96, 64)
	terrain.objects = [{"id":"house_long", "x":28, "y":20}, {"id":"wall_stone", "x":32, "y":20}]
	ed._open_dict(terrain)
	ed.set_view_mode("top")
	ed.set_mode("assets")
	ed.camera.position = Vector2(30, 20) * 16
	ed.camera.force_update_scroll()
	ed.display.flags = 0
	ed.view.set_grid(false)
	var base := await actual_frame()
	check("実際の描画面は1920×1080", base.get_size(), Vector2i(1920, 1080))
	# 幅960・高さ540のワールド範囲を16で割り、端の部分マスも含める。
	check("カメラの四隅で描画範囲を切る", top_script.visible_cells(ed), Rect2i(0, 3, 60, 34))
	var grass := Color(str(ed.data.terrains.grass.color))
	check("平らな草地を指定色で描く", close_color(sample(base, Vector2(30.5, 20.5)), grass), true)
	check("城壁の足場は草地より15％明るい", close_color(sample(base, Vector2(32.5, 20.5)), grass.lightened(0.15)), true)
	check("二マスの物の左の外周が灰色", close_color(sample(base, Vector2(28, 20.5)), Color(0.85,0.85,0.85)), true)
	check("二マスの物の内側には外周を描かない", close_color(sample(base, Vector2(29, 20.5)), grass), true)
	var grid: Button
	for button: Button in ed.find_children("*", "Button", true, false):
		if button.text == "マス目" and button.is_visible_in_tree():
			grid = button
			break
	check("上の帯のマス目ボタンを取得", grid != null, true)
	if grid != null:
		await click(grid)
		var lined := await actual_frame()
		check("マス目を入れると境界だけが25％暗くなる", close_color(sample(lined, Vector2(30, 22.5)), grass.darkened(0.25)), true)
		check("境界の内側は草地の色を保つ", close_color(sample(lined, Vector2(30.5, 22.5)), grass), true)
		await click(grid)
		var clean := await actual_frame()
		check("マス目ボタンを戻すと境界も草地色", close_color(sample(clean, Vector2(30, 22.5)), grass), true)
	await test_tool_keys()
	await test_marker_pixels(base)
	await test_overlay_pixels()


func test_tool_keys() -> void:
	for item in [[KEY_T,"地形を塗る"], [KEY_H,"高さ"], [KEY_E,"岸の形"], [KEY_V,"守り"],
			[KEY_O,"物を置く"], [KEY_K,"砦を作る"], [KEY_C,"範囲を選ぶ"], [KEY_P,"地点"],
			[KEY_R,"区域"], [KEY_Z,"効果範囲"], [KEY_B,"配置区域"], [KEY_M,"マップギミック"], [KEY_L,"素材"]]:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.alt_pressed = item[0] in [KEY_E, KEY_O]  # 高さ・地形では Alt を添えて旧来の岸・物の道具へ。
			key.keycode = item[0]
			key.physical_keycode = item[0]
			key.pressed = down
			root.push_input(key, true)
		await settle()
		check("真上でキーから道具を使用：" + item[1], [ed.view_mode, ed.tools[ed.tool_i].title], ["top", item[1]])


func test_marker_pixels(base: Image) -> void:
	var saved_mouse := root.get_mouse_position()
	var sites := {"地点": Vector2i(22, 19), "区域": Vector2i(26, 24), "効果範囲": Vector2i(31, 24), "配置区域": Vector2i(36, 24)}
	for tool_name: String in sites:
		await choose(tool_name)
		var c: Vector2i = sites[tool_name]
		await point_at_cell(c)
		button_at(root.get_mouse_position(), true)
		button_at(root.get_mouse_position(), false)
		await settle()
	await choose("素材")
	var marked := await actual_frame()
	for tool_name: String in sites:
		var cell_center := Vector2(sites[tool_name]) + Vector2(0.5, 0.5)
		check("真上の指定マスに印を描く：" + tool_name, sample(marked, cell_center) != sample(base, cell_center), true)
	await choose("地形を塗る")
	ed._set_brush(0)
	var brush_cell := Vector2i(24, 17)
	await point_at_cell(brush_cell)
	var preview := await actual_frame()
	check("ブラシの下見は指定したマスの内側", sample(preview, Vector2(24.5,17.5)) != sample(base, Vector2(24.5,17.5)), true)
	check("半径ゼロの下見は隣のマスに出ない", sample(preview, Vector2(25.5,17.5)), sample(base, Vector2(25.5,17.5)))
	root.warp_mouse(saved_mouse)


func test_overlay_pixels() -> void:
	# 各項目を一つずつ有効にし、実際に重ねた画素を同じ地形の消灯時と比較。
	ed.set_mode("assets")
	ed.set_cell(Vector2i(28, 17), "", 30, -1)
	ed.set_cell(Vector2i(32, 17), "water", -1, -1)
	var protected_cells: Array[Vector2i] = [Vector2i(34, 17)]
	ed.mask_set(protected_cells, true)
	ed.flush()
	ed.display.flags = 0
	var off := await actual_frame()
	var display_menu: MenuButton
	for menu: MenuButton in ed.find_children("*", "MenuButton", true, false):
		if menu.text == "表示" and menu.is_visible_in_tree():
			display_menu = menu
			break
	check("上の帯の表示メニューを取得", display_menu != null, true)
	if display_menu == null:
		return
	var popup := display_menu.get_popup()
	for item in [["高さの色分け", Vector2(28.5,17.5)], ["通れない所", Vector2(32.5,17.5)],
			["崖", Vector2(28,17.5)], ["守った所", Vector2(34.5,17.5)], ["等高線", Vector2(28,17.5)]]:
		await click(display_menu)
		check(item[0] + "の表示メニューを開く", popup.visible, true)
		var index := -1
		for i in popup.item_count:
			if popup.get_item_text(i) == item[0]:
				index = i
				break
		check(item[0] + "のメニュー項目がある", index >= 0, true)
		if index < 0:
			popup.hide()
			continue
		popup.index_pressed.emit(index)
		popup.hide()
		# 描画時間に上限のあるキャッシュが採色位置まで作られるのを待つ。
		for frame in 60:
			await RenderingServer.frame_post_draw
			var cached := false
			for area: Rect2i in ed.display.cache:
				if area.has_point(Vector2i(Vector2(item[1]).floor())):
					cached = true
					break
			if cached and ed.display.last_flags == ed.display.flags:
				break
		var on := await actual_frame()
		check("指定マスに重ねて描画：" + item[0], sample(on, item[1]) != sample(off, item[1]), true)
		popup.index_pressed.emit(index)
		await actual_frame()


# 城壁の右側を採る。ここには城壁の配置枠が入らず、城の区域の名前だけが残る。
func test_castle_captions() -> void:
	ed.set_mode("assets")
	ed.camera.position = Vector2(43, 15) * 16
	ed.camera.force_update_scroll()
	var area: Rect2i = ed.map.areas["城の中"]
	var west_index := -1
	for i in ed.map.deploy.size():
		if ed.map.deploy[i].name == "西の城壁の上（弓兵）":
			west_index = i
			break
	check("城の区域と西の城壁が横に１マス離れている", west_index >= 0 and ed.map.deploy[west_index].rect.position == area.position - Vector2i.RIGHT, true)
	if west_index < 0:
		return
	var both := await actual_frame()
	var west: Dictionary = ed.map.deploy.pop_at(west_index)
	var area_only := await actual_frame()
	var transform: Transform2D = ed.get_canvas_transform()
	var corner := Vector2(area.position) * 16
	var original := Rect2i(transform * Rect2(corner + Vector2(8, 1), Vector2(55, 17)))
	check("城壁の名前が城の区域名の文字に重ならない", both.get_region(original).get_data() == area_only.get_region(original).get_data(), true)
	var vicinity := Rect2i(transform * Rect2(corner + Vector2(8, -28), Vector2(30, 76)))
	check("城壁の配置名も近くに描かれる", both.get_region(vicinity).get_data() != area_only.get_region(vicinity).get_data(), true)
	ed.map.areas.erase("城の中")
	var no_labels := await actual_frame()
	check("城の区域名は従来の地図位置に描かれる", area_only.get_region(original).get_data() != no_labels.get_region(original).get_data(), true)
	ed.map.areas["城の中"] = area
	ed.map.deploy.insert(west_index, west)
