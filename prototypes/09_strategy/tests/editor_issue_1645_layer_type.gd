extends "res://tests/editor_issue_1645_drag_paint.gd"


# 実機の画像帯、図形帯に合わせ、書体を使う箇所と色の濃さを実描画で確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var tracks := []
	var face := preload("res://scripts/strategy/cutscene_ui_font.gd").regular()
	var layer_face := preload("res://scripts/strategy/cutscene_ui_font.gd").layer_object()
	if face is FontFile:
		_check(layer_face is FontFile and layer_face.get_face_index(0) == face.get_face_index(0)
			and layer_face.get_font_name() == face.get_font_name()
			and layer_face.get_font_style_name() == face.get_font_style_name(),"同じTTCの書体とスタイル")
	var original := face.get_string_size("画像ファイル",HORIZONTAL_ALIGNMENT_LEFT,-1,16)
	for layer in [2,3,4]:
		tracks.append({"id":str(layer),"kind":"text","name":"円" if layer == 3 else "画像ファイル",
			"layer":layer,"start":51.0/60,"end":(131.0 if layer == 4 else 252.0)/60,"properties":{"text":"灯"}})
	_board.edit_shot({"duration":60.0,"layer_order":"free","tracks":tracks})
	_board.seek(0.0)
	_board._select_preview_objects(PackedStringArray(["2","3","4"]), "")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await process_frame
		await process_frame
		_timeline.set_scale_level(18,0.0)
		_timeline.scroll_to_time(0.0)
		_motion(Vector2(300,10),false)
		var frame := await _paint()
		if path:
			frame.save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(face.get_string_size("画像ファイル",HORIZONTAL_ALIGNMENT_LEFT,-1,16) == original,"他のUIと書体設定を分離")
		_check(frame.get_region(Rect2i(147,70,80,26)).get_data() == frame.get_region(Rect2i(147,134,80,26)).get_data(),"通常描画と右で切れた帯の字形が一致")
		if face is FontFile and face.get_font_name() == "Yu Gothic UI":
			# 実機右端ドラッグ時、背景の赤成分88を引いた文字の総量。
			var ink := 0
			for y in range(73,94):
				for x in range(149,239):
					ink += frame.get_pixel(x,y).r8 - 88
			# 段名と帯名を別々に測る。太さだけでなく横位置のずれも検出する。
			var label := 0
			for y in range(36,60):
				for x in range(2,59):
					label += frame.get_pixel(x,y).r8 - 74
			_check(absi(label-26871) < 2700,"実機のLayer1の濃さの1割以内")
			var peak := 0
			var column := -1
			for x in range(4,12):
				var total := 0
				for y in range(43,58):
					total += frame.get_pixel(x,y).r8
				if total > peak:
					column = x
					peak = total
			_check(column == 6,"Layer1のLの縦線")
			print("帯名の濃さ ",ink," 段名 ",label)
			_check(absi(ink-53734)<5400,"実機の文字の濃さの1割以内")
	_board.free()
	print("レイヤー文字 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
