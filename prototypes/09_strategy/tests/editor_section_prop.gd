# TASK-044。断面の重みを数表と照合し、窓で入力して地図全体と一筆の履歴を検査する。
extends SceneTree

const SectionMath := preload("res://scripts/editor/section_math.gd")
const W := 23
const H := 15
const ROW := 7
const MID := 11
const BASE := 16

var ed
var section
var height_tool
var good := 0
var bad := 0


func check(label: String, actual, expected) -> void:
	if actual == expected:
		good += 1
		print("OK ", label)
	else:
		bad += 1
		print("NG ", label, "　結果=", actual, "　期待=", expected)


func near_values(label: String, actual: PackedFloat32Array, expected: Array) -> void:
	var matches := actual.size() == expected.size()
	if matches:
		for i in expected.size():
			if absf(actual[i] - float(expected[i])) > 0.0001:
				matches = false
				break
	if matches:
		check(label, true, true)
	else:
		check(label, Array(actual), expected)


func settle() -> void:
	for i in 3:
		await process_frame


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920, 1080)
	var old_mouse := root.get_mouse_position()
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	root.add_child(ed)
	await settle()
	ed.new_tab(W, H)
	ed.set_mode("height")
	section = ed.find_child("SectionView", true, false)
	height_tool = ed.tools[ed.tool_i]
	await settle()
	test_math()
	test_band()
	if section != null and "grip" in section:
		await test_input()
	else:
		check("高さモードの断面に三つのつかみ方がある", false, true)
	root.warp_mouse(old_mouse)
	ed.queue_free()
	await settle()
	check("終了前に断面と地図を解放", is_instance_valid(section) or is_instance_valid(ed), false)
	print("断面の比例編集の試験：成功 %d、失敗 %d" % [good, bad])
	quit(0 if bad == 0 else 1)


func test_math() -> void:
	near_values("平ら・半径二は中心と両隣二マスが同量", SectionMath.pull(9, 4, 12, 2, "flat"), [0, 0, 12, 12, 12, 12, 12, 0, 0])
	near_values("なめらか・半径三は左右対称に減衰", SectionMath.pull(9, 4, 8, 3, "smooth"), [0, 1.171573, 4, 6.828427, 8, 6.828427, 4, 1.171573, 0])
	near_values("左端のとがり・下降は右側だけに届く", SectionMath.pull(4, 0, -9, 2, "sharp"), [-9, -4, -1, 0])
	near_values("右端の丸は半円の重み", SectionMath.pull(4, 3, 10, 1, "sphere"), [0, 0, 8.660254, 10])
	near_values("半径零は中心一マス", SectionMath.pull(3, 1, 7, 0, "smooth"), [0, 7, 0])
	near_values("範囲の半径零は両端を含み外側は零", SectionMath.move_range(8, 2, 4, -8, 0, "smooth"), [0, 0, -8, -8, -8, 0, 0, 0])
	near_values("範囲の半径三は外側三マスにだけ滑らかにつなぐ", SectionMath.move_range(12, 4, 7, -8, 3, "smooth"), [0, -1.171573, -4, -6.828427, -8, -8, -8, -8, -6.828427, -4, -1.171573, 0])


# 内部の並べ方に依存せず、各対象が一つの元マスにだけ帰属することも調べる。
func band_owners(label: String, sources: Array[Vector2i], width: int) -> Dictionary:
	var grouped: Dictionary = SectionMath.band(sources, width, "smooth", ed.map)
	var result := {}
	var unique := true
	var valid := true
	for source in grouped:
		for pair in grouped[source]:
			var target: Vector2i = pair[0]
			unique = unique and not result.has(target)
			valid = valid and sources.has(source) and ed.map.in_bounds(target)
			result[target] = [source, snappedf(pair[1], 0.001)]
	check(label + "の各マスを一回だけ採る", unique, true)
	check(label + "の元マスと地図内の座標が正しい", valid, true)
	return result


