extends "res://tests/editor_issue_1563_shortcut_settings.gd"

const Ops := preload("res://scripts/strategy/cutscene_common_ops.gd")


func _press(code: Key, control: Control) -> void:
	control.grab_focus()
	var win := control.get_window()
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		win.push_input(event,true)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	Ops.path = "user://media_keys_%d.cfg" % Time.get_ticks_usec()
	Shortcuts.path = Ops.path+".keys"
	var image := Image.create(180,180,false,Image.FORMAT_RGBA8)
	for y in 180:
		for x in 180:
			if Vector2(x,y).distance_to(Vector2(90,90)) < 90:
				image.set_pixel(x,y,Color.WHITE)
	var source := ProjectSettings.globalize_path(Ops.path+".png")
	_check(image.save_png(source)==OK,"下見の白円")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		Ops.save({},Ops.MOVES,{"move":"1","rotation":"1","scale":"1"})
		Shortcuts.save(Shortcuts.defaults())
		await _settle()
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"portrait","layer":1,"source":source,"start":0.0,"end":4.0,
			"properties":{"x":960.0,"y":540.0,"scale":1.0,"rotation":0.0}}]})
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		var line := board._timeline
		var saved := board.shot.duplicate(true)
		for pair in [[KEY_KP_6,"x",961],[KEY_KP_8,"y",539],[KEY_KP_4,"x",960],[KEY_KP_2,"y",540],
				[KEY_KP_DIVIDE,"rotation",-1],[KEY_KP_MULTIPLY,"rotation",0],[KEY_KP_ADD,"scale",1.01],[KEY_KP_SUBTRACT,"scale",1.0]]:
			_press(pair[0],line)
			_check(is_equal_approx(board._current().properties[pair[1]],pair[2]),"固定値 "+str(pair))
		_check(board.shot==saved and board.time==1.0,"選択と時刻を保持")
		_press(KEY_KP_6,line)
		_press(KEY_KP_6,line)
		_check(board.undo_edit() and board._current().properties.x==961,"1回ごとに取消")
		_check(board.undo_edit() and board.shot==saved,"2回戻る")
		line._band_id = "other"
		_press(KEY_KP_6,line)
		_press(KEY_KP_8,board._object_guide)
		line._band_id = ""
		_check(board.shot==saved,"別の帯のドラッグ中は変更しない")
		var input := LineEdit.new()
		board.add_child(input)
		_press(KEY_KP_4,input)
		_check(board.shot==saved,"入力中の数値を横取りしない")
		input.free()
		Ops.open_dialog(board)
		await _settle()
		var dialog := board.get_node("StoryCommonOpsDialog") as ConfirmationDialog
		dialog.amounts.move.text = "3"
		dialog.amounts.rotation.text = "15"
		dialog.amounts.scale.text = "10"
		await _settle()
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if capture and extent.x==1920:
			root.get_texture().get_image().save_png(capture)
		dialog.confirmed.emit()
		await _settle()
		Ops.load_settings()
		_check(Ops.media_step("y")==3 and Ops.media_step("scale")==10 and Ops.media_step("rotation")==15,"移動量の保存")
		var map := Shortcuts.bindings()
		map["メディアを右に移動"] = ["F7","F8"]
		Shortcuts.save(map)
		Shortcuts.load_settings()
		_press(KEY_KP_6,line)
		_check(board.shot==saved,"旧割当の解除")
		var keyed := saved.duplicate(true)
		keyed.tracks[0].keys = {"x":[[0.0,800.0,"linear"],[2.0,1200.0,"linear"]]}
		board.edit_shot(keyed)
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		_press(KEY_F7,line)
		_check(board._current().keys.x==[[0.0,803.0,"linear"],[2.0,1203.0,"linear"]],"開始と終了の両方に加算")
		board._panel_layout._detach("preview")
		await _settle()
		var guide := board._object_guide
		_press(KEY_F8,guide)
		_press(KEY_KP_MULTIPLY,guide)
		_press(KEY_KP_ADD,guide)
		_check(board._current().keys.x[0][1]==806 and board._current().keys.x.size()==2,"別窓で予備キー")
		_check(board._current().properties.rotation==15 and is_equal_approx(board._current().properties.scale,1.1),"別窓で回転と拡大")
		board._panel_layout._integrate("preview")
		await _settle()
		var locked := saved.duplicate(true)
		locked.tracks[0].locked = true
		board.edit_shot(locked)
		board.select_track(0)
		var before := board.shot.duplicate(true)
		_press(KEY_KP_ADD,line)
		_check(before==board.shot,"ロック中は変更しない")
		map = Shortcuts.defaults()
		map["オブジェクトを分割"] = ["Kp 6",""]
		Shortcuts.save(map)
		Shortcuts.load_settings()
		_check(Shortcuts.bindings()["メディアを右に移動"][0]=="" and Shortcuts.conflicts(Shortcuts.bindings()).is_empty(),"明示した別操作のキーを優先")
		board.free()
	for file in [source,Ops.path,Shortcuts.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("メディア操作 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
