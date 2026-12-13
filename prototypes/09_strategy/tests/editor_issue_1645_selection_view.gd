extends "res://tests/editor_issue_1645_object_selection.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 5001.0 / 60, "layer_order": "free", "tracks": [
			_track("before", 1, 0, 22.0 / 60), _track("start", 2, 22.0 / 60, 61.0 / 60),
			_track("end", 3, 5.0 / 60, 23.0 / 60), _track("after", 4, 23.0 / 60, 61.0 / 60),
			_track("near", 5, 0, 101.0 / 60), _track("far", 20, 1.0 / 60, 51.0 / 60),
			_track("last", 25, 0, 5001.0 / 60)]})
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var multi := edit.get_node(edit.get_item_submenu(_index(edit, "オブジェクト複数選択"))) as PopupMenu
		var layers := edit.get_node(edit.get_item_submenu(_index(edit, "レイヤー操作"))) as PopupMenu
		board.select_track(-1)
		board.seek(22.0 / 60)
		await _settle()
		var line := board._timeline
		line.set_scale_level(18)
		line.scroll_to_time(5.0)
		line._focus_layer(3)
		board._timeline_scroll.scroll_vertical = int(10 * line.row_height)
		line.grab_focus()
		await _settle()
		var top := board._timeline_scroll.scroll_vertical
		_check(top > 0 and is_equal_approx(line._view_start, 5.0), "先頭300、縦送り済み")
		var before := board.shot.duplicate(true)
		for expected in ["last", "start", "end", "near", "far", "last", "start"]:
			_tab(expected == "last" and board.selected == -1)
			await _settle()
			_check(board._current().get("id") == expected, "未選択から逆順・循環 " + expected)
			_check(top == board._timeline_scroll.scroll_vertical and is_equal_approx(line._view_start, 5.0), "縦横維持")
			_check(board._layer_cursor == 3 and is_equal_approx(board.time, 22.0 / 60), "再生線と段カーソル維持")
		for command in ["現在のフレーム上にあるオブジェクトを選択", "全てのオブジェクトを選択"]:
			_choose(multi, command)
			await _settle()
			_check(board._band_selection.size() == (7 if command.begins_with("全て") else 5), command)
			_check(top == board._timeline_scroll.scroll_vertical and is_equal_approx(line._view_start, 5.0) and board._layer_cursor == 3, "一括選択の範囲維持")
		_check(board.shot == before, "選択で作品不変")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_choose(layers, "現在のレイヤーをロック")
		_check(board.shot.tracks[2].get("locked", false) and not board.shot.tracks[1].get("locked", false), "主選択ではなく元の段が鍵対象")
		board.edit_shot({"duration": 5001.0 / 60, "layer_order": "free", "tracks": [
			_track("top", 1, 0, 151.0 / 60), _track("clicked", 3, 0, 2), _track("outside", 25, 10.0 / 60, 5001.0 / 60)]})
		board.select_track(0)
		board.seek(22.0 / 60)
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		board._timeline_scroll.scroll_vertical = 0
		await _settle()
		var local := Vector2(line.pixel(36.0 / 60), line.HEADER + 2.5 * line.row_height)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			click.position = line.get_global_transform_with_canvas() * local
			click.global_position = click.position
			root.push_input(click, true)
		await _settle()
		_check(board._current().get("id") == "clicked", "Layer3の帯をクリック")
		_tab()
		await _settle()
		_check(board._current().get("id") == "outside" and board._layer_cursor == 3, "巡回でクリックした段を保つ")
		_choose(layers, "現在のレイヤーをロック")
		_check(board.shot.tracks[1].get("locked", false) and not board.shot.tracks[2].get("locked", false), "クリックした段をロック")
		board.free()
	print("選択時の表示維持 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