func test_band() -> void:
	var row: Array[Vector2i] = [Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1)]
	var got := band_owners("横断面・幅二", row, 2)
	var want := {}
	for x in [3, 4, 5]:
		for pair in [[0, 0.75], [1, 1.0], [2, 0.75], [3, 0.25]]:
			want[Vector2i(x, pair[0])] = [Vector2i(x, 1), pair[1]]
	check("地図上端ではみ出した一列を除き、上下の正確な距離と重み", got, want)
	var thin := band_owners("横断面・幅零", row, 0)
	want.clear()
	for c in row:
		want[c] = [c, 1.0]
	check("幅零は断面そのものだけ", thin, want)
	var column: Array[Vector2i] = [Vector2i(7, 3), Vector2i(7, 4), Vector2i(7, 5)]
	var diagonal: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 6)]
	var steep: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 5), Vector2i(5, 6), Vector2i(5, 7)]
	for example in [[column, Vector2i.RIGHT, "縦"], [diagonal, Vector2i.DOWN, "四十五度"], [steep, Vector2i.RIGHT, "縦に近い斜め"]]:
		var path: Array[Vector2i] = example[0]
		var axis: Vector2i = example[1]
		want.clear()
		for c in path:
			want[c] = [c, 1.0]
			want[c + axis] = [c, 0.5]
			want[c - axis] = [c, 0.5]
		check(example[2] + "の両側の幅一は直角に近い格子方向", band_owners(example[2], path, 1), want)
	var bent: Array[Vector2i] = [Vector2i(5, 5), Vector2i(5, 6), Vector2i(6, 6), Vector2i(7, 6)]
	got = band_owners("折れた線の重複", bent, 2)
	check("重なる中央の二マスは各自の重み一", [got.get(Vector2i(5, 5)), got.get(Vector2i(5, 6))], [[Vector2i(5, 5), 1.0], [Vector2i(5, 6), 1.0]])
	check("重なる帯の外側では近いほうの重みを採る", [got.get(Vector2i(5, 4)), got.get(Vector2i(5, 7))], [[Vector2i(5, 5), 0.75], [Vector2i(5, 6), 0.75]])


