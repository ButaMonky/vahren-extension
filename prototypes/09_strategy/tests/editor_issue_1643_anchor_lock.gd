# 実機の鍵と編集メニューで同じアンカーの表示・入力が変わることを確かめる。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var panel := board._inspector
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	var menu_bar := board.find_child("StoryMainMenu", true, false)
	var menu := (menu_bar.get_child(1) as MenuButton).get_popup()
	var entry := menu.get_item_index(41220)
	if entry < 0:
		_check(false, "編集メニューのアンカー操作")
		quit(1)
		return
	var guide := board._object_guide
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _settle()
		var track := board._current()
		var before := board.shot.duplicate(true)
		var history := board.get_edit_history()
		var lock := panel.anchor_lock.get_global_rect()
		print(extent, " ", panel.title.get_global_rect(), " ", lock, " ", guide.selected)
		_check(panel.title.size == Vector2(296, 24), "見出しの寸法")
		_check(lock.has_point(panel.global_position + Vector2(260, 62)), "実機の鍵の位置")
		_check(guide.selected.has(track.id) and not panel.anchor_lock.button_pressed, "初期は操作枠あり")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _click(panel.global_position + Vector2(260, 62))
		menu.about_to_popup.emit()
		_check(panel.anchor_lock.button_pressed and menu.is_item_checked(entry), "鍵からメニューへ反映")
		_check(guide.selected.is_empty() and guide.items.is_empty(), "下見の枠と当たり判定を外す")
		_check(before == board.shot and history == board.get_edit_history(), "帯や編集履歴は変えない")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-locked.png")
		var row := board.find_child("StoryPropertyValue_x", true, false) as SpinBox
		var x := row.value
		row.value = x + 10
		await _settle()
		# #1644（#2459）：X欄は舞台の中央が0の表示なので、保存値は中央の分を足す。
		_check(board._current().properties.x == x + 10 + Board.Cuts.STAGE_SIZE.x * 0.5 and guide.selected.is_empty(), "数値は鍵を掛けたまま変更できる")
		menu.index_pressed.emit(entry)
		await _settle()
		_check(not panel.anchor_lock.button_pressed and guide.selected.has(track.id), "編集メニューから解除")
		menu.index_pressed.emit(entry)
		board.add_short_text()
		await _settle()
		_check(not panel.anchor_lock.button_pressed and guide.selected.has(board._current().id), "別の帯に影響しない")
		board.select_track(0)
		await _settle()
		_check(panel.anchor_lock.button_pressed and not guide.selected.has(track.id), "再選択で鍵を復元")
		var other_id: String = board.shot.tracks[1].id
		board._band_selection[other_id] = true
		board._sync_object_guide(board._current())
		_check(guide.selected == PackedStringArray([other_id]), "主選択だけをロックしても他の操作枠は残る")
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		_check(not panel.anchor_lock.button_pressed and guide.selected.has(board._current().id), "別の場面で同じIDを再利用できる")
	board.select_track(-1)
	menu.about_to_popup.emit()
	_check(menu.is_item_disabled(entry), "未選択で無効")
	board.free()
	print("アンカー操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
