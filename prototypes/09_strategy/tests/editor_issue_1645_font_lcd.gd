extends "res://tests/editor_issue_1645_ruler_type.gd"


# 無彩色の背景で、輪郭にRGB差が出た画素を数える。
func _edges(frame: Image, area: Rect2i) -> int:
	var count := 0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var c := frame.get_pixel(x,y)
			if maxi(c.r8,maxi(c.g8,c.b8))-mini(c.r8,mini(c.g8,c.b8))>16:
				count += 1
	return count


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var ui := Face.regular()
	var aa: int = ui.antialiasing if ui is FontFile else -1
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":60.0,"layer_order":"free","tracks":[
		{"id":"image","kind":"text","layer":2,"name":"画像ファイル","start":1.7,"end":8.4}]})
	board._select_preview_objects(PackedStringArray(["image"]),"")
	line = board._timeline
	board._layer_cursor = 2
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(16,0.0)
		line.scroll_to_time(0.0)
		board.seek(0.0)
		await _settle()
		var corner := Vector2i(board._timeline_scroll.get_global_transform_with_canvas().origin.round())
		var frame := root.get_texture().get_image().get_region(Rect2i(corner,Vector2i(670,160)))
		if path:
			frame.save_png(path.replace(".png","-%d.png"%extent.y))
		_check(ui==Face.regular() and (not ui is FontFile or ui.antialiasing==aa),"共通UIの書体を維持")
		_check(_has_text(frame,Rect2i(18,5,60,18)) and _has_text(frame,Rect2i(2,36,57,24)),"見出しと段名")
		if OS.get_name()=="Windows" and ui is FontFile and ui.get_font_name()=="Yu Gothic UI" \
				and ProjectSettings.get_setting("gui/theme/lcd_subpixel_layout",0)==1:
			# 実機のRoot、時刻6個、Layer1。文字の輪郭の量は書体の版による差を許容。
			for sample in [[Rect2i(18,5,60,18),142],[Rect2i(98,2,567,14),2147],[Rect2i(2,36,57,24),227]]:
				var count := _edges(frame,sample[0])
				print(sample[0]," 輪郭 ",count)
				_check(absi(count-sample[1])<sample[1]*0.25,"実機の輪郭 "+str(sample[0]))
	# 短い帯の最後の字を、同じ背景の通常描画と全色で比較する。
	board.edit_shot({"duration":60.0,"layer_order":"free","tracks":[
		{"id":"long","kind":"text","layer":1,"name":"画像ファイル","start":1.7,"end":8.4},
		{"id":"short","kind":"text","layer":2,"name":"画像ファイル","start":1.7,"end":4.4}]})
	board._select_preview_objects(PackedStringArray(["long","short"]),"")
	line.set_scale_level(16,0.0)
	line.scroll_to_time(0.0)
	await _settle()
	var origin := Vector2i(board._timeline_scroll.get_global_transform_with_canvas().origin.round())
	var both := root.get_texture().get_image()
	var full := both.get_region(Rect2i(origin+Vector2i(222,43),Vector2i(6,17)))
	var clipped := both.get_region(Rect2i(origin+Vector2i(222,75),Vector2i(6,17)))
	_check(full.get_data()==clipped.get_data(),"末尾の字のRGBAが一致")
	if ui is FontFile and ui.get_font_name()=="Yu Gothic UI":
		var ink := false
		for y in clipped.get_height():
			for x in clipped.get_width():
				var color := clipped.get_pixel(x,y)
				if color.r8>160 and color.g8>160 and color.b8>160:
					ink = true
		_check(ink,"切れた字もRGBすべてで明るい画素が残る")
	board.free()
	print("文字の輪郭 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
