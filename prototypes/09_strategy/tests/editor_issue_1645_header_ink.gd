extends "res://tests/editor_issue_1645_ruler_clip.gd"


# 実機 right218 の枠と罫線の交点。アルファ合成の丸めだけ許容する。
func _sample(frame: Image, x: int, y: int, red: int) -> void:
	var actual := frame.get_pixel(x,y).r8
	_check(absi(actual-red)<=1, "x%d y%d 実機%d 開発版%d"%[x,y,red,actual])


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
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
		for x in [1,91]:
			for y in [3,26]:
				_sample(frame,x,y,132)
		for x in [1,94]:
			for y in [33,63]:
				_sample(frame,x,y,126)
			for y in [65,95]:
				_sample(frame,x,y,123)
		for x in range(91,96):
			_sample(frame,x,16,[120,144,32,32,32][x-91])
		for y in [32,64,96,128]:
			_sample(frame,96,y,144)
		for point in [[0,106],[1,180],[31,193],[33,124],[34,183],[65,121],[66,183]]:
			_sample(frame,96,point[0],point[1])
		board.seek(5.3)
		await _settle()
		var middle := _capture_clock()
		_sample(middle,255,0,106)
		_sample(middle,255,32,144)
		_sample(middle,255,33,124)
		_sample(middle,255,34,183)
	board.free()
	print("見出しと再生線 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
