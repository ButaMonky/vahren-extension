# 実機の外周、ステータスと再生列に接する位置を測る。
extends "res://tests/editor_issue_1626_panel_layout.gd"


# パネルを追加した後も左右と下端の枠が同じ場所に残る。
func _exercise(board: Board) -> void:
	for expanded in [false, true]:
		if expanded:
			board._panel_layout._set_open("scenes", true)
			await _settle()
		var layout := board._panel_layout.get_global_rect()
		var body: Rect2 = board._panel_layout._frame.get_global_rect()
		var status := board._status.get_global_rect()
		var row := board._preview_row.get_global_rect()
		var picture := board._status.meter.get_parent() as Control
		print(layout, " ", body, " ", status, " ", row)
		_check(body.position == layout.position + Vector2.RIGHT, "左端だけ1px空ける")
		_check(body.end == layout.end - Vector2.ONE, "右端と下端は1px")
		_check(status.position.y == layout.end.y, "ステータスが枠の直下に続く")
		_check(picture.get_global_rect().end.y == row.position.y, "再生列がプレビューに接する")
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var blue := roundi(status.position.y * scale.y)
		for ratio: float in [0.1, 0.5, 0.9]:
			var y := int((layout.position.y + layout.size.y * ratio) * scale.y)
			var x := int((layout.position.x + layout.size.x * ratio) * scale.x)
			var edge := Color("585858")
			_check(image.get_pixel(0, y) == edge and image.get_pixel(image.get_width() - 1, y) == edge, "左右の色")
			_check(image.get_pixel(x, blue - 1) == edge, "下辺の色")
			_check(image.get_pixel(x, blue) == Color("304080"), "ステータスの上端")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if expanded and not path.is_empty():
			image.save_png(path if root.size.x == 1920 else path.get_basename() + "-small.png")
