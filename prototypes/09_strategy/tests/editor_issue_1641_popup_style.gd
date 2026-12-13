extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const AUX := "補助操作バーを表示"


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
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var view := bar.get_child(2) as MenuButton
		var other := (bar.get_child(4) as MenuButton).get_popup()
		var menu := view.get_popup()
		var suffix := "" if extent.x == 1920 else "-small"
		var before := board._panel_layout.size.y
		var height := board._timeline_area.size.y
		var history: int = board.get_edit_history().position
		_check(not board._transport_bar.visible and not board._timeline_actions.visible, "補助操作列は初期非表示")
		if path:
			root.get_texture().get_image().save_png(path.get_basename() + suffix + "-plain.png")
		view.show_popup()
		await _settle()
		menu.set_focused_item(0)
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		var sub := _sub(menu, "レイアウト")
		print("表示 ", extent, " ", menu.position, " ", menu.size, " 子 ", sub.position, " ", sub.size)
		_check(menu.size.x >= 356 and sub.size.x >= 245, "実機の表示幅を維持")
		_check(Rect2i(root.get_visible_rect()).encloses(Rect2i(sub.position, sub.size)), "子メニューも画面内")
		_check(menu.visible and sub.visible and menu.theme == sub.theme and menu.theme != null, "親子メニューのテーマを共有")
		_check(Rect2i(root.get_visible_rect()).encloses(Rect2i(menu.position, menu.size)), "表示メニュー全体が画面内")
		_check(menu.is_item_checked(_index(menu, "レイヤー編集")), "表示中のパネルにチェック")
		if path:
			root.get_texture().get_image().save_png(path.get_basename() + suffix + ".png")
		menu.hide()
		await _settle()
		_choose(other, AUX)
		await _settle()
		await _settle()
		other.about_to_popup.emit()
		_check(board._transport_bar.is_visible_in_tree() and board._timeline_actions.is_visible_in_tree() and other.is_item_checked(_index(other, AUX)), "その他から上下とも表示")
		print("操作バー ", board._transport_bar.size.y, " ", board._timeline_actions.size.y)
		_check(board._panel_layout.size.y < before and board._timeline_area.size.y < height, "閉じた分を使える")
		if path:
			root.get_texture().get_image().save_png(path.get_basename() + suffix + "-bars.png")
		_choose(other, AUX)
		await _settle()
		await _settle()
		_check(board._panel_layout.size.y == before and board._timeline_area.size.y == height, "再び隠すと面積を復元")
		_check(board.selected == 0 and board.time == 1.0 and board.get_edit_history().position == history, "時刻と選択・編集履歴を保持")
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		_choose(edit.get_node(edit.get_item_submenu(0)), "指定時間に移動")
		await _settle()
		var dialog := root.find_child("StorySeekDialog", true, false) as Window
		_check(dialog.visible and dialog.seconds.has_focus(), "移動窓の秒数欄にフォーカス")
		dialog.close_requested.emit()
		await _settle()
		_check(board.time == 1.0 and board._timeline_area.size.y == height, "キャンセル後も時刻と表示領域を維持")
		board.free()
	print("共通メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
