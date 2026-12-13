extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const ABOVE := "スクロールバーを上側に表示"
const WIDE := "カーソルをフレーム範囲で表示"


func _switch_option(board: Control, label: String, checked: bool, blank: bool) -> void:
	var menu: PopupMenu
	if blank:
		menu = preload("res://scripts/strategy/cutscene_blank_menu.gd").build(board, 2, 0, true)
		board.add_child(menu)
	else:
		preload("res://scripts/strategy/cutscene_ruler_menu.gd").open(board._timeline, 140.0 if checked else -1.0)
		menu = board.find_child("StoryRulerMenu" if checked else "StoryScaleMenu", true, false)
	var options := _sub(menu, "オプション")
	var i := _index(options, label)
	_check(not options.is_item_disabled(i) and options.is_item_checked(i) == checked, label)
	options.index_pressed.emit(i)
	if blank:
		menu.free()
	else:
		menu.hide()
	await _settle()


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 3, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
		{"id": "b", "kind": "text", "layer": 40, "start": 4.0, "end": 6.0, "properties": {"text": "下段"}}]})
	board.select_track(0)
	await _settle()
	var line := board._timeline
	var scroll := board._timeline_scroll
	var bar := board.find_child("StoryTimelineScale", true, false) as Control
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.fit_view()
		line.set_scale_level(23, 0.0)
		board.seek(1.0)
		scroll.scroll_vertical = 7
		await _settle()
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		var original := bar.global_position
		var pos := scroll.global_position
		var x := roundi(line.global_position.x + roundf(line.pixel(board.time)))
		var suffix := "" if extent.x == 1920 else "-small"
		if path:
			root.get_texture().get_image().save_png(path.get_basename() + suffix + "-bottom.png")
		await _switch_option(board, ABOVE, false, true)
		_check(bar.global_position == pos and scroll.global_position.y == pos.y + bar.size.y, "倍率とバーを目盛りの上に移動")
		_check(scroll.scroll_vertical == 7 and is_equal_approx(line.global_position.x + roundf(line.pixel(board.time)), x), "表示位置を維持")
		var y := roundi(line.global_position.y + line.HEADER + line.row_height - 1)
		var img := root.get_texture().get_image()
		if path:
			img.save_png(path.get_basename() + suffix + ".png")
		print(extent, " ", x, " ", y, " ", img.get_pixel(x,y-2), " ", img.get_pixel(x,y))
		_check(img.get_pixel(x,y) == img.get_pixel(x-3,y) and img.get_pixel(x,y).r > 0.54, "横罫線が続く")
		_check(img.get_pixel(x,y-2).r > 0.49 and img.get_pixel(x+4,y-2) == img.get_pixel(x,y-2) and img.get_pixel(x+5,y-2).r < 0.3, "1コマ5px")
		board.seek(60.8 / 60.0)
		await _settle()
		var between := root.get_texture().get_image()
		_check(between.get_pixel(x, y-2) == img.get_pixel(x, y-2) and between.get_pixel(x+5, y-2).r < 0.3, "コマ途中も同じ範囲")
		board.seek(1.0)
		await _switch_option(board, WIDE, true, false)
		img = root.get_texture().get_image()
		_check(img.get_pixel(x,y-2).r > 0.69 and img.get_pixel(x+1,y-2).r < 0.3, "1px表示")
		await _switch_option(board, WIDE, false, false)
		await _switch_option(board, ABOVE, true, false)
		_check(line.frame_cursor_wide and bar.global_position == original and scroll.global_position == pos, "上下復帰")
		_check(board.shot == before and board.get_edit_history().position == history and board.time == 1.0, "作品と履歴を維持")
	board.free()
	print("横バーとカーソル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
