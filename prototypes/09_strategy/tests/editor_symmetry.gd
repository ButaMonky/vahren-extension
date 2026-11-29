# TASK-049。実際の道具で1回ずつ描き、中心・重なり・守り・履歴を地図全体で比較する。
extends "res://tests/editor_section_line.gd"

var bar: Control


# 地図に中心線を引いてから、平面の各道具と断面の編集を検査する。
func _initialize() -> void:
	view = "対称"
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await settle()
	var old_pointer := root.get_mouse_position()
	ed.set_view_mode("top")
	await make_map(16, 12)
	bar = ed.find_child("TerrainQuickSettings", true, false)
	section = ed.find_child("SectionView", true, false)
	var selector: OptionButton = bar.find_child("SymmetryMode", true, false) if bar != null else null
	check("地形の左の道具設定で対称を選べる", selector != null and selector.is_visible_in_tree(), true)
	if selector != null:
		var names := []
		for i in selector.item_count: names.append(selector.get_item_text(i).replace(" ", "").replace("　", ""))
		check("道具設定に4つの選択肢", names, ["なし", "左右", "上下", "4方向"])
		check("最初は対称なし", selector.selected, 0)
		await test_even_map()
		await test_center()
		await make_map(15, 11)
		await test_height_and_mask()
		await test_shape_and_section()
	root.warp_mouse(old_pointer)
	ed.queue_free()
	await settle()
	check("編集画面を解放", is_instance_valid(ed), false)
	print("対称に描く試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 新しい地図の中央にカメラを合わせる。倍率はマスの中央がクリックできる値に固定する。
func make_map(w: int, h: int) -> void:
	ed.new_tab(w, h)
	ed.camera.position = ed.to_screen(w * 0.5, h * 0.5, 4)
	ed.camera.zoom = Vector2(2, 2)
	ed.camera.force_update_scroll()
	ed._set_brush(0)
	await settle()


# 高さは地図メニューの窓、地形は左の道具設定で、同じ四つの対称設定を選ぶ。
func symmetry(index: int) -> void:
	var selector: OptionButton = bar.find_child("SymmetryMode", true, false)
	var dialog: AcceptDialog
	if ed.mode == "height":
		for button: MenuButton in ed._height_ui.menu_bar.find_children("*", "MenuButton", false, false):
			if button.text != "地図": continue
			await click(button.get_global_rect().get_center())
			var actions := button.get_popup()
			for row in actions.item_count:
				if actions.get_item_text(row) == "対称に描く":
					actions.id_pressed.emit(actions.get_item_id(row))
					break
			actions.hide()
			break
		for window: AcceptDialog in ed._ui.find_children("*", "AcceptDialog", true, false):
			if window.visible and window.title == "対称に描く": dialog = window
		if not is_instance_valid(dialog):
			check("地図メニューから対称の窓が開く", false, true)
			return
		selector = dialog.find_child("SymmetryMode", true, false)
		selector.show_popup()
	else:
		await click(selector.get_global_rect().get_center())
	var menu := selector.get_popup()
	check("対称の選択メニューを開く", menu.visible, true)
	menu.index_pressed.emit(index)
	menu.hide()
	await settle()
	check("選んだ対称が設定欄に反映", selector.selected, index)
	if is_instance_valid(dialog):
		dialog.hide()
		dialog.confirmed.emit()
		await settle()


# 指定したマス以外を含め、全マスと一手の履歴を元通りにできるか比較する。
func terrain_stroke(c: Vector2i, targets: Array, label: String) -> void:
	var before = ed.map.terrain.duplicate()
	var want = before.duplicate()
	for cell: Vector2i in targets: want[ed.map.idx(cell)] = "sand"
	var count: int = ed.history.undo_count()
	ed.tools[ed.tool_i].current = "sand"
	await click(pixel(c))
	check(label + "で指定したマスだけを塗る", ed.map.terrain == want, true)
	check(label + "は履歴一件", ed.history.undo_count(), count + 1)
	ed.undo()
	check(label + "を一度戻すと地図全体が元に戻る", ed.map.terrain == before, true)


# 偶数の幅と高さでは、中央2マスの間が鏡の位置になる。
func test_even_map() -> void:
	await key(KEY_T)
	var c := Vector2i(3, 4)
	check("偶数の地図の中心は中央2列の間", ed.symmetry_center, Vector2(7.5, 5.5))
	await terrain_stroke(c, [c], "なし")
	await point(bar.get_global_rect().get_center())
	await RenderingServer.frame_post_draw
	var no_axis: Image = root.get_texture().get_image()
	await symmetry(1)
	await point(bar.get_global_rect().get_center())
	await RenderingServer.frame_post_draw
	var with_axis: Image = root.get_texture().get_image()
	check_axis(no_axis, with_axis)
	await terrain_stroke(c, [c, Vector2i(12, 4)], "左右")
	await symmetry(2)
	await terrain_stroke(c, [c, Vector2i(3, 7)], "上下")
	await symmetry(3)
	await terrain_stroke(c, [c, Vector2i(12, 4), Vector2i(3, 7), Vector2i(12, 7)], "4方向")
	await key(KEY_MASK_ALT | KEY_E)
	var count: int = ed.history.undo_count()
	var before = ed.map.edge.duplicate()
	var want = before.duplicate()
	for p in [c, Vector2i(12, 4), Vector2i(3, 7), Vector2i(12, 7)]: want[ed.map.idx(p)] = 1
	await click(pixel(c))
	check("岸の形も4マスだけに描く", ed.map.edge == want, true)
	check("岸の形の履歴は一件", ed.history.undo_count(), count + 1)
	ed.undo()
	check("岸の形を一度で戻す", ed.map.edge == before, true)


# 実画像の中央線をたどり、色が変わる部分と途切れる部分の両方を確認する。
func check_axis(before: Image, after: Image) -> void:
	var scale := Vector2(before.get_size()) / root.get_visible_rect().size
	var top := Vector2i((ed.get_canvas_transform() * ed.to_screen(8, 3, 4)) * scale)
	var bottom := Vector2i((ed.get_canvas_transform() * ed.to_screen(8, 8, 4)) * scale)
	var painted := 0
	var clear := 0
	for y in range(top.y, bottom.y + 1):
		var changed := false
		for dx in range(-2, 3):
			var p := Vector2i(top.x + dx, y)
			changed = changed or before.get_pixelv(p) != after.get_pixelv(p)
		if changed: painted += 1
		else: clear += 1
	check("地図の中央線に点線の色とすき間がある", painted > 5 and clear > 5, true)


# 中心設定のためのクリックは地形を塗らず、鏡像が地図から出る場合は切り捨てる。
func test_center() -> void:
	await key(KEY_T)
	var choose: Button
	for b: Button in bar.find_children("*", "Button", true, false):
		if b.text == "中心をここに": choose = b
	check("中心を指定するボタンがある", choose != null, true)
	if choose == null: return
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	var count: int = ed.history.undo_count()
	await click(choose.get_global_rect().get_center())
	await click(pixel(Vector2i(5, 4)))
	check("クリックしたマスを中心にする", ed.symmetry_center, Vector2(5, 4))
	check("中心のクリックで地図も履歴も変わらない", [ed.map.to_dict() == before, ed.history.undo_count()], [true, count])
	await terrain_stroke(Vector2i(3, 2), [Vector2i(3, 2), Vector2i(7, 2), Vector2i(3, 6), Vector2i(7, 6)], "指定中心")
	await terrain_stroke(Vector2i(14, 10), [Vector2i(14, 10)], "鏡像が地図外のとき")


# 奇数の地図では軸の上のマスを重ねて加算しない。対称先の元の高さと守りも確認する。
func test_height_and_mask() -> void:
	await key(KEY_H)
	# 旧「上げる」の +2 と同じ筆を現在の加算モードで指定する。
	var mode := ed._height_ui._preview.find_child("PaintMode",true,false) as OptionButton
	mode.select(3)
	mode.item_selected.emit(3)
	ed._height_ui.set_paint_height(ed._height_ui.sea_level() + 2)
	await symmetry(3)
	check("奇数の地図の中心は中央のマス", ed.symmetry_center, Vector2(7, 5))
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var want := before.duplicate()
	var count: int = ed.history.undo_count()
	want[ed.map.idx(Vector2i(7, 5))] = 6
	await click(pixel(Vector2i(7, 5)))
	check("4つの像が重なる中心は2だけ上がる", ed.map.heights == want, true)
	check("中心への一筆も履歴は一件", ed.history.undo_count(), count + 1)
	ed.undo()
	await symmetry(0)
	ed._set_brush(1)
	await click(pixel(Vector2i(7, 5)))
	var one_brush: PackedInt32Array = ed.map.heights.duplicate()
	ed.undo()
	await symmetry(3)
	await click(pixel(Vector2i(7, 5)))
	check("中心で太いブラシの4つの像が重なっても一筆分の高さ", ed.map.heights == one_brush, true)
	ed.undo()
	ed._set_brush(0)
	var cells := [Vector2i(3, 2), Vector2i(11, 2), Vector2i(3, 8), Vector2i(11, 8)]
	await key(KEY_V)
	await click(pixel(cells[0]))
	var flags: Array[bool] = []
	for c: Vector2i in cells: flags.append(ed.is_masked(c))
	check("守りも4方向に塗る", flags, [true, true, true, true])
	check("守りの外の隣は編集できる", ed.is_masked(Vector2i(4, 2)), false)
	check("対称に守る一筆は履歴一件", ed.history.undo_count(), count + 1)
	ed.undo()
	for c: Vector2i in cells: check("守りを一度で戻す %s" % c, ed.is_masked(c), false)
	ed.redo()
	for c: Vector2i in cells: check("やり直しで4マスの守りを戻す %s" % c, ed.is_masked(c), true)
	ed.tools[ed.tool_i].mode = 1
	await click(pixel(cells[0]))
	for c: Vector2i in cells: check("対称の守りを外す %s" % c, ed.is_masked(c), false)
	check("対称の守りを外す操作も一件", ed.history.undo_count(), count + 2)
	count = ed.history.undo_count()
	await key(KEY_MASK_ALT | KEY_H)
	ed.map.heights[ed.map.idx(cells[1])] = 19
	ed.mask[ed.map.idx(cells[2])] = 1
	before = ed.map.heights.duplicate()
	want = before.duplicate()
	for k in [0, 1, 3]: want[ed.map.idx(cells[k])] += 2
	await click(pixel(cells[0]))
	check("別々の元の高さから2ずつ上げ、守られた像だけを飛ばす", ed.map.heights == want, true)
	check("4方向の高さ編集も履歴一件", ed.history.undo_count(), count + 1)
	ed.undo()
	check("対称に動かした高さを一度で戻す", ed.map.heights == before, true)
	ed.mask[ed.map.idx(cells[2])] = 0


# 丘一つの操作で鏡の位置にも丘ができ、断面での相対変化は元の高さに加算される。
func test_shape_and_section() -> void:
	await key(KEY_J)
	await symmetry(1)
	var t = ed.tools[ed.tool_i]
	t.kind = "revolve"
	t.radius = 2
	t.height = 12
	t.base_from_click = false
	t.base_h = 4
	t.mode = "replace"
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count: int = ed.history.undo_count()
	await click(pixel(Vector2i(3, 4)))
	check("左右の丘の山頂は16", [ed.map.h_at(Vector2i(3, 4)), ed.map.h_at(Vector2i(11, 4))], [16, 16])
	for x in range(1, 6):
		check("丘の裾まで鏡に映る x=%d" % x, ed.map.h_at(Vector2i(x, 4)), ed.map.h_at(Vector2i(14 - x, 4)))
	check("二つの丘の間は元の草地の高さ", ed.map.h_at(Vector2i(7, 4)), 4)
	check("二つの丘は履歴一件", ed.history.undo_count(), count + 1)
	ed.undo()
	check("一度で二つの丘を戻す", ed.map.heights == before, true)
	await key(KEY_MASK_ALT | KEY_H)
	await symmetry(2)
	await point(pixel(Vector2i(5, 3)))
	await key(KEY_MASK_ALT | KEY_I)
	await click(button_with("引っぱる").get_global_rect().get_center())
	section.radius = 0
	section.band_width = 0
	var other := Vector2i(5, 7)
	ed.map.heights[ed.map.idx(other)] = 19
	before = ed.map.heights.duplicate()
	var want := before.duplicate()
	want[ed.map.idx(Vector2i(5, 3))] = 10
	want[ed.map.idx(other)] = 25
	var tform: Transform2D = section.get_global_transform_with_canvas()
	await drag(tform * section.point_of(5, 4), tform * section.point_of(5, 10))
	check("断面で6引くと反対側の19も25になる", ed.map.heights == want, true)
	check("断面を対称に動かす一筆も履歴一件", ed.history.undo_count(), count + 1)
	ed.undo()
	check("断面の対称先を含め一度で戻す", ed.map.heights == before, true)
