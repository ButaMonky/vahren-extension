# 末尾から段名を上へ動かしたときの仮表示と解放先を確認する。
# 途中で再配置を待ち、同じ画面座標で離す。
extends "res://tests/editor_issue_1645_layer_edge_scroll.gd"


# 画面なしでもスクロールの再配置まで待つ。
func _settle() -> void:
	for tick in 4:
		await process_frame


# 末尾の段を上に運び、取消と確定の両方を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := board._timeline_scroll
	line = board._timeline
	scroll.custom_minimum_size.y = 321
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
			{"id": "gate", "kind": "text", "layer": 100, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		scroll.scroll_vertical = 99999
		await _settle()
		var top := scroll.scroll_vertical
		var history: int = board.get_edit_history().position
		var origin := Vector2(45, line.HEADER + 16 + 99 * 32 - top)
		var target := Vector2(45, line.HEADER + 16)
		_check(top == 94 * 32 and line.rows.size() == 103, "95～103段を表示")
		for cancel in [true, false]:
			_mouse(origin, true, MOUSE_BUTTON_LEFT)
			await _drag(target)
			print(extent, " 仮移動 ", line._order_target, " 先頭 ", scroll.scroll_vertical / 32.0 + 1)
			_check(line._order_drag and line._order_target == 95, "仮移動先95")
			_check(scroll.scroll_vertical == top and line.rows.size() == 103, "表示位置を維持")
			if cancel:
				var esc := InputEventKey.new()
				esc.keycode = KEY_ESCAPE
				esc.pressed = true
				root.push_input(esc, true)
			_mouse(target, false, MOUSE_BUTTON_LEFT)
			await _settle()
			if cancel:
				_check(scroll.scroll_vertical == top and board.shot.tracks[0].layer == 100, "取消で位置を維持")
				_check(board.get_edit_history().position == history, "取消で履歴なし")
				scroll.scroll_vertical = top
				await _settle()
		print("確定 ", board.shot.tracks[0].layer)
		_check(board.shot.tracks[0].layer == 95 and line.rows.size() == 98, "解放時に95へ移動して縮小")
		_check(board.get_edit_history().position == history + 1, "確定は1回")
		board.undo_edit()
		await _settle()
		_check(board.shot.tracks[0].layer == 100 and line.rows.size() == 103, "元に戻す")
	board.free()
	print("段名スクロール 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
