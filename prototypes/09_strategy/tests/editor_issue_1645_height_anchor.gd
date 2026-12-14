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
	board.free()
	print("縦幅変更の先頭 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
