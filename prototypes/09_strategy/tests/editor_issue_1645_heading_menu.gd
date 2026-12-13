extends "res://tests/editor_issue_1645_ruler_menu.gd"

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","name":"到着","layer":1,"start":0.0,"end":4.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","name":"出発","layer":1,"start":4.0,"end":8.0,"properties":{"text":"舟を出そう"}},
			{"id":"c","kind":"text","name":"対岸","layer":2,"start":4.0,"end":9.0,"properties":{"text":"対岸"}}]})
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		var line := board._timeline
		var point := Vector2(36, line.HEADER + line.row_height * 0.5)
		await _right(line, point)
		var menu := board.find_child("StoryLayerMenu", true, false) as PopupMenu
		_check(menu.visible and menu.item_count == 16, "通常メニューの件数")
		_check(menu.is_item_checked(1) and not menu.is_item_checked(0), "表示中・鍵なし")
		_check(menu.get_item_text(9) == "レイヤーの表示" and _sub(menu, "オプション") != null, "段高と共通項目")
		menu.position = Vector2i(80, 360)
		await _settle()
		menu.set_focused_item(9)
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		var sizes := menu.get_node(menu.get_item_submenu(9)) as PopupMenu
		_check(sizes.visible and sizes.is_item_checked(1), "右キーで中を確認")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		sizes.index_pressed.emit(0)
		_check(line.row_height == 48, "大")
		sizes.hide()
		menu.index_pressed.emit(1)
		_check(board._preview_hidden_ids.has("a") and board._preview_hidden_ids.has("b") and not board._preview_hidden_ids.has("c"), "同段全体を隠す")
		menu.index_pressed.emit(4)
		_check(board._preview_hidden_ids == {"c": true}, "他段だけを隠す")
		menu.index_pressed.emit(0)
		_check(board.shot.tracks[0].locked and board.shot.tracks[1].locked, "同段を施錠")
		menu.hide()
		await _settle()
		board.shot.tracks[0].locked = false
		await _right(line, point)
		menu = board.find_child("StoryLayerMenu", true, false)
		_check(menu.is_item_checked(0) and menu.is_item_disabled(3) and menu.is_item_disabled(7), "一部施錠で改名と削除を防ぐ")
		menu.index_pressed.emit(0)
		menu.hide()
		await _settle()
		_check(not board.shot.tracks[1].locked, "混在から一括解錠")
		board._layer_panel.follow = true
		await _right(line, Vector2(36, line.HEADER + line.row_height * 1.5))
		menu = board.find_child("StoryLayerMenu", true, false)
		menu.index_pressed.emit(2)
		menu.hide()
		await _settle()
		_check(board._layer_panel.is_visible_in_tree() and board._layer_panel.target == 2, "指定段の設定を開く")
		board.free()
	print("段名メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
