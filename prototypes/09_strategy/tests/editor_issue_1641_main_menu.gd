# 上部メニュー5組と編集操作の接続を確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# メニューに接続した既存の操作を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var labels := ["ファイル", "編集", "表示", "設定", "その他"]
	_check(bar.get_child_count() == labels.size(), "上部5組")
	for i in labels.size():
		var button := bar.get_child(i) as MenuButton
		_check(button.text == labels[i] and button.get_popup().item_count > 0, labels[i])
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var move := edit.get_node(edit.get_item_submenu(0)) as PopupMenu
	_check(move.item_count == 23 and move.get_item_text(0) == "次のフレームに移動", "移動メニュー")
	_check(view.get_item_text(0) == "レイアウト" and view.get_item_text(view.item_count - 1) == "プレビュー再生", "表示の順序")
	_choose(move, "次のフレームに移動")
	_check(is_equal_approx(board.time, 1.0 / 60), "一コマ")
	_choose(move, "先頭のフレームに移動")
	_check(is_zero_approx(board.time), "先頭")
	edit.about_to_popup.emit()
	_check(edit.is_item_disabled(_index(edit, "オブジェクトを貼り付け")), "コピー前の貼り付け")
	_choose(edit, "オブジェクトをコピー")
	edit.about_to_popup.emit()
	_check(not edit.is_item_disabled(_index(edit, "オブジェクトを貼り付け")), "コピー後の貼り付け")
	board.seek(3.0)
	_choose(edit, "オブジェクトを貼り付け")
	_check(board.shot.tracks.size() == 2, "コピーと貼り付け")
	_choose(edit, "元に戻す")
	_check(board.shot.tracks.size() == 1, "元に戻す")
	_choose(edit, "やり直し")
	_check(board.shot.tracks.size() == 2, "やり直し")
	_choose(view, "音声波形の表示")
	view.about_to_popup.emit()
	_check(not board._timeline.show_waveform and not view.is_item_checked(_index(view, "音声波形の表示")), "波形表示")
	_choose(view, "音声波形の表示")
	var zoom: PopupMenu
	for i in view.item_count:
		if view.get_item_text(i) == "レイヤー編集の拡大表示":
			zoom = view.get_node(view.get_item_submenu(i)) as PopupMenu
	_choose(zoom, "ズームイン(レイヤー)")
	_check(board._timeline._zoom > 1, "レイヤー編集拡大")
	_choose(zoom, "ズームアウト(レイヤー)")
	_check(is_equal_approx(board._timeline._zoom, 1.0), "レイヤー編集縮小")
	var scenes := board._panel_layout.VIEW_IDS.find("scenes")
	view.id_pressed.emit(scenes)
	await _settle()
	_check(board._scenes.is_visible_in_tree(), "シーンリスト表示")
	board.seek(3.75)
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _settle()
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var edges := [0, 73, 131, 189, 247, 315]
		var exact: bool = bar.get_child(0).get_theme_font("font").get_font_name() == "Yu Gothic UI"
		print("上部 ", extent, " ", bar.size, " ", scale)
		for i in labels.size():
			var button := bar.get_child(i) as MenuButton
			var rect := button.get_rect()
			if exact:
				_check(rect.position.x == edges[i] and rect.end.x == edges[i + 1] and rect.size.y == 29, labels[i] + "の実寸")
			var area := Rect2i(button.global_position * scale, rect.size * scale)
			var ink := Rect2i()
			for y in range(area.position.y, area.end.y):
				for x in range(area.position.x, area.end.x):
					var color := pixels.get_pixel(x, y)
					if maxf(color.r, maxf(color.g, color.b)) < 0.55:
						var dot := Rect2i(x, y, 1, 1)
						ink = ink.merge(dot) if ink.has_area() else dot
			print(labels[i], " ", rect, " ", ink)
			_check(ink.has_area() and area.grow(-1).encloses(ink), labels[i] + "の文字と余白")
		if extent.x == 1920:
			_check(pixels.get_pixel(400, int(bar.size.y) - 1) == Color("f2f2f2"), "右端へ続く下辺")
		elif not capture.is_empty():
			pixels.save_png(capture.get_basename() + "-small.png")
	# 実際の表示ボタンを開き、押下中も明るい背景に黒の字が残るか調べる。
	var target := bar.get_child(2) as MenuButton
	var point := target.get_global_rect().get_center()
	var move_to := InputEventMouseMotion.new()
	move_to.position = point
	move_to.global_position = point
	root.push_input(move_to, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
	await _settle()
	_check(view.visible and target.button_pressed, "表示メニューをクリックして展開")
	_check(target.get_theme_color("font_hover_pressed_color") == Color.BLACK, "展開中のホバー文字色")
	view.hide()
	board.free()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _check_first_frame()
		await _check_last_frame()
	print("上部メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 表示された項目を名前で探し、項目番号の変化に依存しない。
func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


# 無効な項目を直接実行して成功させない。
func _choose(menu: PopupMenu, label: String) -> void:
	menu.about_to_popup.emit()
	var i := _index(menu, label)
	if i < 0 or menu.is_item_disabled(i):
		_check(false, "選択できない " + label)
		return
	menu.index_pressed.emit(i)


# 先頭への移動は、再生中でも既定のHomeと同じ位置で止まる。通常の停止は元の位置へ戻る。
func _check_first_frame() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[{"id":"one", "kind":"text",
		"layer":1, "start":0.0, "end":8.0, "properties":{"text":"字幕"}}]})
	board.select_track(0)
	await _settle()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var move := edit.get_item_submenu_node(_index(edit, "移動"))
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var preview := view.get_item_submenu_node(_index(view, "プレビュー再生"))
	var row := board._preview_row
	for route: String in ["通常停止", "停止中のメニュー", "再生中のHome", "再生中のメニュー"]:
		board.seek(2.25)
		board._timeline.grab_focus()
		await _settle()
		_check(board._timeline.has_focus() and not board._playing and board.time == 2.25, route + " 開始位置")
		if route != "停止中のメニュー":
			_choose(preview, "プレビュー再生・一時停止")
			await _settle()
			_check(board._playing and board.time > 2.25 and not row.stop.disabled, route + " 再生開始")
		if route == "通常停止":
			row.stop.pressed.emit()
			_check(not board._playing and board.time == 2.25, "通常停止なら再生開始位置へ戻る")
			continue
		if route == "再生中のHome":
			for down in [true, false]:
				var key := InputEventKey.new()
				key.keycode = KEY_HOME
				key.pressed = down
				root.push_input(key, true)
		else:
			_choose(move, "先頭のフレームに移動")
		_check(board.time == 0.0 and board._status.left.ends_with("1 / 480"), route + " 先頭に移動")
		await _settle()
		_check(not board._playing and row.stop.disabled and board.time == 0.0
			and row.clock.text == "00:00:00.00" and board._status.left.ends_with("1 / 480"), route + " 先頭を維持")
		if not row.stop.disabled:
			row.stop.pressed.emit()
		_check(board.time == 0.0 and board.selected == 0 and board.shot == original
			and board.get_edit_history() == history and not board.is_edit_dirty(), route + " 旧位置に戻らず作品・履歴を維持")
	board.free()


