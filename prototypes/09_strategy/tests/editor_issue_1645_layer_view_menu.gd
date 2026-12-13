extends "res://tests/editor_issue_1641_main_menu.gd"


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


func _disabled(menu: PopupMenu, label: String) -> bool:
	menu.about_to_popup.emit()
	return menu.is_item_disabled(_index(menu, label))


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 3, "start": 1.0, "end": 3.0, "properties": {"text": "旅の途中"}},
		{"id": "b", "kind": "text", "layer": 4, "start": 3.0, "end": 6.0, "properties": {"text": "霧の渡し場"}},
		{"id": "lower", "kind": "text", "layer": 97, "start": 7.0, "end": 8.0, "properties": {"text": "下段"}}]})
	board.select_track(0)
	await _settle()
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var line := board._timeline
	var r := line.frame_range
	var scroll := board._timeline_scroll
	var bar := board.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var zoom := _sub(view, "レイヤー編集の拡大表示")
	var select := _sub(edit, "フレーム範囲選択")
	var move := _sub(edit, "移動")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		line.fit_view()
		scroll.scroll_vertical = 64
		await _settle()
		_check(_disabled(select, "フレーム範囲選択を解除") and not _disabled(move, "選択開始フレームに移動") and not _disabled(move, "選択終了フレームに移動"), "未選択時も移動可能")
		if path and extent.x == 1920:
			(bar.get_child(1) as MenuButton).show_popup()
			await _settle()
			edit.set_focused_item(_index(edit, "移動"))
			var key := InputEventKey.new()
			key.keycode = KEY_RIGHT
			key.pressed = true
			root.push_input(key, true)
			await create_timer(0.35).timeout
			await _settle()
			_check(move.visible, "移動メニューを開く")
			root.get_texture().get_image().save_png(path.get_basename() + "-move.png")
			edit.hide()
			await _settle()
		_choose(move, "選択終了フレームに移動")
		_check(is_equal_approx(board.time, 479.0 / 60) and r.anchor < 0, "未選択時は場面末尾")
		_choose(move, "選択開始フレームに移動")
		_check(board.time == 0.0 and r.anchor < 0, "未選択時は先頭")
		board.seek(2.0)
		_choose(select, "現在のフレームを選択開始フレームにする")
		_check(r.anchor == 479 and r.current == 120, "開始から最終コマ")
		board.seek(5.0)
		_choose(select, "現在のフレームを選択終了フレームにする")
		_check(r.anchor == 120 and r.current == 300, "終点の設定")
		_choose(zoom, "レイヤーの縦幅を大きく")
		await _settle()
		_check(line.row_height == 48 and scroll.scroll_vertical == 96, "行高大で先頭行維持")
		_check(_disabled(zoom, "レイヤーの縦幅を大きく"), "上限")
		if not path.is_empty():
			var suffix := "" if extent.x == 1920 else "-small"
			root.get_texture().get_image().save_png(path.get_basename() + suffix + ".png")
			# 操作列の有無による比較用。製品の設定には触れない。
			var actions := board.find_child("StoryTimelineActions", true, false) as Control
			actions.hide()
			await _settle()
			root.get_texture().get_image().save_png(path.get_basename() + suffix + "-plain.png")
			actions.show()
			await _settle()
		line.set_scale_level(27)
		_choose(move, "選択開始フレームに移動")
		_check(board.time == 2.0 and line.pixel(board.time) >= line.LABELS, "拡大時に選択開始を表示")
		_choose(move, "選択終了フレームに移動")
		_check(board.time == 5.0 and line.pixel(board.time) < line.size.x, "拡大時に選択終了を表示")
		_choose(zoom, "レイヤーの縦幅を小さく")
		await _settle()
		_choose(zoom, "レイヤーの縦幅を小さく")
		await _settle()
		_check(line.row_height == 24 and scroll.scroll_vertical == 48, "行高小で先頭行維持")
		_check(_disabled(zoom, "レイヤーの縦幅を小さく"), "下限")
		_choose(zoom, "レイヤーの縦幅を大きく")
		_choose(select, "フレーム範囲選択を解除")
		_check(r.anchor == -1 and not _disabled(move, "選択終了フレームに移動") and _disabled(select, "フレーム範囲選択を解除"), "解除後も移動は有効")
		_choose(select, "現在のフレームを選択終了フレームにする")
		_check(r.anchor == 0 and r.current == 300, "終点を先に選択")
		board.seek(6.0)
		_choose(select, "現在のフレームを選択開始フレームにする")
		_check(r.anchor == 479 and r.current == 360, "終了を越えて開始指定すると末尾まで")
		_choose(move, "選択終了フレームに移動")
		_check(is_equal_approx(board.time, 479.0 / 60), "延長後の最後のコマへ")
		line.fit_view()
		await _settle()
		if not path.is_empty():
			var suffix := "-end" if extent.x == 1920 else "-end-small"
			root.get_texture().get_image().save_png(path.get_basename() + suffix + ".png")
		board.seek(2.0)
		_choose(select, "現在のフレームを選択終了フレームにする")
		_check(r.anchor == 0 and r.current == 120, "開始より前に終了指定すると先頭から")
		_choose(move, "選択開始フレームに移動")
		_check(is_zero_approx(board.time), "延長後の先頭へ")
		await _settle()
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-start.png")
		board.seek(2.0)
		_choose(select, "現在のフレームを選択開始フレームにする")
		_check(r.anchor == 120 and r.current == 120, "開始が終了に一致すると1コマ")
		_choose(select, "現在のフレームを選択終了フレームにする")
		_check(r.anchor == 120 and r.current == 120, "終了が開始に一致すると1コマ")
		_choose(select, "フレーム範囲選択を解除")
		await _settle()
		_check(board.shot == before and board.get_edit_history().position == history, "作品と履歴を維持")
	board.edit_shot({"duration": 10001.0 / 60, "layer_order": "free", "tracks": []})
	await _settle()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		line.set_scale_level(27)
		board.seek(5000.0 / 60)
		_choose(select, "現在のフレームを選択開始フレームにする")
		var steps := {"A": 5, "B": 60, "C": 1800, "D": 3600}
		for slot: String in steps:
			_choose(move, "カスタムフレーム次移動" + slot)
			_check(roundi(board.time * 60) == 5000 + steps[slot] and line.pixel(board.time) < line.size.x, "次 " + slot)
			_choose(move, "カスタムフレーム前移動" + slot)
			_check(roundi(board.time * 60) == 5000 and line.pixel(board.time) >= line.LABELS, "前 " + slot)
		_check(r.endpoint(line, true) == 5000 and r.endpoint(line, false) == 10000, "範囲を変えない")
		board.seek(0.0)
		_choose(move, "カスタムフレーム前移動A")
		_check(board.time == 0.0, "先頭で止まる")
		board.seek(9999.0 / 60)
		_choose(move, "カスタムフレーム次移動B")
		_check(roundi(board.time * 60) == 10000, "最終フレームで止まる")
		_choose(select, "フレーム範囲選択を解除")
	board.free()
	print("レイヤー表示メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