func motion(pixel: Vector2, held: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pixel
	event.global_position = pixel
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func button(pixel: Vector2, index: MouseButton, down: bool, shift := false, held := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = index
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held or (down and index == MOUSE_BUTTON_LEFT) else 0
	event.shift_pressed = shift
	event.pressed = down
	root.push_input(event, true)


func move_pointer(pixel: Vector2) -> void:
	root.warp_mouse(pixel)
	motion(pixel, false)
	await settle()


func choose(title: String) -> void:
	for b: Button in section.find_children("*", "Button", true, false):
		if b.text == title and b.is_visible_in_tree():
			var pos := b.get_global_rect().get_center()
			await move_pointer(pos)
			button(pos, MOUSE_BUTTON_LEFT, true)
			button(pos, MOUSE_BUTTON_LEFT, false)
			await settle()
			return
	check("断面の帯に「" + title + "」を表示", false, true)


func plot(k: int, h: int) -> Vector2:
	return section.get_global_transform_with_canvas() * section.point_of(k, h)


func press_at(k: int, h: int) -> void:
	var pos := plot(k, h)
	await move_pointer(pos)
	button(pos, MOUSE_BUTTON_LEFT, true)


func drag_at(k: int, h: int) -> void:
	motion(plot(k, h), true)


func release_at(k: int, h: int) -> void:
	button(plot(k, h), MOUSE_BUTTON_LEFT, false)
	await settle()


func wheel(pixel: Vector2, amount: int, shift := false, held := true) -> void:
	var dir := MOUSE_BUTTON_WHEEL_UP if amount > 0 else MOUSE_BUTTON_WHEEL_DOWN
	for i in absi(amount):
		button(pixel, dir, true, shift, held)
		button(pixel, dir, false, shift, held)


func cell(k: int, y := ROW) -> int:
	return ed.map.h_at(Vector2i(k, y))


func slice_row(y: int, lo: int, hi: int) -> Array:
	var result := []
	for k in range(lo, hi + 1):
		result.append(cell(k, y))
	return result


func undo_check(label: String, before: PackedInt32Array, history: int, title: String) -> void:
	check(label + "の履歴は一筆一件", [ed.history.undo_count(), ed.history.undo_label()], [history + 1, title])
	ed.undo()
	check(label + "を一回で戻すと地図全体と件数が一致", [ed.map.heights == before, ed.history.undo_count()], [true, history])


func test_input() -> void:
	check("最初はなぞる・半径五・幅零", [section.grip, section.radius, section.band_width], ["draw", 5, 0])
	ed.map.heights.fill(BASE)
	ed.map.rebuild_objects()
	ed.set_view_mode("iso")
	section.locked = true
	section.line_mode = "row"
	section._row = ROW
	height_tool.falloff = "smooth"
	height_tool.snap_step = 1
	await choose("引っぱる")
	check("帯の引っぱるボタンを選んだ", section.grip, "pull")
	await test_pull()
	await test_range()
	await test_snap_and_limits()
	await test_draw()
	await test_overlay()



func test_pull() -> void:
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	await press_at(MID, BASE)
	drag_at(MID, 28)
	var profile := [16, 17, 19, 22, 25, 27, 28, 27, 25, 22, 19, 17, 16]
	check("斜め画面で平地を十二だけ上げたときの中心と両側", slice_row(ROW, MID - 6, MID + 6), profile)
	check("幅零では隣の列に届かず、ボタンを離す前は履歴を作らない", [cell(MID, ROW + 1), ed.history.undo_count()], [BASE, history])
	var at := plot(MID, 28)
	wheel(at, 1)
	check("ドラッグ中、マウスを動かさなくても半径六の重みに更新", [section.radius, cell(MID + 5), cell(MID + 6)], [6, 18, 17])
	wheel(at, -1)
	check("半径を戻したら広げた外側も元の高さ", slice_row(ROW, MID - 6, MID + 6), profile)
	wheel(at, 2, true)
	check("幅二の両側に距離と断面方向の重みの積を適用", [section.band_width, cell(MID, ROW - 1), cell(MID, ROW + 2), cell(MID + 2, ROW + 1), cell(MID + 2, ROW - 2)], [2, 25, 19, 23, 18])
	wheel(at, -2, true)
	var expected := before.duplicate()
	for i in profile.size():
		expected[ed.map.idx(Vector2i(MID - 6 + i, ROW))] = profile[i]
	check("幅を零まで戻すと帯の両側は全マス完全に復元", ed.map.heights == expected, true)
	drag_at(MID, 22)
	check("往復のドラッグは直前の地面に加算せず開始時の地面から求める", [cell(MID), cell(MID + 3)], [22, 19])
	drag_at(MID, 28)
	await release_at(MID, 28)
	undo_check("引っぱる", before, history, "断面で動かす")

	# 上限を一段越える入力まで与え、逆方向にも一段越えてゼロで止める。
	await press_at(MID, BASE)
	at = plot(MID, BASE)
	wheel(at, 65)
	wheel(at, 33, true)
	check("ホイールで半径64・幅32が上限", [section.radius, section.band_width], [64, 32])
	wheel(at, -65)
	wheel(at, -33, true)
	check("逆回転で半径と幅の下限は零", [section.radius, section.band_width], [0, 0])
	await release_at(MID, BASE)
	check("動かしていない一筆は地図と履歴を変えない", [ed.map.heights == before, ed.history.undo_count()], [true, history])


func test_range() -> void:
	await choose("選んで動かす")
	check("帯の選んで動かすボタン", section.grip, "range")
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	await press_at(12, BASE)
	drag_at(8, BASE)
	await release_at(8, BASE)
	check("右から左へ範囲を選んだだけでは地形も履歴も変えない", [ed.map.heights == before, ed.history.undo_count()], [true, history])
	await press_at(10, BASE)
	var at := plot(10, BASE)
	wheel(at, 3)
	wheel(at, 1, true)
	drag_at(10, 8)
	check("選択した五マスは一律に八下がり、左右の三マスに滑らかにつながる", slice_row(ROW, 4, 16), [16, 15, 12, 9, 8, 8, 8, 8, 8, 9, 12, 15, 16])
	check("選んで動かすでも両側の帯に同じ変化を弱く広げる", [cell(10, ROW - 1), cell(10, ROW + 1), cell(10, ROW + 2)], [12, 12, 16])
	wheel(plot(10, 8), -3)
	check("選択内はそのままで、半径を零にすると外を完全に戻す", slice_row(ROW, 6, 14), [16, 16, 8, 8, 8, 8, 8, 16, 16])
	await release_at(10, 8)
	undo_check("選んで動かす", before, history, "断面で動かす")


func test_snap_and_limits() -> void:
	await choose("引っぱる")
	section.radius = 2
	section.band_width = 1
	height_tool.snap_step = 6
	height_tool.falloff = "smooth"
	var mask: Array[Vector2i] = [Vector2i(MID - 1, ROW), Vector2i(MID, ROW + 1)]
	ed.mask_set(mask, true)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	await press_at(MID, BASE)
	drag_at(MID, 30)
	await release_at(MID, 30)
	check("刻み六は各マスの重みを掛け四捨五入してから適用", [cell(MID), cell(MID + 1), cell(MID + 2), cell(MID, ROW - 1)], [30, 30, 18, 24])
	check("断面上と帯の中、どちらの守りも元の高さ", [cell(MID - 1), cell(MID, ROW + 1)], [BASE, BASE])
	undo_check("刻みと守りの一筆", before, history, "断面で動かす")
	ed.mask_set(mask, false)
	height_tool.snap_step = 1
	height_tool.falloff = "flat"
	section.radius = 0
	# 断面の外側に上下限に近い高さを用意する。ドラッグ自体は低い目盛りで正確に指定できる。
	ed.map.heights[ed.map.idx(Vector2i(MID, ROW + 1))] = 250
	ed.map.heights[ed.map.idx(Vector2i(MID, ROW - 1))] = 2
	before = ed.map.heights.duplicate()
	await press_at(MID, BASE)
	drag_at(MID, 28)
	check("平らな効き方で加算して255に切り詰める", [cell(MID), cell(MID, ROW + 1), cell(MID, ROW - 1)], [28, 255, 14])
	drag_at(MID, 4)
	check("同じドラッグで元の高さから引き直し、零で止まる", [cell(MID), cell(MID, ROW + 1), cell(MID, ROW - 1)], [4, 238, 0])
	await release_at(MID, 4)
	undo_check("上下限をまたぐ一筆", before, history, "断面で動かす")
	ed.map.heights[ed.map.idx(Vector2i(MID, ROW + 1))] = BASE
	ed.map.heights[ed.map.idx(Vector2i(MID, ROW - 1))] = BASE


func test_draw() -> void:
	ed.set_view_mode("top")
	await choose("なぞる")
	check("真上の画面でなぞるボタンを選ぶ", [ed.view_mode, section.grip], ["top", "draw"])
	height_tool.falloff = "smooth"
	section.band_width = 0
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var history: int = ed.history.undo_count()
	height_tool.snap_step = 6
	check("なぞる前の中心は刻みに乗っていない高さ16", cell(MID), 16)
	await press_at(MID, 16)
	await release_at(MID, 16)
	check("同じ高さ16をなぞっても指定値は刻み六の18になる", cell(MID), 18)
	undo_check("同じ高さをなぞった一筆", before, history, "断面で動かす")
	check("同じ高さをなぞった中心を一回で16に戻す", cell(MID), 16)
	height_tool.snap_step = 1
	await press_at(5, 18)
	drag_at(9, 26)
	check("幅零では従来どおり飛び越えた番号も直線で埋まる", slice_row(ROW, 4, 10), [16, 18, 20, 22, 24, 26, 16])
	var at := plot(9, 26)
	wheel(at, 1, true)
	check("なぞる途中で幅を広げると軌跡全体の両側に弱く届く", [slice_row(ROW - 1, 5, 9), slice_row(ROW + 1, 5, 9)], [[17, 18, 19, 20, 21], [17, 18, 19, 20, 21]])
	wheel(at, -1, true)
	check("なぞる帯を狭くするとすでに通った場所の両側も戻る", [slice_row(ROW - 1, 5, 9), slice_row(ROW + 1, 5, 9)], [[16, 16, 16, 16, 16], [16, 16, 16, 16, 16]])
	wheel(at, 1, true)
	await release_at(9, 26)
	undo_check("真上でなぞった線と両側の帯", before, history, "断面で動かす")


func pixel_color(image: Image, viewport_point: Vector2) -> Color:
	var pos := Vector2i(viewport_point * Vector2(image.get_size()) / root.get_visible_rect().size)
	return image.get_pixelv(pos)


func map_pixel(k: int, y: int) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(k + 0.5, y + 0.5, BASE)


# 地面を上下させず下見だけを比較し、地形の色の変化と混同しない。
func test_overlay() -> void:
	await choose("引っぱる")
	section.radius = 0
	section.band_width = 0
	ed.look_at_cell(Vector2(MID + 0.5, ROW + 0.5))
	ed.camera.force_update_scroll()
	await press_at(MID, BASE)
	await settle()
	await RenderingServer.frame_post_draw
	var small: Image = root.get_texture().get_image()
	var at := plot(MID, BASE)
	wheel(at, 3)
	wheel(at, 2, true)
	await settle()
	await RenderingServer.frame_post_draw
	var wide: Image = root.get_texture().get_image()
	var inside := plot(MID + 1, 22)
	var outside := plot(MID + 5, 22)
	check("窓に広げた半径を地面の上まで薄く表示", pixel_color(wide, inside) != pixel_color(small, inside), true)
	check("窓の半径の外側は同じ背景", pixel_color(wide, outside), pixel_color(small, outside))
	inside = map_pixel(MID + 1, ROW + 1)
	outside = map_pixel(MID + 1, ROW + 4)
	check("真上の地図で断面の隣の列にも帯を表示", pixel_color(wide, inside) != pixel_color(small, inside), true)
	check("真上の地図で幅の外には帯を出さない", pixel_color(wide, outside), pixel_color(small, outside))
	await release_at(MID, BASE)

	await choose("なぞる")
	section.band_width = 0
	height_tool.snap_step = 1
	var original: PackedInt32Array = ed.map.heights.duplicate()
	await press_at(MID - 3, 16)
	drag_at(MID + 3, 16)
	await settle()
	await RenderingServer.frame_post_draw
	var thin_draw: Image = root.get_texture().get_image()
	check("幅零の画像ではなぞった地図全体の高さが元のまま", ed.map.heights == original, true)
	wheel(plot(MID + 3, 16), 1, true)
	await settle()
	await RenderingServer.frame_post_draw
	var wide_draw: Image = root.get_texture().get_image()
	check("幅一の画像でも地図全体の高さが同じ", ed.map.heights == original, true)
	for k in [MID - 3, MID, MID + 3]:
		for y in [ROW - 1, ROW + 1]:
			var side := map_pixel(k, y)
			check("なぞる途中の帯は始点から現在位置まで両側を着色 %s" % Vector2i(k, y), pixel_color(wide_draw, side) != pixel_color(thin_draw, side), true)
	for c in [Vector2i(MID, ROW + 2), Vector2i(MID + 4, ROW + 1)]:
		var beyond := map_pixel(c.x, c.y)
		check("なぞる幅や軌跡の外は同じ色 %s" % c, pixel_color(wide_draw, beyond), pixel_color(thin_draw, beyond))
	await release_at(MID + 3, 16)
