extends "res://tests/editor_issue_1646_preview_context.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050 * 5 * 2)
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.data = data
	var file := ProjectSettings.globalize_path("user://silent-monitor.wav")
	_check(wave.save_to_wav(file) == OK,"無音の試聴素材")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":5.0,"audio_mix":{"music":50.0},"tracks":[
			{"id":"sound","kind":"audio","audio_group":"music","source":file,
			"start":0.0,"end":5.0,"properties":{"volume":0.8}}]})
		await _settle()
		var original := board.shot.duplicate(true)
		var history := board.get_edit_history()
		var master := AudioServer.get_bus_volume_db(0)
		for separate in [false,true]:
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				board._preview_row.get_window().size = Vector2i(1078,644)
				await _settle()
			print(extent," 別窓 ",separate)
			await _exercise_volume(board,separate)
			_check(board.shot==original and board.get_edit_history()==history,"作品と履歴を変更しない")
			_check(AudioServer.get_bus_volume_db(0)==master,"全体の音量を変更しない")
		board._panel_layout._integrate("preview")
		await _settle()
		_check(board._preview_row.volume.percent==40,"統合後にも維持")
		board.free()
	print("試聴音量 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _exercise_volume(board: Board, separate: bool) -> void:
	var row := board._preview_row
	var win := row.get_window()
	var control := row.volume
	_check_volume_hint(control.key)
	var point := control.key.get_global_rect().get_center()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and root.size.x==1920 and separate:
		var rect := Rect2i(row.play.get_global_rect().position - Vector2(0,6),Vector2(320,40))
		win.get_texture().get_image().get_region(rect).save_png(path.get_basename()+"-row.png")
	var menu := await _open(win,point)
	if not menu or menu.item_count!=11:
		_check(false,"音量11段階")
		if menu:
			menu.hide()
		return
	_check(menu.get_parent().get_window()==win,"再生操作と同じ窓")
	for i in 11:
		_check(menu.get_item_text(i)=="%d%%" % (i*10) and menu.is_item_checked(i)==(i==(4 if separate else 10)),"音量 "+str(i))
	if not path.is_empty() and root.size.x==1920 and separate:
		menu.get_texture().get_image().save_png(path)
	menu.set_focused_item(5)
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.window_id = menu.get_window_id()
		event.keycode = KEY_ENTER
		event.pressed = pressed
		Input.parse_input_event(event)
	await _settle()
	_check(control.percent==50,"Enterで選択")
	_drag(win,point,Vector2(30,0))
	_check(control.percent==50,"横移動では不変")
	_drag(win,point,Vector2(0,-31))
	_check(control.percent==65,"上へ31px")
	_drag(win,point,Vector2(0,30),true)
	_check(control.percent==50,"Shiftで下へ30px")
	_level(board,0.2)
	_drag(win,point,Vector2(0,220))
	_check(control.percent==0,"下限")
	_level(board,0.0)
	_drag(win,point,Vector2(0,-240))
	_check(control.percent==100,"上限")
	_level(board,0.4)
	board._canvas.seek(0.0,false)
	menu = await _open(win,point)
	_check(menu.is_item_checked(10) and not menu.is_item_checked(5),"再表示でチェック更新")
	menu.id_pressed.emit(40)
	menu.hide()
	await _settle()
	_level(board,0.16)
	board._canvas.seek(0.0,false)
	menu = await _open(win,row.play.get_global_rect().get_center())
	_check(menu!=null and menu.item_count==9 and menu.get_item_text(0)=="再生" and menu.get_item_text(5)=="再生速度","再生ボタン右クリック")
	if menu:
		menu.hide()
	await _settle()
	_check(not board._playing and board.time==0.0,"再生やシークを開始しない")


func _level(board: Board, expected: float) -> void:
	board._canvas.seek(0.0,true)
	var players: Dictionary = board._canvas._playing
	_check(players.size()==1 and is_equal_approx(players.values()[0].volume_linear,expected),"試聴倍率を適用 "+str(expected))


func _drag(win: Window, point: Vector2, delta: Vector2, shift := false) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	win.push_input(hover,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = point if down else point+delta
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.shift_pressed = shift
		win.push_input(click,true)
		if down:
			var motion := InputEventMouseMotion.new()
			motion.position = point+delta
			motion.relative = delta
			motion.shift_pressed = shift
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			win.push_input(motion,true)


# 音量操作と分けて、各窓でボタン自身の案内文を確認する。
func _check_volume_hint(key: Button) -> void:
	_check(key.get_tooltip(key.size / 2.0) == "プレビュー再生の音量を変更",
		"音量ボタンの案内: " + key.tooltip_text)
