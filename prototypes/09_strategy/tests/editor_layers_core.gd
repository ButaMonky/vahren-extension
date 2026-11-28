# TASK-065。一覧と地図へ実際にマウス入力を送り、表示された絵も検査する。
# 速度は地図が更新されたフレームの描画終了までを計る。
extends "res://tests/editor_paint_engine.gd"

const CELL := Vector2i(16, 12)
var panel
var list: Tree


# 書類と設定を一時フォルダーへ分け、最終結果をまとめる。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-065-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	ed._height_ui.panels.set_state("right", "normal", false)
	panel = ed._height_ui.layer_panel
	list = panel.tree
	await settle()
	await paint_and_layers()
	await five_layer_benchmark()
	await preload("res://tests/layer_file_cases.gd").run(ed, check)
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("レイヤーの画面と作業ファイルの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 通常のボタンを押して一覧を操作する。
func press_layer_button(id: String) -> void:
	var button: Button = panel.find_child(id, true, false)
	await tap(button.get_global_rect().get_center())
	if id=="LayerNew":
		for window in ed.get_children():
			if window is ConfirmationDialog and window.visible and window.title=="新しいレイヤーの追加":
				window.get_ok_button().pressed.emit()
				await settle()


# 一覧の項目について画面上のクリック位置を求める。
func row_at(index: int, col := 1) -> Vector2:
	var rect := list.get_item_area_rect(panel._rows[index], col)
	return list.global_position + rect.get_center()


# 名前欄をダブルクリックして文字入力を確定する。
func rename_row(index: int, title: String) -> bool:
	var p := row_at(index)
	await tap(p)
	var event := InputEventMouseButton.new()
	event.position = p
	event.global_position = p
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	event.double_click = true
	root.push_input(event, true)
	mouse(p, false)
	await settle()
	var entry := focused_name_editor(list)
	if entry == null: return false
	entry.select_all()
	entry.delete_text(entry.get_selection_from_column(),entry.get_selection_to_column())
	entry.insert_text_at_caret(title)
	for down in [true, false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.pressed = down
		entry.get_viewport().push_input(enter, true)
	await settle()
	return ed.layer_stack.layers[index].name == title


# Tree が内部に開いた名前の入力欄をたどる。
func focused_name_editor(parent: Node) -> LineEdit:
	for child in parent.get_children(true):
		if child is LineEdit and child.has_focus(): return child
		var found := focused_name_editor(child)
		if found != null: return found
	return null


# 一枚の中で透明部分と高さの白黒が正しい位置に出ることを確かめる。
func check_thumbnail(index: int) -> void:
	var img: Image = panel._rows[index].get_icon(1).get_image()
	var center := img.get_pixel(panel.ed._height_ui.settings.thumb_size/2,panel.ed._height_ui.settings.thumb_size/2)
	var check_a := img.get_pixel(1, 8)
	var check_b := img.get_pixel(7, 8)
	check("高さの見本は真上の白黒で透明な縁だけ市松模様",
		is_equal_approx(center.r, center.g) and absf(center.r - 160.0 / 255) < 0.015 and check_a != check_b)
	await press_item(panel.color_picker.get_popup(), 1)
	var bg: Image = panel._rows[0].get_icon(1).get_image()
	var id: String = ed.map.terrain[ed.map.idx(CELL)]
	var expected := Color(String(ed.data.terrains[id].color))
	var sample := bg.get_pixel(panel.ed._height_ui.settings.thumb_size/2,panel.ed._height_ui.settings.thumb_size/2)
	check("地形の見本は背景の地形色に切り替わる", sample.to_html(false) == expected.to_html(false))
	await press_item(panel.color_picker.get_popup(), 0)


# 筆圧・消しゴム・ロック・名前・選択・順番を実際の一覧で操作する。
func paint_and_layers() -> void:
	var stack = ed.layer_stack
	var p := ed.map.idx(CELL)
	check("地図は背景一枚で削除不可", stack.layers.size() == 1 and panel.remove.disabled)
	await key(KEY_P)
	ed._height_ui.set_paint_height(160)
	await number("HeightBrushSize", 9)
	await number("PaintHardness", 100)
	await press_layer_button("LayerNew")
	await number("PaintOpacity", 50)
	await tap(pos_at(CELL))
	check("上の筆で影響度が0.5、背景と筆の中間が見える",
		is_equal_approx(stack.layers[1].influence[p], 0.5) and ed.map.h_at(CELL) > 4 and ed.map.h_at(CELL) < 160)
	await number("PaintOpacity", 100)
	var before: Dictionary = stack.export_layers()
	var before_map: PackedInt32Array = ed.map.heights.duplicate()
	await key(KEY_E, false, true)
	await tap(pos_at(CELL))
	check("消すと影響度だけ0になり背景が見える", stack.layers[1].influence[p] == 0 and ed.map.h_at(CELL) == 4)
	var erased: Dictionary = stack.export_layers()
	var erased_map: PackedInt32Array = ed.map.heights.duplicate()
	ed.undo()
	var restored: bool = stack.export_layers() == before and ed.map.heights == before_map
	ed.redo()
	check("消した一筆を取り消し・やり直すと全層と地図が一致", restored and stack.export_layers() == erased and ed.map.heights == erased_map)

	await key(KEY_P)
	await tap(pos_at(CELL))
	await check_thumbnail(1)
	check("ダブルクリックでレイヤー名を変更", await rename_row(1, "丘陵"))
	await press_layer_button("LayerNew")
	ed._height_ui.set_paint_height(220)
	await tap(pos_at(CELL))
	await press_layer_button("LayerDown")
	check("一覧の順序で上の丘陵が地図に出る", ed.map.h_at(CELL) == 160 and stack.selected == 1)
	await tap(row_at(2, 0))
	check("目を消すと下の高さが見える", not stack.layers[2].visible and ed.map.h_at(CELL) == 220)
	await tap(row_at(2, 0))
	await tap(row_at(2))
	await press_layer_button("LayerContentLock")
	ed._height_ui.set_paint_height(240)
	await tap(pos_at(CELL))
	check("一覧で選んだ層に中身の鍵がかかり筆が変えない", stack.selected == 2 and stack.layers[2].lock_content and ed.map.h_at(CELL) == 160)
	await press_layer_button("LayerContentLock")
	await tap(row_at(1))
	await key(KEY_O)
	var merged := panel_control("SampleMerged") as CheckBox
	check("スポイトは初期状態で見えている結果を拾う", merged != null and merged.button_pressed)
	if merged != null: await tap(merged.get_global_rect().get_center())
	await key(KEY_P)
	await tap(pos_at(CELL), true)
	var selected_value: int = ed._height_ui.foreground_height
	await key(KEY_O)
	merged = panel_control("SampleMerged") as CheckBox
	if merged != null: await tap(merged.get_global_rect().get_center())
	await key(KEY_P)
	await tap(pos_at(CELL), true)
	check("Ctrlスポイトで選択中の220と見えている160を切り替える", selected_value == 220 and ed._height_ui.foreground_height == 160)
	await tap(row_at(0))
	await key(KEY_E, false, true)
	await tap(pos_at(CELL))
	check("背景を消すと高さ0", stack.layers[0].heights[p] == 0)


# 背景を含む5枚すべてを重ねて、実画素と5回の入力遅延を確かめる。
func five_layer_benchmark() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(256, 256), false)
	ed.set_view_mode("top")
	var stack = ed.layer_stack
	for i in range(1, 5):
		var layer: Dictionary = stack.sheet(["", "低地", "河岸", "段丘", "丘陵"][i], Vector2i(256, 256))
		if i < 4:
			layer.heights.fill(8.0 * i)
			layer.influence.fill(0.5)
		stack.insert(ed, layer, i, "測定用レイヤー")
	await key(KEY_P)
	await number("HeightBrushSize", 128)
	await number("PaintOpacity", 100)
	await number("PaintHardness", 50)
	ed._height_ui.set_paint_height(196)
	await key(KEY_J, true, true)
	await key(KEY_MINUS)
	await settle()
	var last := pos_at(Vector2i(90, 128))
	await motion(last, root.get_mouse_position())
	mouse(last, true)
	await RenderingServer.frame_post_draw
	var initial := root.get_texture().get_image()
	var times: Array[float] = []
	var partial := true
	for x in [106, 122, 138, 154, 170]:
		var next := pos_at(Vector2i(x, 128))
		var prior: int = ed.overview.update_count
		await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		drag_event(last, next)
		await RenderingServer.frame_post_draw
		for frame in 3:
			if ed.overview.update_count > prior: break
			await RenderingServer.frame_post_draw
		times.append((Time.get_ticks_usec() - start) / 1000.0)
		partial = partial and ed.overview.update_count > prior and ed.overview.last_update_cells > 0 and ed.overview.last_update_cells < 65536
		last = next
	var painted := root.get_texture().get_image()
	var scale := Vector2(painted.get_size()) / root.get_visible_rect().size
	var pixel := Vector2i(pos_at(Vector2i(192, 128)) * scale)
	mouse(last, false)
	await settle()
	check("各入力の変更範囲を更新し、重なった地図の実画素が変わる", partial and initial.get_pixelv(pixel) != painted.get_pixelv(pixel))
	print("256×256・5枚・直径128のマウス入力から描画完了まで（ms） ", times)
	check("5回すべての入力から更新フレームの描画完了まで33 ms以内", times.max() <= 33)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://TASK-065"))
	await RenderingServer.frame_post_draw
	check("地図とレイヤー一覧の画面写真を保存", root.get_texture().get_image().save_png("user://TASK-065/layers.png") == OK)
