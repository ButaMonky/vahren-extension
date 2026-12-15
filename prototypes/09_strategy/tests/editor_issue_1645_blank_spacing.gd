extends "res://tests/editor_issue_1645_blank_menu.gd"


func _open_child(menu: PopupMenu, label: String) -> PopupMenu:
	menu.set_focused_item(_index(menu,label))
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key,true)
	await create_timer(0.35).timeout
	await _settle()
	var child := _sub(menu,label)
	_check(child.visible,"右キーで開く "+label)
	return child


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[{"id":"a","kind":"text","layer":1,"start":1.0,"end":5.0}]})
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var menu := await _open(board)
		menu.position = Vector2i(120,100)
		var media := await _open_child(menu,"メディアオブジェクトを追加")
		var control := await _open_child(media,"オブジェクト制御")
		var separators := []
		for i in range(1,menu.item_count):
			if menu.is_item_separator(i):
				separators.append(menu.get_item_text(i+1))
		_check(separators==["フィルタ効果を追加","貼り付け","選択範囲を切り取り","オブジェクト選択","グリッド(BPM)の表示","オプション"],"実機の区切り")
		for popup: PopupMenu in [menu,media,control]:
			print("寸法 ",popup.position," ",popup.size," ",popup.get_item_text(0))
			_check(Rect2i(Vector2i.ZERO,extent).encloses(Rect2i(popup.position,popup.size)),"画面内 "+popup.get_item_text(0))
		var font := menu.get_theme_font("font","PopupMenu")
		if font.get_font_name()=="Yu Gothic UI":
			for sample in [[menu,346,492],[media,265,496],[control,292,181]]:
				var popup: PopupMenu = sample[0]
				_check(absi(popup.size.x-sample[1])<=2 and absi(popup.size.y-sample[2])<=2,"実機寸法 "+popup.get_item_text(0))
				var image := root.get_texture().get_image()
				var first := -1
				for x in range(25,80):
					for y in range(9,31):
						if image.get_pixelv(popup.position+Vector2i(x,y)).r8 < 198:
							first = x
							break
					if first >= 0:
						break
				_check(absi(first-57)<=1,"文字の開始 "+str(first))
			var capture := root.get_texture().get_image()
			for y in [78,124,205,286,332,413]:
				_check(capture.get_pixelv(menu.position+Vector2i(90,y)).r8==215,"区切り位置 "+str(y))
			var row := control.position + Vector2i(control.size.x-20,20)
			_check(capture.get_pixelv(row).r8==240,"制御メニューの選択色が右端まで届く")
			var arrow := false
			for y in range(12,28):
				for x in range(menu.size.x-26,menu.size.x-14):
					arrow = arrow or capture.get_pixelv(menu.position+Vector2i(x,y)).r8<140
			_check(arrow,"右端に子メニューの矢印")
		if not path.is_empty():
			root.get_texture().get_image().get_region(Rect2i(115,95,940,610)).save_png(path.replace(".png","-%d.png"%extent.y))
		menu.hide()
		await _settle()
	board.free()
	print("空白メニュー配置 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
