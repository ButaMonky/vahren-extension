# パレットの作成、再読込、色欄からの適用を確認する。
extends "res://tests/editor_issue_1642_inspector_time.gd"

const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	# パレットは試験専用の一時フォルダに置く（1パレット1ファイル）。
	var file := "user://test_color_%d" % Time.get_ticks_usec()
	Palettes.use_folder(file)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	var panel := board._color_panel
	var switch := panel.palettes
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	var picker := panel.picker
	picker._apply(Color("2f86e080"), false, "rgba")
	await _settle()
	var before := board.shot.duplicate(true)
	_check_palette_switch_tip(switch, "default", "初期読込")
	await _click(switch.get_global_rect().get_center())
	var menu := switch.get_popup()
	_check(menu.visible and menu.is_item_checked(0), "見出しでパレットを選択")
	menu.hide()
	menu.id_pressed.emit(switch.CREATE)
	await _settle()
	switch.label_field.text = "港町"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.books.size() == 2 and switch.active == 1, "作成して選択")
	switch._select(switch.RENAME)
	switch.label_field.text = "海辺"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.books[1].name == "海辺", "名前変更")
	_check_palette_switch_tip(switch, "海辺", "改名")
	var point := picker.global_position + picker.palette.position + picker.palette.size * Vector2(2.5, 2.5) / 8
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)
	await _settle()
	_check(is_instance_valid(switch.cell_menu) and switch.cell_menu.visible, "マスを右クリック")
	if not is_instance_valid(switch.cell_menu):
		quit(1)
		return
	switch.cell_menu.id_pressed.emit(switch.CELL_STORE)
	switch.cell_menu.hide()
	await _settle()
	_check(picker._cell(2, 2).to_html(false) == "2f86e0", "現在色を登録")
	switch._cell_action(switch.CELL_NAME, 18, picker.color)
	await _settle()
	switch.label_field.text = "朝の海"
	switch.dialog.confirmed.emit()
	await _settle()
	switch._select(switch.FIRST)
	_check(picker._cell(2, 2).to_html(false) == "bfbf00", "元のパレットを保持")
	switch._select(switch.FIRST + 1)
	switch.load_palettes(file)
	_check(switch.active == 1 and switch.books[1].cells[18][1] == "朝の海", "再読込")
	_check(board.shot == before, "パレット編集で作品を変更しない")
	_check_palette_switch_tip(switch, "海辺", "再読込")
	await _check_palette_switch_windows(board, panel)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-grid.png")
		var row: Button = board._property_rows.outline_color.input
		var list: PopupMenu = row.presets.get_popup()
		await _click(row.presets.get_global_rect().get_center())
		_check(list.visible and list.item_count == 17, "2パレットの候補")
		var index := -1
		for i in list.item_count:
			if list.get_item_text(i) == "海辺 ／ 朝の海":
				index = i
		_check(index >= 0, "名前で選ぶ")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		if index < 0:
			quit(1)
			return
		await _pick_color(list, index)
		await _settle()
		_check(board._current().properties.outline_color == "#2f86e0ff" and board._current().properties.color == "#2f86e080", "縁取りだけに適用")
		_check(board.undo_edit() and board.shot == before, "一度で戻す")
		await _settle()
	var stale: PopupMenu = board._property_rows.outline_color.input.presets.get_popup()
	board._prepare_color_presets(stale, "outline_color")
	board.time += 0.1
	stale.index_pressed.emit(1)
	_check(board.shot == before, "時刻変更後に古い候補を適用しない")
	# 選んだパレットは名前で記録する。読めないファイルがあっても名前で選び直す。
	var broken := FileAccess.open(file.path_join("ab.palette"), FileAccess.WRITE)
	broken.store_string("こわれた行\r\n")
	broken.close()
	switch.load_palettes(file)
	_check(switch.books.size() == 3 and switch.books[switch.active].name == "海辺", "読み込めたパレットの選択を維持")
	board.free()
	Palettes.use_folder("")
	var folder := ProjectSettings.globalize_path(file)
	for entry in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(folder + ".cfg")
	print("パレット 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _pick_color(menu: PopupMenu, index: int) -> void:
	await create_timer(0.22).timeout
	var point := Vector2(menu.position) + Vector2(72, (index + 0.5) * menu.size.y / menu.item_count)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = Vector2(2, 5)
	root.push_input(motion, true)
	await process_frame
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _settle()
	_check(not is_instance_valid(menu) or not menu.visible, "候補をクリックすると閉じる")



# 案内の先頭だけを照合し、選択名と読み上げ属性を別に守る。
func _check_palette_switch_tip(button: Button, expected: String, place: String) -> void:
	var tip := button.get_tooltip(button.size / 2)
	var lines := tip.split("\n")
	_check(lines.size() == 2 and lines[0] == "パレットを切替", place + " 切替案内の先頭")
	# 旧版でも選択名の値を独立して比較し、文言変更だけのREDであることを区別する。
	var selected := lines[1] if lines.size() == 2 else tip.trim_prefix("パレット切り替え　")
	_check(selected == expected, place + " 選択名")
	_check(button.name == &"StoryPaletteSwitch" and button.accessibility_name == "パレット切り替え", place + " 読み上げ名")


# 二つの窓の持ち方でも、切替案内を読んだだけでは値や作品を変えない。
func _check_palette_switch_windows(board: Control, panel: Control) -> void:
	var switch: Palettes = panel.palettes
	var picker: Control = panel.picker
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		for detached in [false, true]:
			if detached:
				root.gui_embed_subwindows = false
				board._panel_layout._detach("color")
				await _settle()
			var place := "%s %s" % [extent, "別窓" if detached else "統合"]
			var probe_window := switch.get_window()
			_check((probe_window != root) == detached, place + " パレット切替の所属")
			for index in [0, 1]:
				switch._select(switch.FIRST + index)
				await _settle()
				var names: Array = switch.books.map(func(book: Dictionary): return str(book.name))
				_check(switch.active == index and names == ["default", "海辺"], place + " 従来の切替値と順番")
				var before: Dictionary = board.shot.duplicate(true)
				var history: Dictionary = board.get_edit_history()
				var value: Color = picker.color
				var point: Vector2 = picker.palette.position + picker.palette.size * Vector2(2.5, 2.5) / 8
				var cell_tip := picker.get_tooltip(point)
				# このマスの色を表示する。選択中の半透明の色を流用しない。
				var expected := "パレット : default\nR : 191\nG : 191\nB : 0\n#bfbf00　右クリックでメニュー"
				if index == 1:
					expected = "プリセット名 : 朝の海\nパレット : 海辺\nR : 47\nG : 134\nB : 224\n#2f86e0　右クリックでメニュー"
				_check(cell_tip == expected, place + " マス18の案内 " + names[index])
				_check(picker.get_tooltip(picker.palette.end) == "", place + " パレットの右下端は領域外")
				var code: String = picker.hex.text
				var motion := InputEventMouseMotion.new()
				motion.position = switch.get_global_transform_with_canvas() * (switch.size / 2)
				motion.global_position = motion.position
				probe_window.push_input(motion, true)
				await _settle()
				_check_palette_switch_tip(switch, names[index], place)
				_check(board.shot == before and board.get_edit_history() == history and picker.color == value
						and picker.get_tooltip(point) == cell_tip and picker.hex.text == code,
						place + " 案内を読んでも作品・履歴・スウォッチ・コードは不変")
			if detached:
				board._panel_layout._integrate("color")
				await _settle()
				root.gui_embed_subwindows = true
