# 全18枚について「表示」と別窓の状態を照合する。
extends "res://tests/editor_issue_1631_panel_windows.gd"

const Layout := preload("res://scripts/strategy/cutscene_panel_layout.gd")


func _exercise(board: Board) -> void:
	var view := board.find_child("StoryPanelView", true, false) as MenuButton
	var original := board.shot.duplicate(true)
	_check(Layout.VIEW_IDS.size() == 18, "通常14枚とメディア4枚")
	for id: String in Layout.VIEW_IDS:
		var menu := view.get_popup()
		if id.begins_with("media"):
			menu = _submenu(menu, "メディアエクスプローラー")
		# 「レイアウト」の子メニューとレイヤー編集は番号が重なる。
		var index := _index(menu, Layout.TITLES[id])
		if id.begins_with("media"):
			index = menu.get_item_index(Layout.VIEW_IDS.find(id))
		if not _check(index >= 0 and menu.is_item_checkable(index), id + " の表示項目"):
			continue
		menu.about_to_popup.emit()
		var opened := menu.is_item_checked(index)
		if not opened:
			menu.id_pressed.emit(menu.get_item_id(index))
			await _settle()
		var panel: Control = board._panel_layout._panels[id]
		_check(panel.get_window() == root and _shown(panel), id + " を親に表示")
		await _context(board, id, DETACH)
		var win := _detached(board, id, panel)
		if not win:
			continue
		var expected := str(Layout.TITLES[id])
		match id:
			"layer":
				_check(win.title == "Layer%d" % panel.target, "分離直後の対象段")
				panel.show_layer(7)
				_check(win.title == "Layer7", "表示中の段変更に追従")
				panel.show_layer(1)
				expected = "Layer1"
			"player":
				expected = "Root"
				board.shot.scene_name = "渡し場"
				panel.sync_frame()
				_check(win.title == "渡し場", "シーン名変更に追従")
				board.shot.erase("scene_name")
				panel.sync_frame()
			"text": expected = "テキスト編集 [テキスト]"
			"color": expected = panel.title.text.strip_edges()
			"curve": expected = "時間制御"
		_check(win.title == expected, id + " の別窓見出し " + win.title)
		_check(menu.get_item_text(index) == Layout.TITLES[id] or id.begins_with("media"), id + " 表示名は固定")
		if id == "color":
			win.size = Vector2i(316, 420)
			await _settle()
			_check(win.size.x == 316, "色設定を初期幅より狭くできる")
		var rect := Rect2i(win.position, win.size)
		if id == "color" and root.size.x == 1920:
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				win.get_texture().get_image().save_png(path)
		await _context(board, id, "ウィンドウを閉じる")
		menu.about_to_popup.emit()
		_check(not win.visible and not menu.is_item_checked(index), id + " を閉じる")
		menu.id_pressed.emit(menu.get_item_id(index))
		await _settle()
		menu.about_to_popup.emit()
		_check(win.visible and panel.get_window() == win and _shown(panel)
			and menu.is_item_checked(index), id + " を同じ窓で再表示")
		_check(rect == Rect2i(win.position, win.size), id + " の場所と大きさ")
		await _context(board, id, INTEGRATE)
		_check(panel.get_window() == root and _shown(panel), id + " を親に統合")
		if id == "color":
			await _context(board, id, DETACH)
			win = _detached(board, id, panel)
			_check(win != null and win.size == rect.size, "色設定の再分離で手動の窓サイズを維持")
			await _context(board, id, INTEGRATE)
		if not opened:
			menu.id_pressed.emit(menu.get_item_id(index))
			await _settle()
	_check(board.shot == original, "配置操作で台本を変えない")
	await _target_titles(board)


# 三枚を同時に分離し、選択中と解除後で対象が残らないか調べる。
func _target_titles(board: Board) -> void:
	var layout := board._panel_layout
	for id: String in ["color", "curve", "text"]:
		layout._set_open(id, true)
		layout._detach(id)
		await _settle()
	board._open_property_details("color")
	await _settle()
	var wins: Dictionary = layout._windows
	_check(wins.color.title == "テキスト [文字色]", "文字色に変更 " + wins.color.title)
	_check(wins.text.title == "テキスト編集 [テキスト]", "本文に連動")
	board._current().keys = {"x": [[0.0, 420.0, "curve", [0.1, 0.5, 0.9, 0.55]], [1.0, 710.0, "linear"]]}
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	_check(wins.curve.title.begins_with("テキスト [") and wins.curve.title.contains("X"), "曲線に連動 " + wins.curve.title)
	board.select_track(-1)
	await _settle()
	_check(wins.color.title == "色設定" and wins.curve.title == "時間制御"
		and wins.text.title == "テキスト編集", "解除時の三つの見出し")


# 本体・別窓それぞれに移動、右押下、解放を送り、実際に開いたメニューから選ぶ。
func _context(board: Board, id: String, label: String) -> void:
	var panel: Control = board._panel_layout._panels[id]
	var win := panel.get_window()
	var local := Vector2(12, 10)
	if id in ["timeline", "preview"]:
		local = panel.size * 0.5
	var point := panel.get_global_transform_with_canvas() * local
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	win.push_input(hover, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		win.push_input(event, true)
	await _settle()
	var menus: Array[PopupMenu] = []
	for node in win.find_children("*", "PopupMenu", true, false):
		if node.visible and node.get_parent().get_window() == win:
			menus.append(node)
	if _check(menus.size() == 1, id + " 右クリック " + label + " " + str(menus)):
		if win == root and id in ["timeline", "preview"]:
			var rect := Rect2i(menus[0].position, menus[0].size)
			_check(rect.grow(2).has_point(Vector2i(point)), id + " クリック位置に表示 " + str(rect, point))
		var index := _index(menus[0], "ウィンドウ配置")
		_check(index >= 0 and not menus[0].is_item_disabled(index), id + " の配置項目が有効")
		if id == "timeline" and win == root and root.size.x == 1920:
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				root.get_texture().get_image().save_png(path.get_basename() + "-context.png")
		var placement := _submenu(menus[0], "ウィンドウ配置")
		if _check(placement != null, id + " のウィンドウ配置 " + label):
			if win != root:
				_check(placement.item_count == 3 and _index(placement, INTEGRATE) == 0
					and placement.is_item_separator(1) and _index(placement, "ウィンドウを閉じる") == 2,
					id + " の別窓は統合と閉じるのみ")
			_choose(placement, label)
	for menu in menus:
		menu.hide()
	await _settle()
