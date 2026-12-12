# オブジェクト設定上端の時間と小ボタンの実画素を確認する。
extends "res://tests/editor_issue_1640_object_inspector.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(1.0)
	await _settle()
	var panel := board._inspector
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	_check(panel.size.x == 316, "実機の幅316")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _settle()
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var origin := panel.global_position
		var list := panel.presets.get_global_rect()
		var plus := panel.effects.get_global_rect()
		print(extent, " ", origin, " ", panel.size, " ", list, " ", plus)
		_check(plus.size == Vector2(24, 24) and list.size == plus.size, "24px角")
		_check(plus.position.x - list.end.x == 6 and plus.position.y == origin.y + 12, "上下余白と間隔")
		_check(plus.end.x == origin.x + panel.size.x - 26, "右余白とスクロール欄")
		_check(image.get_pixelv(Vector2i(plus.get_center() * scale)) == Color.WHITE, "追加の白い十字")
		_check(image.get_pixelv(Vector2i((origin + Vector2(20, 14)) * scale)) == Color("202020"), "青帯上の背景")
		var a := image.get_pixelv(Vector2i((origin + Vector2(24, 25)) * scale))
		var b := image.get_pixelv(Vector2i((list.position + Vector2(-24, 13)) * scale))
		_check(a.b > b.b and b.b > 0.7, "青帯の左右の濃さ")
		var middle := Vector2i((origin + Vector2(118, 24)) * scale)
		var red := 0
		for dx in range(-2, 3):
			if image.get_pixel(middle.x + dx, middle.y) == Color("b53245"):
				red += 1
		_check(red == 1, "再生線が1画素見える")
		if extent.x == 1920:
			var base := Vector2i(origin)
			for x in [12, 223]:
				_check(image.get_pixelv(base + Vector2i(x, 24)) == Color("909090"), "時間帯の端")
			_check(image.get_pixelv(base + Vector2i(118, 24)) == Color("b53245"), "再生線")
			for x in [236, 266]:
				_check(image.get_pixelv(base + Vector2i(x, 12)) == Color("909090"), "ボタン左上")
			for x in [12, 223]:
				await _click(origin + Vector2(x, 24))
				var expected := 0.0 if x == 12 else 119.0 / 60.0
				_check(is_equal_approx(board.time, expected), "時間帯の端をクリック")
			board.seek(1.0)
			for button: Button in [panel.presets, panel.effects]:
				await _click(button.get_global_rect().get_center())
				var menu := board._panel_layout.get_node_or_null("StoryInspectorMenu") as PopupMenu
				_check(menu != null and menu.visible and menu.item_count > 0, "小ボタンで開く " + button.tooltip_text)
				if menu:
					menu.hide()
					await _settle()
			var motion := InputEventMouseMotion.new()
			motion.position = origin + Vector2(3, 25)
			motion.global_position = motion.position
			root.push_input(motion, true)
			panel.open_context()
			await _settle()
			var popup := board._panel_layout.get_node_or_null("StoryInspectorMenu") as PopupMenu
			_check(popup != null and popup.visible, "上端余白でも時間メニュー")
			if popup:
				popup.hide()
				await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			image.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
	board.select_track(-1)
	await _settle()
	_check(panel.presets.disabled and panel.effects.disabled, "選択解除で無効化")
	board.free()
	print("設定上端 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 親画面からボタンを押し、実際の当たり判定を確認する。
func _click(point: Vector2) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
	await _settle()
