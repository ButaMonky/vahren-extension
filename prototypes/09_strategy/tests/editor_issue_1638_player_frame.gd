extends "res://tests/editor_issue_1646_monitor_volume.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var circle := Image.create(100,100,false,Image.FORMAT_RGBA8)
		for y in 100:
			for x in 100:
				if Vector2(x,y).distance_to(Vector2(49.5,49.5)) < 50:
					circle.set_pixel(x,y,Color.WHITE)
		var file := ProjectSettings.globalize_path("user://player-frame.png")
		_check(circle.save_png(file)==OK,"白円素材")
		board.edit_shot({"duration":5.0,"scene_name":"Root","tracks":[
			{"kind":"portrait","id":"circle","source":file,"start":0.0,"end":5.0,
			"properties":{"x":960.0,"y":590.0,"scale":1.0}},
			{"kind":"portrait","id":"outside","source":file,"start":0.0,"end":5.0,
			"properties":{"x":-240.0,"y":590.0,"scale":1.0}}]})
		var layout := board._panel_layout
		layout._set_open("player",true)
		await _settle()
		if extent.x==1920:
			var columns := layout.find_child("StoryColumnSplit",true,false) as SplitContainer
			var rows := board._scene_player.get_parent() as SplitContainer
			columns.split_offset += 1359-int(board._scene_player.size.x)
			rows.split_offset += 162-int(board._scene_player.size.y)
			await _settle()
		await _frame_check(board,false)
		layout._detach("player")
		await _settle()
		var player := board._scene_player
		player.get_window().size = Vector2i(1359,320)
		await _settle()
		await _frame_check(board,true)
		layout._integrate("player")
		await _settle()
		await _drag(root,player.header.close.get_global_rect().get_center(),Vector2.ZERO)
		await _settle()
		_check(not player.is_visible_in_tree(),"閉じる")
		layout._set_open("player",true)
		await _settle()
		_check(player.is_visible_in_tree() and player.title.text=="Root","開き直す")
		board.free()
	print("シーン再生枠 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _frame_check(board: Board, separate: bool) -> void:
	var player := board._scene_player
	var win := player.get_window()
	var frame := win.get_texture().get_image().get_region(Rect2i(player.get_global_rect()))
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	print(frame.get_size(),player.surface.size, player.header.size)
	if not separate and root.size.x==1920 and not path.is_empty():
		frame.save_png(path)
	_check(player.header.size.y==26 and player.title.position.x==28,"見出しとシーン名")
	_check(frame.get_pixel(70,4).r8==56 and frame.get_pixel(13,7).r8==255,"見出しとフィルム")
	_check(player.meter.size.x==18 and player.meter.size.y==player.surface.size.y,"右端の音量計")
	_check(frame.get_pixel(frame.get_width()-15,28).r8==72,"赤の区間")
	_check(frame.get_pixel(frame.get_width()-7,frame.get_height()-45).g8==56,"緑の区間")
	var center := Vector2i(player.surface.size/2)+Vector2i(0,26)
	var outside := center - Vector2i(roundi(1200.0*player.surface._stage_view().x.x),0)
	_check(frame.get_pixelv(outside).r8==64,"画面外の白円を余白に出さない")
	_check(frame.get_pixelv(center).r8 > 240,"作品を描画")
	_check(frame.get_pixelv(center+Vector2i(0,int(player.surface.size.y/4))).r8==0,"黒い映像背景")
	if not separate and root.size.x==1920:
		_check(frame.get_pixel(10,40).r8==64,"灰色の余白")
		_check(frame.get_size()==Vector2i(1359,162),"実機と同寸")
	var width := player.surface.size.x
	var status := board._status
	status.meter.hide()
	await _settle()
	_check(status.is_processing(),"下見だけでも計測")
	for show_meter in [false,true]:
		var menu := await _open(win,player.surface.get_global_rect().get_center())
		_check(menu!=null and menu.is_item_checked(2)!=show_meter and not menu.is_item_disabled(2),"右クリックの表示状態")
		if not menu:
			return
		menu.hide()
		menu.id_pressed.emit(menu.get_item_id(2))
		await _settle()
		_check(player.meter.visible==show_meter and not status.meter.visible,"個別の表示切替")
		_check(status.is_processing()==show_meter,"表示時だけ計測")
		_check(player.surface.size.x==width+(0 if show_meter else 18),"映像面の再配置")
	status.meter.show()
	await _settle()
