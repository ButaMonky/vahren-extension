extends "res://tests/editor_issue_1645_layer_scroll.gd"


# 時間軸上の指定位置へマウスを移し、描画後に色を取得する。
func _point(x: float, y: float) -> Image:
	var motion := InputEventMouseMotion.new()
	motion.position = line.global_position + Vector2(x, y)
	root.push_input(motion, true)
	await _settle()
	return root.get_texture().get_image().get_region(Rect2i(line.global_position, Vector2(line.size.x, line.HEADER + 4 * line.row_height)))


# 見出しの内側、行の空白と帯を別々に確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"first","kind":"text","layer":1,"start":2.0,"end":6.0,"properties":{"text":"一"}},
		{"id":"last","kind":"text","layer":20,"start":1.0,"end":6.0,"properties":{"text":"二"}}]})
	line = board._timeline
	board.select_track(0)
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		board._timeline_scroll.scroll_vertical = 0
		await _settle()
		line.set_scale_level(18,0.0)
		line.scroll_to_time(0.0)
		await _settle()
		var y := int(line.HEADER + 16)
		var base := await _point(50,12)
		var over := await _point(50,y)
		_check(base.get_pixel(80,y)==Color("3c4054") and over.get_pixel(80,y)==Color("585858"),"選択段の見出し")
		_check(over.get_pixel(120,y)==Color("585858"),"帯の手前")
		_check(over.get_pixel(298,y)==base.get_pixel(298,y) and over.get_pixel(298,y).b>0.6,"帯の色を保つ")
		var blank := await _point(50,y+32)
		_check(blank.get_pixel(80,y)==Color("3c4054"),"元の選択色に戻る")
		_check(blank.get_pixel(80,y+32)==Color("585858") and blank.get_pixel(120,y+32)==Color("585858"),"空き段の見出しと背景")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x==1920:
			blank.save_png(path)
		var away := await _point(120,y+32)
		_check(away.get_pixel(80,y+32)==Color("4a4a4a") and away.get_pixel(120,y+32)==Color("404040"),"見出しを離れて解除")
		await _point(50,y+32)
		board._timeline_scroll.scroll_vertical = 64
		await _settle()
		_check(line._hover_heading==4,"縦送り後の段")
		await _point(50,12)
		_check(line._hover_heading==-1,"目盛りに移動して解除")
		_check(board.shot==before and board.selected==0,"帯と選択は不変")
	print("段名ホバー 成功 ",passed," 失敗 ",failed)
	quit(1 if failed else 0)
