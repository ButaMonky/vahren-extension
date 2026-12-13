extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const Blank := preload("res://scripts/strategy/cutscene_blank_menu.gd")


func _tree(menu: PopupMenu) -> Array:
	var result := []
	for i in menu.item_count:
		var sub := menu.get_item_submenu(i)
		result.append([menu.get_item_text(i), menu.is_item_disabled(i), [] if sub.is_empty() else _tree(menu.get_node(sub))])
	return result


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
			{"id": "later", "kind": "text", "layer": 3, "start": 2.0, "end": 5.0, "properties": {"text": "夜明け"}}]})
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		for branch: String in [Blank.FILTER, Blank.MEDIA]:
			board._timeline._focus_layer(3)
			board.seek(22.4 / 60)
			var command := "現在のフレームに" + branch
			_check(not _disabled(edit, command), command)
			_choose(edit, command)
			await _settle()
			var popup := board.find_child("StoryCurrentAddMenu", true, false) as PopupMenu
			_check(popup != null and popup.visible, "編集から一覧を開く")
			if not popup:
				continue
			var blank := Blank.build(board, 3, 22.0 / 60, true)
			_check(_tree(popup) == _tree(_sub(blank, branch)), "右クリックと同じ階層と有効状態")
			blank.free()
			if branch == Blank.MEDIA:
				popup.position = Vector2i(120, 120)
				popup.set_focused_item(_index(popup, "テキスト"))
				await _settle()
				if path:
					root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
				_choose(popup, "テキスト")
			popup.hide()
			await _settle()
			_check(not board.find_child("StoryCurrentAddMenu", true, false), "閉じて解放")
			if branch == Blank.MEDIA:
				var added := board._current()
				_check(added.layer == 3 and is_equal_approx(added.start, 22.0 / 60) and added.end == 2.0, "現在の段とフレームから次の帯まで")
				_check(board.undo_edit() and board.shot.tracks.size() == 1, "一度で元に戻す")
		board._timeline._focus_layer(3)
		board.seek(3.0)
		_choose(edit, "現在のフレームに" + Blank.MEDIA)
		await _settle()
		var occupied := board.find_child("StoryCurrentAddMenu", true, false) as PopupMenu
		_check(occupied != null and _disabled(occupied, "テキスト"), "帯に重ねて追加しない")
		board.free()
	print("現在位置追加 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
