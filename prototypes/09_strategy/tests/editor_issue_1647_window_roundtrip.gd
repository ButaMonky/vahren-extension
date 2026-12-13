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
		await _action(board, id, DETACH)
		var win := _detached(board, id, panel)
		if not win:
			continue
		_check(win.title == Layout.TITLES[id], id + " の別窓見出し")
		var placement := PopupMenu.new()
		board._panel_layout._fill_placement(placement, id)
		_check(placement.item_count == 3 and _index(placement, INTEGRATE) == 0
			and placement.is_item_separator(1) and _index(placement, "ウィンドウを閉じる") == 2,
			id + " の別窓は統合と閉じるのみ")
		placement.free()
		if id == "color":
			win.size = Vector2i(316, 420)
			await _settle()
			_check(win.size.x == 316, "色設定を初期幅より狭くできる")
		var rect := Rect2i(win.position, win.size)
		if id == "color" and root.size.x == 1920:
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				win.get_texture().get_image().save_png(path)
		await _action(board, id, "ウィンドウを閉じる")
		menu.about_to_popup.emit()
		_check(not win.visible and not menu.is_item_checked(index), id + " を閉じる")
		menu.id_pressed.emit(menu.get_item_id(index))
		await _settle()
		menu.about_to_popup.emit()
		_check(win.visible and panel.get_window() == win and _shown(panel)
			and menu.is_item_checked(index), id + " を同じ窓で再表示")
		_check(rect == Rect2i(win.position, win.size), id + " の場所と大きさ")
		await _action(board, id, INTEGRATE)
		_check(panel.get_window() == root and _shown(panel), id + " を親に統合")
		if id == "color":
			await _action(board, id, DETACH)
			win = _detached(board, id, panel)
			_check(win != null and win.size == rect.size, "色設定の再分離で手動の窓サイズを維持")
			await _action(board, id, INTEGRATE)
		if not opened:
			menu.id_pressed.emit(menu.get_item_id(index))
			await _settle()
	_check(board.shot == original, "配置操作で台本を変えない")
