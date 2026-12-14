extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "gate", "kind": "text", "layer": 100, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
	await _settle()
	var line := board._timeline
	var scroll := board._timeline_scroll
	var bar := board.find_child("StoryMainMenu", true, false)
	var zoom := _sub((bar.get_child(2) as MenuButton).get_popup(), "レイヤー編集の拡大表示")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		scroll.scroll_vertical = 93 * 32
		await _settle()
		for steps in [[48], [32], [24], [32], [48, 32], [24, 32], [48, 32, 24], [32]]:
			for height: int in steps:
				_choose(zoom, "レイヤーの縦幅を大きく" if height > line.row_height else "レイヤーの縦幅を小さく")
			await _settle()
			print(extent, " ", steps, " 先頭 ", scroll.scroll_vertical / line.row_height + 1)
			_check(line.row_height == steps.back() and scroll.scroll_vertical == 93 * steps.back(), "縦幅変更でLayer94を維持 " + str(steps))
			if path and extent.x == 1920 and steps == [24]:
				root.get_texture().get_image().save_png(path)
		_check(board.shot == before, "作品を維持")
	await _check_scene_change(board, zoom)
	board.free()
	print("縦幅変更の先頭 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 親子とも十分な段数を用意し、下端での丸めと切り替え時の予約漏れを区別する。
func _check_scene_change(board: Board, zoom: PopupMenu) -> void:
	var last := {"id": "last", "kind": "text", "layer": 100, "start": 1.0, "end": 4.0, "properties": {"text": "末尾"}}
	var child := {"duration": 8.0, "layer_order": "free", "tracks": [last.duplicate(true)]}
	var gate := {"id": "gate", "kind": Board.Cuts.COMPOSITION, "layer": 17, "start": 0.0, "end": 8.0, "shot": child}
	var model := {"duration": 8.0, "layer_order": "free", "tracks": [gate, last]}
	board.edit_shot(model)
	board.select_track(0)
	board.seek(2.25)
	await _settle()
	var before := model.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var line := board._timeline
	var scroll := board._timeline_scroll
	var links := scroll.sort_children.get_connections().size()
	scroll.scroll_vertical = 15 * 32
	_check(scroll.scroll_vertical == 480 and line.row_height == 32, "親の先頭は16段目")
	_choose(zoom, "レイヤーの縦幅を大きく")
	board._navigation.enter(board, gate)
	await _settle()
	_check(is_same(board.shot, child) and line.row_height == 48 and scroll.scroll_vertical == 0, "親の縦幅復元を子に適用しない")

	# 同じ子へ戻ると作品の参照は同じになる。古い予約は退出時に破棄しておく。
	scroll.scroll_vertical = 15 * 48
	_check(scroll.scroll_vertical == 720, "子の先頭は16段目")
	_choose(zoom, "レイヤーの縦幅を小さく")
	board._navigation.back_to(board, 0)
	_check(is_same(board.shot, model) and board.selected == 0 and board.time == 2.25 and board.get_edit_history() == history, "親の選択・時刻・履歴を維持")
	board._navigation.enter(board, gate)
	await _settle()
	_check(is_same(board.shot, child) and line.row_height == 32 and scroll.scroll_vertical == 0, "同じ子に即再入しても先頭は1段目")

	# 同じシーンでのフォーカス離脱は復元を妨げない。
	line.grab_focus()
	scroll.scroll_vertical = 15 * 32
	_check(line.has_focus() and scroll.scroll_vertical == 480, "子でレイヤー編集にフォーカス")
	_choose(zoom, "レイヤーの縦幅を大きく")
	line.release_focus()
	await _settle()
	_check(not line.has_focus() and line.row_height == 48 and scroll.scroll_vertical == 720, "フォーカス離脱後も16段目を維持")
	_check(scroll.sort_children.get_connections().size() == links, "縦幅復元の接続を残さない")
	_check(model == before and not board.is_edit_dirty() and board.get_edit_history().labels.is_empty(), "親子の作品と子の履歴を維持")
