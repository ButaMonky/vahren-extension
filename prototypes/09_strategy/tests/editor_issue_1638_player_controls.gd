extends "res://tests/editor_issue_1646_preview_context.gd"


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
		var file := ProjectSettings.globalize_path("user://player-circle.png")
		_check(circle.save_png(file)==OK,"白円素材")
		board.edit_shot({"duration":5.0,"tracks":[{"kind":"portrait","id":"circle","source":file,
			"start":0.0,"end":5.0,"properties":{"x":960.0,"y":540.0,"scale":3.0}}]})
		var layout := board._panel_layout
		layout._set_open("player",true)
		await _settle()
		await _player_controls(board,false)
		layout._detach("player")
		await _settle()
		board._scene_player.get_window().size = Vector2i(850,480)
		await _settle()
		await _player_controls(board,true)
		layout._integrate("player")
		await _settle()
		board.free()
		await _seek_scene_guard()
	print("シーン再生操作 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _player_controls(board: Board, separate: bool) -> void:
	var player := board._scene_player
	var win := player.get_window()
	var initial: int = board._canvas.editor_percent
	board.seek(1.0)
	await _settle()
	var menu := await _open(win,player.surface.get_global_rect().get_center())
	_check(menu != null,"映像の右クリック")
	if not menu:
		return
	var zoom := menu.get_node_or_null("StoryPlayerZoom") as PopupMenu
	_check(zoom != null and zoom.item_count == 8 and zoom.is_item_checked(0),"映像の倍率8段階")
	if not zoom:
		menu.hide()
		return
	for i in range(1,8):
		zoom.id_pressed.emit(zoom.get_item_id(i))
		var scale := player.surface._stage_view().x.x * win.get_stretch_transform().x.length()
		_check(is_equal_approx(scale,zoom.get_item_id(i)*0.01),"表示倍率 "+zoom.get_item_text(i))
		if separate and i in [1,3]:
			await _settle()
			var image := win.get_texture().get_image()
			var width := 0
			var y := int(player.surface.get_global_rect().get_center().y - 150 * scale)
			for x in image.get_width():
				if image.get_pixel(x,y).r > 0.5:
					width += 1
			_check(absf(width - 300 * scale) < 3, "白円の実描画幅 " + str(width))
	_check(board._canvas.editor_percent == initial,"編集倍率は独立")
	menu.hide()
	await _settle()
	var lens := player.controls.get_child(7) as Button
	var hover := InputEventMouseMotion.new()
	hover.position = lens.get_global_rect().get_center()
	win.push_input(hover,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = hover.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		win.push_input(click,true)
	await _settle()
	zoom = win.find_child("StoryPlayerZoom",true,false) as PopupMenu
	_check(zoom != null and zoom.is_item_checked(7),"ルーペと映像で倍率を共有")
	if zoom:
		zoom.id_pressed.emit(0)
		zoom.hide()
	await _settle()
	_check(player.surface.editor_percent == 0,"WindowSizeに戻す")
	player._action(10)
	player.scrub.value = 2.0
	for linked in [false,true]:
		if linked:
			player._action(10)
		await _settle()
		menu = await _open(win,player.scrub.get_global_rect().get_center())
		_check(menu != null and menu.item_count==7 and menu.get_item_text(6)=="指定時間に移動" and not menu.is_item_disabled(6),"操作部は配置を含まない7項目")
		if not menu:
			return
		menu.hide()
		menu.id_pressed.emit(6)
		await _settle()
		var dialog := win.get_node_or_null("StorySeekDialog") as Window
		_check(dialog != null,"操作した窓で時刻を指定")
		if not dialog:
			return
		_check(dialog.frames.text == str(int(board.MARKER_FPS * (1 if linked else 2))),"シーン再生位置から入力")
		dialog.frames.text = str(int(board.MARKER_FPS * 3))
		dialog.frames.text_changed.emit(dialog.frames.text)
		dialog.ok.pressed.emit()
		await _settle()
		_check(is_equal_approx(player.surface.seconds,3.0),"下見を移動")
		_check(is_equal_approx(board.time,3.0 if linked else 1.0),"連動設定を尊重")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if separate and root.size.x==1920 and not path.is_empty():
		win.get_texture().get_image().save_png(path)


# 別窓で時刻を入力中に親のシーン一覧から切り替える。表示名も内容も同じ別の面を区別する。
func _seek_scene_guard() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene := {"scene_name":"同名", "duration":8.0, "tracks":[]}
	var a := {"id":"a", "shot":scene}
	var b := {"id":"b", "shot":scene.duplicate(true)}
	var c := {"id":"c", "shot":{"scene_name":"別名", "duration":5.0, "tracks":[]}}
	var model := {"duration":8.0, "tracks":[], "editor_scenes":[a,b,c]}
	board.edit_shot(model)
	board._panel_layout._set_open("player", true)
	board._panel_layout._detach("player")
	await _settle()
	var player := board._scene_player
	var win := player.get_window()
	if win != root:
		win.size = Vector2i(850, 480)
		await _settle()
	var nav := board._navigation
	var original := model.duplicate(true)
	var parent_history := board.get_edit_history()
	_check(win != root and win.visible and Board.Cuts.validate(model).is_empty(), "分離したシーン再生と検査用の作品")
	for linked in [false,true]:
		if player.follow != linked:
			player._action(10)
		nav.switch_scene(board, b)
		board.seek(0.75)
		nav.switch_scene(board, a)
		board.seek(2.25)
		await _settle()
		for route in ["切替","再入場","往復"]:
			var label: String = route + (" 連動" if linked else " 独立")
			if route == "再入場":
				nav.switch_scene(board, a)
				_check(board.time == 2.25, "元の面の編集位置を維持")
			elif route == "往復":
				board.seek(2.25)
			if not linked:
				player.scrub.value = 1.5
			player._action(6)
			await _settle()
			var dialog := win.get_node_or_null("StorySeekDialog") as Window
			_check(dialog != null and dialog.visible and is_same(board.shot, a.shot), label + " 元の面で開く")
			if not dialog:
				continue
			dialog.frames.text = "210"
			dialog.frames.text_changed.emit("210")
			_check(dialog.seconds.text == "3.5" and not dialog.ok.disabled, label + " 有効な時刻")
			if route == "切替":
				nav.switch_scene(board, b)
				_check(is_same(board.shot, b.shot) and board.time == 0.75 and player.scrub.value == 0.75,
					label + " 同名の別の面")
			elif route == "往復":
				nav.switch_scene(board, c)
				_check(is_same(board.shot, c.shot), label + " 別名の面を経由")
				nav.switch_scene(board, a)
			var history := board.get_edit_history()
			dialog.ok.pressed.emit()
			await _settle()
			_check(not is_instance_valid(dialog), label + " 入力窓を閉じる")
			if route == "切替":
				_check(is_same(board.shot, b.shot) and board.time == 0.75 and player.scrub.value == 0.75
					and player.surface.seconds == 0.75 and player.clock.text == "00:00:00.75", label + " 移動しない")
			else:
				_check(is_same(board.shot, a.shot) and board.time == (3.5 if linked else 2.25)
					and player.scrub.value == 3.5 and player.surface.seconds == 3.5
					and player.clock.text == "00:00:03.50", label + " 元の面で指定どおり移動")
			_check(board.get_edit_history() == history and not board.is_edit_dirty() and not board._playing
				and model == original, label + " 作品・履歴・再生状態を維持")
	nav.back_to(board, 0)
	board._focus_seek()
	await _settle()
	var normal := root.get_node_or_null("StorySeekDialog") as Window
	_check(normal != null and normal.visible, "通常の時刻指定は親側")
	if normal:
		normal.seconds.text = "1.25"
		normal.seconds.text_changed.emit("1.25")
		normal.seconds.text_submitted.emit("1.25")
		await _settle()
		_check(board.time == 1.25 and not is_instance_valid(normal), "通常の時刻指定も確定できる")
	_check(model == original and board.get_edit_history() == parent_history and not board.is_edit_dirty(), "親の履歴も維持")
	board._panel_layout._integrate("player")
	await _settle()
	board.free()
