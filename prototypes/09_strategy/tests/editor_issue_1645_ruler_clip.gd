extends "res://tests/editor_issue_1645_layer_pan.gd"

const Face := preload("res://scripts/strategy/cutscene_ui_font.gd")


func _capture_clock() -> Image:
	var corner := Vector2i(board._timeline_scroll.get_global_transform_with_canvas().origin.round())
	return root.get_texture().get_image().get_region(Rect2i(corner,Vector2i(int(line.size.x)+20,65)))


func _same(a: Image, x: int, b: Image, other: int, width: int) -> bool:
	return a.get_region(Rect2i(x,0,width,16)).get_data() == b.get_region(Rect2i(other,0,width,16)).get_data()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":120.0,"layer_order":"free","tracks":[
		{"id":"a","kind":"text","layer":15,"start":4.0,"end":5.0,"properties":{"text":"霧"}}]})
	line = board._timeline
	board.seek(0.0)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var regular := Face.regular()
	var wide := FontVariation.new()
	wide.base_font = regular
	wide.spacing_glyph = 3
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(18,0.0)
		line.scroll_to_time(100.0/60)
		await _settle()
		var whole := _capture_clock()
		await _pan(Vector2(320,88),Vector2(-43,0))
		var left := _capture_clock()
		_check(is_equal_approx(line._view_start*60,143),"右ドラッグで43コマ送る")
		_check(_same(whole,139,left,96,24),"左端に時刻の後半が残る")
		_check(_same(whole,0,left,0,96),"シーン名を保護")
		var edge := int(line.size.x)
		for width: int in [33,8]:
			var start := 2000 - (edge - 96 - width)
			line.scroll_to_time(start/60.0)
			await _settle()
			var right := _capture_clock()
			if path and width == 33:
				right.save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
			line.scroll_to_time((start+100)/60.0)
			await _settle()
			var inside := _capture_clock()
			_check(_same(right,edge-width,inside,edge-width-100,width),"右端の時刻 "+str(width))
			_check(_same(right,edge,inside,edge,20),"縦スクロールバーを保護")
		line.ruler_frames = true
		line.scroll_to_time(1000.0/60)
		await _settle()
		whole = _capture_clock()
		line.scroll_to_time(1010.0/60)
		await _settle()
		_check(_same(whole,106,_capture_clock(),96,23),"コマ表記でも左端が残る")
		line.ruler_frames = false
		Face._regular = wide
		line.set_scale_level(24,0.0)
		line.scroll_to_time(20.0/60)
		await _settle()
		whole = _capture_clock()
		line.scroll_to_time(30.0/60)
		await _settle()
		_check(_same(whole,171,_capture_clock(),96,25),"表示間隔を広げたときも直前の時刻が残る")
		Face._regular = regular
	print("両端の時間目盛り 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