func _check_last_frame() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[{"id":"one", "kind":"text",
		"layer":1, "start":0.0, "end":8.0, "properties":{"text":"tail frame"}}]})
	board.select_track(0)
	await _settle()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var move := edit.get_item_submenu_node(_index(edit, "移動"))
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var preview := view.get_item_submenu_node(_index(view, "プレビュー再生"))
	var row := board._preview_row
	var last := 479.0 / 60.0
	for route: String in ["stop", "stopped menu", "End key", "playing menu"]:
		board.seek(2.25)
		board._timeline.grab_focus()
		await _settle()
		_check(board._timeline.has_focus() and not board._playing and board.time == 2.25, route + " start")
		if route != "stopped menu":
			_choose(preview, "プレビュー再生・一時停止")
			await _settle()
			_check(board._playing and board.time > 2.25 and not row.stop.disabled, route + " playing")
		if route == "stop":
			row.stop.pressed.emit()
			_check(not board._playing and board.time == 2.25, "normal stop returns to start")
			continue
		if route == "End key":
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = KEY_END
				event.pressed = down
				root.push_input(event, true)
			_check(not board._playing and board.time == 8.0, "End key still seeks the scene boundary")
			continue
		_choose(move, "最後のフレームに移動")
		_check(is_equal_approx(board.time, last), route + " exact final displayed frame")
		print("TAIL1641 size=%s route=%s time=%0.6f playing=%s stop.disabled=%s" % [root.size, route, board.time, board._playing, row.stop.disabled])
		_check(not board._playing and row.stop.disabled, route + " paused immediately")
		if not row.stop.disabled:
			row.stop.pressed.emit()
		await _settle()
		print("TAIL1641 size=%s route=%s after stop=%0.6f" % [root.size, route, board.time])
		_check(is_equal_approx(board.time, last) and board.selected == 0 and board.shot == original
			and board.get_edit_history() == history and not board.is_edit_dirty(), route + " position/data/history stay")
	board.free()
