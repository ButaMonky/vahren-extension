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


func _hover_row(popup: PopupMenu, point: Vector2i) -> void:
	var motion := InputEventMouseMotion.new()
	motion.global_position = popup.position + point
	motion.relative = Vector2(3, 0)
	motion.velocity = Vector2(180, 0)
	motion.position = motion.global_position
	root.push_input(motion, true)
	await create_timer(0.55).timeout
	await _settle()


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
		_check(menu.position.x + menu.size.x - media.position.x == 1, "メディアの重なり")
		_check(media.position.x + media.size.x - control.position.x == 6, "制御の重なり")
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
			for popup: PopupMenu in [menu, media, control]:
				var pos := popup.position
				var offset := 404 if popup == media else 19
				var col := capture.get_pixelv(pos + Vector2i(1, 40))
				_check(col.r8 == 229 and col.g8 == 229 and col.b8 == 229, "2pxの枠 "+popup.get_item_text(0))
				_check(capture.get_pixelv(pos + Vector2i(7, offset)).r8 == 249 and capture.get_pixelv(pos + Vector2i(8, offset)).r8 == 240, "選択背景の左端")
			var darkest := 255
			for y in range(137, 160):
				for x in range(50, 130):
					darkest = mini(darkest, capture.get_pixelv(menu.position + Vector2i(x, y)).r8)
			_check(absi(darkest - 159) <= 1, "無効な貼り付けの文字色 "+str(darkest))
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
		menu = await _open(board)
		menu.position = Vector2i(120, 100)
		await _settle()
		await _hover_row(menu, Vector2i(85, 20))
		media = _sub(menu, "メディアオブジェクトを追加")
		_check(media.visible, "マウスを置いてメディアを開く")
		if media.visible:
			await _hover_row(media, Vector2i(85, 404))
			control = _sub(media, "オブジェクト制御")
			_check(control.visible, "マウスを置いて制御を開く")
			if control.visible:
				_check(control.get_focused_item() == -1, "マウスで開いた直後は制御の先頭を選ばない")
				if not path.is_empty():
					root.get_texture().get_image().get_region(Rect2i(115,95,940,610)).save_png(path.replace(".png","-hover-%d.png"%extent.y))
				await _hover_row(control, Vector2i(3, 20))
				await _hover_row(control, Vector2i(75, 20))
				_check(menu.visible and media.visible and control.visible and control.get_focused_item() == 0, "重なる部分を通って先頭の行へ移動")
		menu.hide()
		await _settle()
		menu = await _open(board)
		menu.position = Vector2i(extent.x - menu.size.x - 5, 100)
		media = await _open_child(menu,"メディアオブジェクトを追加")
		_check(media.position.x >= 0 and media.position.x + media.size.x == menu.position.x, "右端では左開きを維持")
		menu.hide()
		await _settle()
	board.free()
	print("空白メニュー配置 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
