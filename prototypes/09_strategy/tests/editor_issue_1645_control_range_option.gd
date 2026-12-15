# 対象レイヤー範囲を表示する3つのメニューを交互に操作する。
# 制御が重なる段で背景と端線だけが消えることを確認する。
extends "res://tests/editor_issue_1645_cursor_bar.gd"

const OPTION := "対象レイヤー範囲を表示"


# 既存の制御範囲試験と同じ倍率で時間制御とグループ制御を重ねる。
func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks": [
		{"id":"time","kind":"time_control_object","layer":1,"start":27.0/60,"end":616.0/60,"properties":{"layers":0.0}},
		{"id":"group","kind":"group_control","layer":2,"start":167.0/60,"end":454.0/60,"properties":{"layers":1.0}},
		{"id":"last","kind":"text","layer":24,"start":20.0,"end":21.0,"properties":{"text":"遠景"}}]})
	board.select_track(0)
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var line := board._timeline
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(18, 0.0)
		line.scroll_to_time(0.0)
		board._timeline_scroll.scroll_vertical = 0
		await _settle()
		var area := Rect2i(Vector2i(line.global_position) + Vector2i(0, line.HEADER), Vector2i(460, 128))
		var on := root.get_texture().get_image().get_region(area)
		_check(line.show_control_ranges and on.get_pixel(300,80).r8 > on.get_pixel(130,80).r8, "既定オンで重なりを表示")
		for blank in [true, false]:
			await _switch_option(board, OPTION, true, blank)
			var off := root.get_texture().get_image().get_region(area)
			_check(not line.show_control_ranges, "オフ")
			for x in [123, 130, 263, 300]:
				_check(off.get_pixel(x,80) == off.get_pixel(120,80) and on.get_pixel(x,80) != off.get_pixel(x,80), "端線と背景を消す %d" % x)
			_check(off.get_pixel(305,48) == on.get_pixel(305,48), "制御帯は残る")
			if path and blank and extent.x == 1920:
				var pair := Image.create(460, 256, false, on.get_format())
				pair.blit_rect(on, Rect2i(0,0,460,128), Vector2i.ZERO)
				pair.blit_rect(off, Rect2i(0,0,460,128), Vector2i(0,128))
				pair.save_png(path)
			await _switch_option(board, OPTION, false, false)
			var restored := root.get_texture().get_image().get_region(area)
			_check(line.show_control_ranges and restored.get_pixel(300,80) == on.get_pixel(300,80), "横倍率から復帰")
			_check(board.shot == before and board.selected == 0 and board.get_edit_history().position == history, "作品・選択・履歴を保持")
	board.free()
	print("対象レイヤー範囲 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
