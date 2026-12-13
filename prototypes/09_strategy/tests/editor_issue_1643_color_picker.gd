# 色設定の色相環、彩度と明度、数値、パレットを検査。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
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
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _click(board._property_rows.color.input.get_global_rect().get_center())
		var picker := board._color_panel.picker
		var origin := picker.global_position
		print(extent, " ", origin, picker.size, picker.palette)
		_check(picker.is_visible_in_tree(), "色設定表示")
		picker.color = Color("ffffff80")
		picker.color_changed.emit(picker.color)
		await _click(origin + picker.palette.position + picker.palette.size * Vector2(1.5, 2.5) / 8)
		_check(picker.color.to_html() == "dfdf0080", "黄の2段目と透明度")
		_check(board._current().properties.color == "#dfdf0080", "設定対象と共有")
		_check(picker.fields[3].value == 60, "黄色の色相")
		var reach := picker.radius - 4
		await _click(origin + picker.center + Vector2.RIGHT * reach)
		_check(absf(picker.hue * 360 - 150) < 1 and picker.color.a8 == 128, "実機の右は150度")
		await _click(origin + picker.center + Vector2.UP * reach)
		_check(picker.color.to_html() == "dfdf0080", "実機の上は黄")
		await _check_circle(board, picker, origin, reach)
		await _click(origin + picker.square.get_center())
		_check(absf(picker.color.s - 0.5) < 0.02 and absf(picker.color.v - 0.5) < 0.02, "彩度と明度")
		picker.fields[3].value = 60
		picker.fields[4].value = 100
		picker.fields[5].value = 93.8
		_check(picker.color.to_html() == "efef0080", "HSVからRGB")
		_check(picker.fields[0].value == 239 and picker.fields[2].value == 0, "数値同期")
		await _settle()
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var sample := origin + picker.square.position + picker.square.size * Vector2(0.8, 0.5)
		var pixel := image.get_pixelv(Vector2i(sample * scale))
		_check(absf(pixel.r - 0.5) < 0.04 and absf(pixel.g - 0.5) < 0.04 and absf(pixel.b - 0.1) < 0.04, "明度50%の描画色")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		picker.hex_visible = true
		picker.hex.text_submitted.emit("#00ff00")
		_check(picker.color.to_html() == "00ff0080", "カラーコードで透明度を保持")
		picker.hex.grab_focus()
		picker.hex.text = "#00ff0040"
		picker.hex.release_focus()
		_check(picker.color.to_html() == "00ff0080", "前の8桁は6桁として読み透明度を変えない")
		picker.hex.grab_focus()
		picker.hex.text = "#ff0000"
		picker.hex.release_focus()
		_check(picker.color.to_html() == "ff000080", "フォーカス移動時に確定")
		picker.hex_visible = false
		await _click(origin + picker.palette.position + picker.palette.size * Vector2(0.5, 3.5) / 8)
		picker.fields[2].value = 255
		_check(picker.color.to_html() == "00ffff80", "RGBからHSV")
		var count: int = board.get_edit_history().position
		var start := origin + picker.square.position + Vector2(8, 8)
		await _drag_square(start)
		_check(board.get_edit_history().position == count + 1, "ドラッグは履歴1件")
		_check(board.undo_edit() and board._current().properties.color == "#00ffff80", "ドラッグを戻す")
		board.edit_shot(before.duplicate(true))
		board.select_track(0)
		await _settle()
	board.free()
	print("色設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _drag_square(start: Vector2) -> void:
	for i in 5:
		var motion := InputEventMouseMotion.new()
		motion.position = start + Vector2(i * 10, i * 8)
		motion.global_position = motion.position
		if i:
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		if i in [0, 4]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = motion.position
			click.global_position = motion.position
			click.pressed = i == 0
			click.button_mask = MOUSE_BUTTON_MASK_LEFT if click.pressed else 0
			root.push_input(click, true)
		await process_frame
	await _settle()


func _check_circle(board: Board, picker: Control, origin: Vector2, reach: float) -> void:
	await _settle()
	var shot := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var matches := true
	for i in 12:
		if i == 9:
			continue # 上端は選択マーカー
		var point: Vector2 = origin + picker.center + Vector2.from_angle(i * TAU / 12) * reach
		var pixel := image.get_pixelv(Vector2i(point * scale))
		var error := wrapf(pixel.h * 360 - (150 + 30 * i), -180, 180)
		matches = matches and absf(error) < 4 and pixel.s > 0.9
	_check(matches, "実機の色相配置と照合")
	var panel := board._color_panel
	panel.open_context()
	await _settle()
	var menu := board._panel_layout.get_child(-1) as PopupMenu
	var options := menu.get_item_submenu_node(0)
	_check(not options.is_item_disabled(0), "基準角度を選択可能")
	options.id_pressed.emit(options.get_item_id(0))
	menu.hide()
	await _settle()
	_check(panel.angle_dialog.visible, "角度入力を開く")
	panel.degrees.get_line_edit().text = "0"
	await _click(Vector2(panel.angle_dialog.position) + panel.angle_dialog.get_ok_button().get_global_rect().get_center())
	_check(not panel.angle_dialog.visible, "決定で閉じる")
	_check(picker.circle_angle == 0 and not picker.hex_visible, "角度だけ変更")
	_check(shot == board.shot and history == board.get_edit_history().position, "表示の回転で作品を変更しない")
	var top := Vector2i((origin + picker.center + Vector2.UP * reach) * scale)
	var red := root.get_texture().get_image().get_pixelv(top)
	_check(red.r > 0.95 and red.g < 0.08 and red.b < 0.08, "基準角度変更後の上端を赤で描画")
	await _click(origin + picker.center + Vector2.UP * reach)
	_check(picker.color.to_html() == "df000080", "基準角度変更後の上は赤")
	panel._color_option(0)
	await _settle()
	panel.degrees.get_line_edit().text = "180"
	await _click(Vector2(panel.angle_dialog.position) + panel.angle_dialog.get_cancel_button().get_global_rect().get_center())
	_check(not panel.angle_dialog.visible and picker.circle_angle == 0, "キャンセルで角度を維持")
	panel._color_option(0)
	await _settle()
	panel.degrees.get_line_edit().text = "60"
	await _click(Vector2(panel.angle_dialog.position) + panel.angle_dialog.get_ok_button().get_global_rect().get_center())
	_check(not panel.angle_dialog.visible, "決定で閉じる")
	_check(picker.circle_angle == 60, "基準角度を60度に戻す")
