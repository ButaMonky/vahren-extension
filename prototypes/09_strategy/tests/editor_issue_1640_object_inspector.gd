# 選択した帯の表示と折りたたみ、別窓での操作を確認する。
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


# オブジェクト設定の上端と各見出しを確認する。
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
	var panel := board._inspector
	var layout := board._panel_layout
	var original := board.shot.duplicate(true)
	var body := board.find_child("TextBody", true, false) as TextEdit
	var x := board.find_child("StoryPropertyLabel_x", true, false) as Button
	_check(panel.master.text.contains("テキスト") and panel.master.text.contains("標準描画"), "見出し")
	_check(x.is_visible_in_tree() and body.is_visible_in_tree(), "個別の設定")
	_check(panel.duration == 2.0 and panel.strip.is_visible_in_tree(), "選択した帯の長さ")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = panel.strip.get_global_rect().get_center()
	root.push_input(click, true)
	click = click.duplicate()
	click.pressed = false
	root.push_input(click, true)
	await _settle()
	_check(absf(board.time - 1.0) < 0.01 and is_equal_approx(panel.elapsed, board.time), "時間バー中央をクリック")
	panel.groups.drawing.button.pressed.emit()
	await _settle()
	_check(not x.is_visible_in_tree() and body.is_visible_in_tree(), "描画だけ閉じる")
	panel.master.pressed.emit()
	_check(not body.is_visible_in_tree(), "全体を閉じる")
	panel.master.pressed.emit()
	_check(not x.is_visible_in_tree() and body.is_visible_in_tree(), "開閉状態を復元")
	panel.groups.drawing.button.pressed.emit()
	panel.groups.object.button.pressed.emit()
	_check(x.is_visible_in_tree() and not body.is_visible_in_tree(), "テキストだけ閉じる")
	panel.groups.object.button.pressed.emit()
	panel.enabled.pressed.emit()
	_check(board._preview_hidden_ids.has(board._current().id), "対象の下見を解除")
	panel.enabled.pressed.emit()
	_check(board.shot == original and board._preview_hidden_ids.is_empty(), "下見だけ復元")
	var menu := panel._effects_menu()
	_check(menu.item_count == 15 and menu.get_item_text(1) == "クリッピング", "実機の追加メニュー")
	menu.free()
	var scroll := board._inspector.contents
	# 本文が画面に収まる配置でもスクロールを発生させる。
	var original_min := body.custom_minimum_size
	body.custom_minimum_size.y = scroll.size.y + 100
	await _settle()
	var top := panel.strip.global_position
	scroll.scroll_vertical = 500
	await _settle()
	print("スクロール ", scroll.scroll_vertical, " 上端 ", top, " → ", panel.strip.global_position)
	_check(scroll.scroll_vertical > 0 and panel.strip.global_position == top, "上端を固定")
	scroll.scroll_vertical = 0
	body.custom_minimum_size = original_min
	await _settle()
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	layout._detach("inspector")
	await _settle()
	_check(panel.get_window() != root and panel.strip.get_window() == body.get_window(), "時間表示と本文を一緒に分離")
	panel.effects.pressed.emit()
	await _settle()
	var popup := panel.get_window().get_node_or_null("StoryInspectorMenu") as PopupMenu
	_check(popup != null and popup.visible, "分離した窓で追加メニュー")
	if popup:
		popup.hide()
	await _settle()
	layout._integrate("inspector")
	await _settle()
	click.position = panel.strip.size - Vector2(1, 10)
	click.pressed = true
	panel._scrub(click)
	_check(is_equal_approx(board.time, 119.0 / 60.0), "右端は最終コマ")
	board.seek(0)
	panel.enabled.pressed.emit()
	board.add_short_text()
	await _settle()
	_check(panel.enabled.button_pressed, "別の帯に前の非表示を引き継がない")
	board.select_track(0)
	_check(not panel.enabled.button_pressed, "元の帯の非表示を復元")
	var optional := Label.new()
	board._fields.add_child(optional)
	optional.hide()
	panel.master.pressed.emit()
	panel.master.pressed.emit()
	_check(not optional.visible, "個別に隠した欄を復活させない")
	optional.show()
	panel.master.pressed.emit()
	_check(not optional.is_visible_in_tree(), "後から表示した欄もまとめて隠す")
	board.select_track(-1)
	await _settle()
	_check(panel.master == null and panel.effects.disabled and panel.duration == 0, "選択解除")
	board.free()
	print("オブジェクト設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
