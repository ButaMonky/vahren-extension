# 色設定の色相環、彩度と明度、数値、パレットを検査。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	await _check_picker_widths()
	if OS.get_cmdline_user_args().has("--annulus-drawing-only"):
		print("色相帯とパレット境界 成功 %d 失敗 %d" % [passed, failed])
		quit(int(failed > 0))
		return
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
		var reach := picker._wheel_centerline()
		await _click(origin + picker.center + Vector2.RIGHT * reach)
		_check(absf(picker.hue * 360 - 150) < 1 and picker.color.a8 == 128, "実機の右は150度")
		await _click(origin + picker.center + Vector2.UP * reach)
		_check(picker.color.to_html() == "dfdf0080", "実機の上は黄")
		await _check_circle(board, picker, origin, reach)
		await _check_annulus(picker, origin)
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


# 色相帯の太さと外側の当たり判定、色相帯に最も近い四角の隅を確かめる。
func _check_annulus(picker: Control, origin: Vector2) -> void:
	var diameter: float = picker.palette.size.x - 2
	var thickness := floorf(diameter / 8.0)
	var outer := diameter / 2.0
	var inner := outer - thickness
	var center: Vector2 = origin + picker.center
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	for reach in [inner + 2, outer - 2]:
		var pixel := image.get_pixelv(Vector2i((center + Vector2.LEFT * reach) * scale))
		_check(absf(wrapf(pixel.h * 360 - 330, -180, 180)) < 4 and pixel.s > 0.9, "色相帯の内端と外端の描画")
	var limit := floorf((diameter - thickness) / 2.0) + floorf(thickness / 2.0)
	await _click(center + Vector2.UP * (limit + 8))
	_check(is_equal_approx(picker.hue, 1.0 / 6.0) and picker.color.a8 == 128, "色相帯の外側8pxから選択")
	await _click(center + Vector2.LEFT * (limit + 9))
	_check(is_equal_approx(picker.hue, 1.0 / 6.0), "色相帯の外側9pxは選択しない")
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		await _click(origin + picker.square.position + corner * picker.square.size)
		_check(is_equal_approx(picker.saturation, corner.x) and is_equal_approx(picker.color.v, 1.0 - corner.y), "四角の隅で彩度・明度を選択")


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

# 親パネルの幅に依存せず、異なる二つの実幅とパレット境界の操作を検査する。
func _check_picker_widths() -> void:
	const Pick := preload("res://scripts/strategy/cutscene_color_picker.gd")
	const Books := preload("res://scripts/strategy/cutscene_color_palettes.gd")
	var palette_data := Books.new()
	var cells: Array = []
	for i in 64:
		cells.append(["fa003f", "", ""])
	palette_data.books = [{"name": "境界確認", "cells": cells}]
	palette_data.active = 0
	var picker := Pick.new()
	picker.palettes = palette_data
	root.add_child(picker)
	picker.position = Vector2(24, 24)
	for width: int in [284, 336]:
		picker.size = Vector2(width, 286)
		picker.color = Color("ff000080")
		await _settle()
		_check(picker.size.x == width, "色設定の実幅 %d" % width)
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var center := picker.global_position + picker.center
		var outer: float = (picker.palette.size.x - 2.0) / 2.0
		var thickness := floorf(outer / 4.0)
		for reach in [outer - thickness + 2.0, outer - 2.0]:
			var pixel := image.get_pixelv(Vector2i((center + Vector2.LEFT * reach) * scale))
			_check(absf(wrapf(pixel.h * 360 - 330, -180, 180)) < 4 and pixel.s > 0.9,
				"実幅%dで帯の内縁と外縁を描画" % width)
	var palette_edge := Vector2(picker.palette.position.x, picker.center.y)
	var left := palette_edge + Vector2.LEFT
	_check(not picker.palette.has_point(left) and picker.palette.has_point(palette_edge)
		and picker._wheel_hit(left) == "h" and picker._wheel_hit(palette_edge) == "h",
		"左は環、右は環の当たり範囲とパレットが重なる")
	await _click(picker.global_position + left)
	_check(absf(picker.hue * 360.0 - 150.0) < 1.0 and picker.color.a8 == 128,
		"境界の左は色相を変更して透明度を維持")
	await _click(picker.global_position + palette_edge)
	_check(picker.color.to_html() == "fa003f80", "重なる右隣はパレットを優先して透明度を維持")
	picker.free()
	palette_data.free()
