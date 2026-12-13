extends "res://tests/editor_issue_1645_layer_scroll.gd"


# 実機画像と同じ明度で文字の上端・下端を拾う。文字のある段は未選択にして上下端まで調べる。
func _ink(image: Image, rect: Rect2i) -> Vector2i:
	var bounds := Vector2i(rect.size.y, -1)
	for y in range(rect.size.y):
		for x in range(3, rect.size.x - 2):
			var pixel := image.get_pixel(rect.position.x+x,rect.position.y+y)
			if mini(pixel.r8,mini(pixel.g8,pixel.b8)) >= 170:
				bounds.x = mini(bounds.x,y)
				bounds.y = y
				break
	return bounds


# 1px/コマ。実機の帯位置と同じく時間制御は27コマから、シーンは330コマ分。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":12.0,"layer_order":"free","tracks":[
		{"id":"t","kind":"time_control_object","layer":1,"start":27.0/60.0,"end":616.0/60.0,"properties":{}},
		{"id":"s","kind":"composition","layer":2,"start":0.0,"end":5.5,"properties":{},
		"shot":{"duration":6.0,"layer_order":"free","tracks":[]}},
		{"id":"g","kind":"group_control","layer":3,"start":167.0/60.0,"end":454.0/60.0,"properties":{}}]})
	line = board._timeline
	board.select_track(2)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(18,0.0)
		line.scroll_to_time(0.0)
		for h in [32,24,31,48]:
			line._view_drag._set_height(line,h,0)
			await _settle()
			var image := root.get_texture().get_image().get_region(Rect2i(Vector2i(line.global_position),Vector2i(624,33+3*h)))
			var label := _ink(image,Rect2i(0,33,85,h-1))
			var control := _ink(image,Rect2i(123,38,180,h-6))
			var scene := _ink(image,Rect2i(96,38+h,110,h-6))
			print(extent,h,label,control,scene)
			_check(label.y>=label.x and absi(label.x+label.y-h-2)<=2,"段名の位置")
			for pair in [control,scene]:
				_check(pair.y>=pair.x and absi(pair.x+pair.y-(h-6))<=2,"帯の中央")
			if h==24:
				# 最小段でも文字は上下の罫線と余白に突き抜けない。
				for top in [38,62]:
					var full := _ink(image,Rect2i(123 if top==38 else 96,top-2,180,22))
					_check(full.x>=2 and full.y<20,"最小段の上下に収まる")
			if h!=32:
				continue
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty() and extent.x==1920:
				image.save_png(path)
			_check(label==Vector2i(10,24),"Layer1の上下端")
			_check(control.x==5 and absi(control.y-21)<=1 and scene.x==7 and absi(scene.y-19)<=1,"制御とシーンの実測値")
			for x in [198,297,415]:
				var red := 0
				for y in range(70,96):
					if image.get_pixel(x,y)==Color("b83020"):
						red+=1
				_check(red==6,"シーンの赤い部分は6px "+str(red))
	print("段と帯の描画 成功 ",passed," 失敗 ",failed)
	quit(1 if failed else 0)
