extends "res://tests/editor_issue_1645_layer_pan.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "gate", "kind": "text", "layer": 101, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
	line = board._timeline
	var scroll := board._timeline_scroll
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	await _settle()
	for step: int in [32, 48, 24]:
		line._view_drag._set_height(line, step, 0)
		await _settle()
		if fmod(scroll.size.y - line.HEADER, step) == 0:
			scroll.custom_minimum_size.y = scroll.size.y + 13
			await _settle()
		scroll.scroll_vertical = 99999
		await _settle()
		var limit := scroll.scroll_vertical
		print("行高 ", line.row_height, " 表示高 ", scroll.size.y, " 下端 ", limit)
		_check(line.row_height == step and fmod(scroll.size.y - line.HEADER, step) != 0, "端数のある表示")
		_check(limit > 0 and limit % step == 0, "最下部で先頭段を揃える")
		var top := Vector2(130, limit + line.HEADER + 1)
		_check(line._row_at(top) == line._row_at(top + Vector2(0, step - 2)), "先頭段の上下は同じ行")
		if step == 32 and path:
			root.get_texture().get_image().save_png(path)
		await _pan(Vector2(410, 95), Vector2(0, step))
		_check(scroll.scroll_vertical == limit - step, "下端から一段戻る")
		scroll.scroll_vertical = 0
		board._reveal_track(0)
		await _settle()
		var bottom: float = line.HEADER + 101 * step - scroll.scroll_vertical
		_check(scroll.scroll_vertical % step == 0 and bottom <= scroll.size.y and bottom > scroll.size.y - step, "選択段を見せても先頭を揃える")
	var last: int = board.Layers.LAYER_HARD_MAX
	line._view_drag._set_height(line, 48, 0)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "gate", "kind": "text", "layer": last, "start": 1.0, "end": 4.0, "properties": {"text": "終"}}]})
	for h in [361, 363, 365, 367]:
		scroll.custom_minimum_size.y = h
		await _settle()
		scroll.scroll_vertical = 20000000
		await _settle()
		print("最終段 ", scroll.size.y, " 下端 ", scroll.scroll_vertical, " 高 ",line.custom_minimum_size.y)
		_check(scroll.size.y == h and scroll.scroll_vertical == (last - 6) * 48, "最終段の余白で先頭段がずれない")
	board.free()
	print("縦送りの先頭 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
