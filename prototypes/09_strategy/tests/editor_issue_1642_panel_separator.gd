# 実機のパネル境界を通常配置と左列表示後で確認する。
extends "res://tests/editor_issue_1626_panel_layout.gd"


# 縦横の帯を中央のつまみも含めて測る。
func _measure(split: SplitContainer, vertical: bool, image: Image) -> void:
	var handle: Control = split.get_drag_area_controls()[0]
	var rect := handle.get_global_rect()
	var axis := 1 if vertical else 0
	var cursor := Control.CURSOR_VSIZE if vertical else Control.CURSOR_HSIZE
	print(split.name, " ", rect)
	_check(rect.size[axis] == 7 and handle.mouse_default_cursor_shape == cursor, "境界幅とカーソル")
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var normal := Vector2.DOWN if vertical else Vector2.RIGHT
	for ratio: float in [0.2, 0.5, 0.8]:
		var point := rect.position + (Vector2.ONE - normal) * rect.size * ratio
		var colors := PackedStringArray()
		for i in 7:
			var pixel := Vector2i((point + normal * (i + 0.5)) * scale)
			colors.append(image.get_pixelv(pixel).to_html(false))
		if image.get_width() == 1920:
			_check(",".join(colors) == "585858,000000,000000,000000,000000,000000,585858", "実寸の境界 " + str(colors))
		else:
			_check(colors[3] == "000000", "縮小後の境界中央 " + str(colors))


# 共通の入力手順で実際のドラッグを送り、組み直した後も線の幅が変わらないことを確認する。
func _exercise(board: Board) -> void:
	for expanded in [false, true]:
		if expanded:
			board._panel_layout._set_open("scenes", true)
			await _settle()
		var columns := board.find_child("StoryColumnSplit", true, false) as SplitContainer
		var rows := board.find_child("StoryTimelineSplit", true, false) as SplitContainer
		var pixels := root.get_texture().get_image()
		_measure(columns, false, pixels)
		_measure(rows, true, pixels)
		if expanded:
			_measure(board.find_child("StoryColumnSplit1", true, false) as SplitContainer, false, pixels)
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				pixels.save_png(path if root.size.x == 1920 else path.get_basename() + "-small.png")
		var left := columns.split_offset
		var top := rows.split_offset
		await _drag(columns, Vector2(35 if expanded else -35, 0))
		await _drag(rows, Vector2(0, -35))
		_check(absi(columns.split_offset - left) > 20 and rows.split_offset < top - 20, "縦横の境界を移動")
