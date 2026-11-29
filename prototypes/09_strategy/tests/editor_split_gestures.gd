# 左右をまたぐ一筆は、押した側の地図で確定する。解放後の移動で操作側を切り替える。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	var split = ed.split_view
	split.set_enabled(true)
	for side: String in ["top", "iso"]:
		var other := "iso" if side == "top" else "top"
		for id: String in ["rect", "gradient"]:
			ed._height_ui.select_tool(id)
			ed._height_ui.set_paint_height(70)
			ed._height_ui.set_paint_height(18, true)
			await settle()
			var start := pixel(Vector2i(12, 10), side)
			var mid := pixel(Vector2i(16, 13), side)
			var across := pixel(Vector2i(18, 14), other)
			var old_heights: PackedInt32Array = ed.map.heights.duplicate()
			var history: int = ed.history.undo_count()
			await motion(start, root.get_mouse_position())
			mouse(start, true)
			drag_event(start, mid)
			drag_event(mid, across)
			check(side + "・" + id + "を隣の画面まで引いても操作側を保つ", split.active == side)
			mouse(across, false)
			await settle()
			var changed: bool = ed.selection_mask.active if id == "rect" else ed.map.heights != old_heights
			check(side + "・" + id + "を反対側で離して確定", changed and ed.history.undo_count() == history + 1)
			if ed.history.undo_count() > history:
				ed.undo()
				await settle()
			check(side + "・" + id + "は一回で元通り", not ed.selection_mask.active and ed.map.heights == old_heights)
			await motion(across, root.get_mouse_position())
			check(side + "・解放後は隣へ移れる", split.active == other)
	await selection_handles()
	await finish("2画面のドラッグと選択表示")


# 選択を隠した後と取り消した後は、両方の地図の取っ手の位置が操作前の絵に戻る。
func selection_handles() -> void:
	await fresh_map()
	ed.split_view.set_enabled(true)
	ed._height_ui.select_tool("rect")
	root.warp_mouse(Vector2(30, 30))
	await settle()
	await RenderingServer.frame_post_draw
	var baseline := root.get_texture().get_image()
	var start := pixel(Vector2i(12, 10), "top")
	var end := pixel(Vector2i(18, 14), "top")
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	drag_event(start, end)
	mouse(end, false)
	root.warp_mouse(Vector2(30, 30))
	await settle()
	var areas: Array[Rect2i] = []
	var before: Array[PackedByteArray] = []
	var scale_factor := Vector2(baseline.get_size()) / root.get_visible_rect().size
	for side: String in ["top", "iso"]:
		var pane = ed.split_view.pane(side)
		var corner: Vector2 = pane.global_position + ed.selection_ui.handle_positions(pane)[0]
		var area := Rect2i(Vector2i((corner * scale_factor).round()) - Vector2i.ONE, Vector2i(3, 3))
		areas.append(area)
		before.append(baseline.get_region(area).get_data())
	var shown := await patches(areas)
	await key(KEY_T, true)
	var hidden := await patches(areas)
	await key(KEY_Z, true)
	await key(KEY_Z, true)
	var undone := await patches(areas)
	for i in areas.size():
		var side: String = ["top", "iso"][i]
		check(side + "で選択の取っ手を描く", shown[i] != before[i])
		check(side + "で選択を隠すと取っ手も消える", hidden[i] == before[i])
		check(side + "で選択の取消後に取っ手が残らない", undone[i] == before[i])


# ツール欄やポインターを除き、同じ地面上の3×3画素だけを取り出す。
func patches(areas: Array[Rect2i]) -> Array[PackedByteArray]:
	await settle()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var result: Array[PackedByteArray] = []
	for region in areas:
		result.append(frame.get_region(region).get_data())
	return result
