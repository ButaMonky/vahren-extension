extends "res://tests/editor_issue_1645_ruler_menu.gd"


func _go(board: Control, frame: int) -> void:
	board._focus_seek()
	await _settle()
	var dialog := root.find_child("StorySeekDialog",true,false) as Window
	dialog.frames.text = str(frame)
	dialog.frames.text_changed.emit(str(frame))
	dialog.ok.pressed.emit()
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tracks := []
		for data in [["舟",1,40,99],["港",1,140,199],["門",1,240,299],["旗",2,80,159],["橋",3,190,269],["島",4,300,379]]:
			tracks.append({"id":data[0],"kind":"text","layer":data[1],"start":data[2]/60.0,"end":(data[3]+1)/60.0,
				"properties":{"text":data[0]}})
		board.edit_shot({"duration":380.0/60,"layer_order":"free","tracks":tracks})
		var line := board._timeline
		board.select_track(0)
		line._focus_layer(3)
		board.seek(80.0/60)
		line.set_scale_level(18,0.0)
		await _settle()
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		await _go(board,139)
		_check(board.selected==0 and board._layer_cursor==3,"空白で別段を拾わない")
		board._step_timeline_frame(1)
		_check(board.selected==1 and board._layer_cursor==3 and board._command_track().id=="港","境界で同段の次へ")
		await _go(board,221)
		_check(board.selected==1,"設定対象を空白でも維持")
		await _go(board,271)
		_check(board.selected==2 and board._layer_cursor==3,"同段の3本目へ")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		board._preview_row.scrub.value = 1.0
		_check(board.selected==0,"再生バーで前へ")
		board.seek(145.0/60)
		_check(board.selected==0,"編集後の内部シークで変更しない")
		board.seek(139.0/60)
		board._toggle()
		board._process(0.1)
		board._toggle()
		_check(board.selected==1 and not board._playing,"一時停止で追従")
		var menu := await _ruler(board)
		var options := _sub(menu,"オプション")
		var label := "選択オブジェクトの追従"
		_check(options.is_item_checked(_index(options,label)),"実機の初期ON")
		_choose(options,label)
		menu.hide()
		await _settle()
		await _go(board,80)
		_check(board.selected==1 and not line.follow_selection,"追従OFF")
		menu = await _ruler(board)
		options = _sub(menu,"オプション")
		_choose(options,label)
		menu.hide()
		await _settle()
		await _go(board,139)
		board.ObjectSelection.apply(board,board.ObjectSelection.Mode.ALL)
		board._step_timeline_frame(1)
		_check(board._command_band_ids().size()==6,"コマ送りで複数選択を維持")
		await _go(board,145)
		_check(board._command_band_ids().keys()==["港"],"指定位置への移動は単独帯を対象にする")
		_check(board.get_edit_history().position==history and board.shot==before,"時刻移動は編集しない")
		var grouped := before.duplicate(true)
		grouped.tracks[1].band_group = "対"
		grouped.tracks[3].band_group = "対"
		board.edit_shot(grouped)
		board.select_track(0)
		line.select_group_on_click = false
		await _go(board,145)
		_check(board._command_band_ids().keys()==["港"],"組の個別選択時は別段の帯を巻き込まない")
		line.select_group_on_click = true
		await _go(board,80)
		await _go(board,145)
		_check(board._command_band_ids().size()==2 and board._command_band_ids().has("旗"),"組の選択時は両方を対象にする")
		board.free()
	print("選択の追従 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
