extends "res://tests/editor_issue_1646_preview_context.gd"

const PreviewMenu := preload("res://scripts/strategy/cutscene_preview_context.gd")


func _run() -> void:
	var popup_only := "--monitor-popup-release-only" in OS.get_cmdline_user_args()
	if popup_only and DisplayServer.get_name() == "headless":
		root.gui_embed_subwindows = true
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
		if popup_only:
			await _exercise_monitor_popup_boundaries(extent, file)
			continue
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
			if DisplayServer.has_feature(DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER) and OS.get_name() == "Windows":
				await _exercise_tip_motion(board)
			_check(board.shot==original and board.get_edit_history()==history,"作品と履歴を変更しない")
			_check(AudioServer.get_bus_volume_db(0)==master,"全体の音量を変更しない")
		board._panel_layout._integrate("preview")
		await _settle()
		_check(board._preview_row.volume.percent==40,"統合後にも維持")
		if DisplayServer.has_feature(DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER) and OS.get_name() == "Windows":
			await _tip_motion_rejoin(board)
			await _tip_motion_player(board)
		board.free()
		await _exercise_monitor_popup_boundaries(extent, file)
	print("試聴音量 成功 %d 件、失敗 %d 件" % [passed, failed])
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


# 既存の案内表示を本物のポップアップで調べる。別ウィンドウも、その窓だけに入力する。
func _exercise_tip_motion(board: Board) -> void:
	var row := board._preview_row
	var key: Button = row.volume.key
	var other: Button = row.next
	var win := key.get_window()
	var point := key.get_global_rect().get_center()
	var away := other.get_global_rect().get_center()
	var one := win.get_screen_transform().affine_inverse().basis_xform(Vector2.RIGHT)
	var hint := key.tooltip_text
	var parent_hint := row.tooltip_text
	var keep := is_accessibility_enabled() or DisplayServer.accessibility_screen_reader_active() != 0
	var expected_at := OS.get_environment("VAHREN_TOOLTIP_EXPECT_AT")
	if not expected_at.is_empty():
		_check(is_accessibility_enabled() == (expected_at == "on"), "実効アクセシビリティ状態")
	print("TIP mode=", keep, " effective_at=", is_accessibility_enabled(), " reader=",
		DisplayServer.accessibility_screen_reader_active(), " screen=", win.size, " logical=", root.content_scale_size)
	# 子に案内がない時でも、同じ案内を持つ親が一瞬見えないことを確認する。
	row.tooltip_text = hint
	_tip_motion_move(win, away, away - point)
	await process_frame
	_tip_motion_move(win, point, point - away)
	var tip := await _tip_motion_wait(key)
	_check(tip != 0 and win.gui_get_hovered_control() == key, "案内を表示して対象を確認")
	if tip == 0:
		row.tooltip_text = parent_hint
		return
	_tip_motion_move(win, point, one)
	await process_frame
	_check(_tip_motion_showing(key, hint) == tip, "同じ座標では差分が通知されても表示を維持")
	var before := [board.shot.duplicate(true), board.get_edit_history(), board.time, board.selected,
		board._playing, row.volume.percent, AudioServer.get_bus_volume_db(0), key.accessibility_name]
	_tip_motion_move(win, point + one, Vector2.ZERO)
	await process_frame
	await process_frame
	_check(win.gui_get_hovered_control() == key and key.tooltip_text == hint, "移動後も同じ操作対象と恒久案内")
	_check(_tip_motion_showing(row, hint) == 0, "親の同じ案内に置き換えない")
	var shown := _tip_motion_showing(key, hint)
	if keep:
		_check(shown == tip, "支援機能の経路では通常表示を維持")
	else:
		_check(shown == 0, "同一ボタン内の座標移動で表示済み案内を閉じる")
		if shown == 0:
			_tip_motion_move(win, point + one * 2.0, one)
			await process_frame
			_tip_motion_move(win, point + one * 3.0, one)
			var renewed := await _tip_motion_wait(key)
			_check(renewed != 0 and renewed != tip, "静止後は余分な入力なしで案内を再表示")
	row.tooltip_text = parent_hint
	_tip_motion_move(win, away, away - point)
	await process_frame
	await process_frame
	_check(win.gui_get_hovered_control() == other and _tip_motion_showing(key, hint) == 0, "別ボタンで元の案内を閉じる")
	_tip_motion_move(win, point, point - away)
	var returned := await _tip_motion_wait(key)
	_check(returned != 0 and returned != tip, "戻った場所で新しい案内を表示")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		win.push_input(click, true)
		await process_frame
		_check(row.volume._dragging == down, "既存の左ボタン操作を妨げない")
	_check(_tip_motion_showing(key, hint) == 0, "押下後は案内を閉じる")
	_tip_motion_move(win, away, away - point)
	await process_frame
	_tip_motion_move(win, point, point - away)
	var focus_tip := await _tip_motion_wait(key)
	if focus_tip != 0:
		var had_focus := win.has_focus()
		win.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		await process_frame
		await process_frame
		_check(_tip_motion_showing(key, hint) == 0 and win.has_focus() == had_focus,
			"試験用の内部通知で閉じ、実ウィンドウのフォーカスを奪わない")
	else:
		_check(false, "フォーカス対照の開始時に案内を表示")
	_tip_motion_move(win, away, away - point)
	await _tip_motion_disabled(key, win, point, away, one, keep)
	if win != root:
		await _tip_motion_relocated(key, win, point, away, one, keep)
	_check(before == [board.shot, board.get_edit_history(), board.time, board.selected, board._playing,
		row.volume.percent, AudioServer.get_bus_volume_db(0), key.accessibility_name],
		"案内操作だけでは作品、選択、再生、履歴、音量、読み上げ用の名前は変化しない")


func _tip_motion_move(win: Window, position: Vector2, relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = relative
	win.push_input(motion, true)


func _tip_motion_showing(owner: Control, hint: String) -> int:
	for popup in owner.get_children(true):
		if popup is PopupPanel and popup.visible and popup.theme_type_variation == &"TooltipPanel":
			for label in popup.get_children(true):
				if label is Label and label.is_visible_in_tree() and label.theme_type_variation == &"TooltipLabel" and label.text == hint:
					return popup.get_instance_id()
	return 0


func _tip_motion_wait(key: Button) -> int:
	var deadline := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline:
		var tip := _tip_motion_showing(key, key.tooltip_text)
		if tip != 0:
			return tip
		await process_frame
	return 0


func _tip_motion_disabled(key: Button, win: Window, point: Vector2, away: Vector2, one: Vector2, keep: bool) -> void:
	key.disabled = true
	await process_frame
	_tip_motion_move(win, point, point - away)
	var old := await _tip_motion_wait(key)
	_tip_motion_move(win, point, Vector2.ZERO)
	await process_frame
	_tip_motion_move(win, point + one, one)
	await process_frame
	var unchanged := _tip_motion_showing(key, key.tooltip_text)
	_check(old != 0 and unchanged == old, "一時的な無効化では従来の案内を残す")
	key.disabled = false
	_tip_motion_move(win, away, away - point)
	await process_frame
	_tip_motion_move(win, point, point - away)
	var resumed := await _tip_motion_wait(key)
	_check(resumed != 0 and resumed != old, "再有効化・再入場で案内を正常に再表示")
	_tip_motion_move(win, point, Vector2.ZERO)
	await process_frame
	_tip_motion_move(win, point + one, one)
	await process_frame
	await process_frame
	_check(_tip_motion_showing(key, key.tooltip_text) == (resumed if keep else 0), "再有効化後の座標移動も環境に応じて扱う")
	_tip_motion_move(win, away, away - point)


func _tip_motion_relocated(key: Button, win: Window, point: Vector2, away: Vector2, one: Vector2, keep: bool) -> void:
	await process_frame
	_tip_motion_move(win, point, point - away)
	var tip := await _tip_motion_wait(key)
	_tip_motion_move(win, point, Vector2.ZERO)
	await process_frame
	var before := win.position
	var old_pixel := Vector2i((win.get_screen_transform() * point).round())
	win.position = before + Vector2i(8, 0)
	var moved := win.position != before
	var first := point + one
	var new_pixel := Vector2i((win.get_screen_transform() * first).round())
	_tip_motion_move(win, first, one)
	await process_frame
	await process_frame
	_check(moved and old_pixel != new_pixel and tip != 0 and win.gui_get_hovered_control() == key
		and _tip_motion_showing(key, key.tooltip_text) == tip, "別窓の位置が変わった直後は基準だけ取り直す")
	_tip_motion_move(win, first + one, one)
	await process_frame
	await process_frame
	_check(_tip_motion_showing(key, key.tooltip_text) == (tip if keep else 0), "窓移動の後の通常のマウス移動を扱う")
	win.position = before
	_tip_motion_move(win, away, away - point)
	await process_frame


func _tip_motion_rejoin(board: Board) -> void:
	var row := board._preview_row
	var key: Button = row.volume.key
	var point := key.get_global_rect().get_center()
	var away := row.next.get_global_rect().get_center()
	_tip_motion_move(root, away, away - point)
	await process_frame
	_tip_motion_move(root, point, point - away)
	var tip := await _tip_motion_wait(key)
	_check(key.get_window() == root and tip != 0 and root.gui_get_hovered_control() == key,
		"再統合後は元の窓に正しい案内を出す")
	_tip_motion_move(root, away, away - point)
	await process_frame


func _tip_motion_player(board: Board) -> void:
	var layout := board._panel_layout
	var player := board._scene_player
	layout._set_open("player", true)
	await _settle()
	for detached in [false, true]:
		if detached:
			layout._detach("player")
			await _settle()
			player.get_window().size = Vector2i(1359, 320)
			await _settle()
		var key: Button = player.volume.key
		var hint := key.get_tooltip(key.size / 2.0)
		var win := key.get_window()
		var point := key.get_global_rect().get_center()
		var away := player.next.get_global_rect().get_center()
		_tip_motion_move(win, away, away - point)
		await process_frame
		_tip_motion_move(win, point, point - away)
		var tip := await _tip_motion_wait(key)
		var one := win.get_screen_transform().affine_inverse().basis_xform(Vector2.RIGHT)
		_tip_motion_move(win, point, Vector2.ZERO)
		await process_frame
		_tip_motion_move(win, point + one, one)
		await process_frame
		await process_frame
		_check((win != root) == detached and key != board._preview_row.volume.key
			and win.gui_get_hovered_control() == key and tip != 0
			and not hint.is_empty() and key.get_tooltip(key.size / 2.0) == hint
			and key.tooltip_text == hint and _tip_motion_showing(key, hint) == tip,
			"対象外のシーン再生の音量は固有の案内と移動時の表示を維持")
		_tip_motion_move(win, away, away - point)
	layout._integrate("player")
	layout._set_open("player", false)
	await _settle()


# 中身を書き換えず、入力が実際にどのViewportまで届いたかだけを数える。
class MonitorPopupTap:
	extends Node
	var releases := 0

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			releases += 1


func _monitor_popup_frames() -> void:
	await process_frame
	await process_frame
	await process_frame


func _exercise_monitor_popup_boundaries(extent: Vector2i, wave: String) -> void:
	for detached in [false, true]:
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[
			{"id":"sound","kind":"audio","layer":1,"source":wave,"start":0.0,"end":5.0,"properties":{"volume":0.8}}]})
		board.seek(2.5)
		if detached:
			board._panel_layout._detach("preview")
			await _monitor_popup_frames()
			board._preview_row.get_window().size = Vector2i(850, 470)
			board._preview_row.get_window().position = Vector2i(130, 98)
		await _monitor_popup_frames()
		for route in ["ordinary", "transport-held", "stage-held", "volume-held", "transport-idle", "stage-idle"]:
			await _monitor_popup_case(board, extent, detached, route)
		board.free()
		await _monitor_popup_frames()


func _monitor_popup_mouse(win: Window, point: Vector2, motion: bool, pressed: bool, mask: int) -> void:
	var receiver := root if win != root and win.is_embedded() else win
	var pos := point if receiver == win else Vector2(win.position) + win.get_final_transform() * point
	var event: InputEventMouse
	if motion:
		var move := InputEventMouseMotion.new()
		move.relative = Vector2(0, -8) if mask else Vector2.RIGHT
		event = move
	else:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		event = click
	event.position = pos
	event.global_position = pos
	event.window_id = receiver.get_window_id()
	event.button_mask = mask
	receiver.push_input(event, true)


func _monitor_popup_audio(board: Board) -> Array:
	var sound: AudioStreamPlayer = board._canvas._playing.get("sound")
	if not is_instance_valid(sound) or not sound.playing or not sound.has_stream_playback():
		return []
	return [sound.get_instance_id(), sound.get_stream_playback().get_instance_id(), sound.volume_linear,
		sound.bus, AudioServer.get_bus_volume_db(0)]


func _monitor_popup_case(board: Board, extent: Vector2i, detached: bool, route: String) -> void:
	var row := board._preview_row
	var volume := row.volume
	var key: Button = volume.key
	var win := key.get_window()
	var tag := "%s 分離=%s %s" % [extent, detached, route]
	volume._cancel()
	volume._set_percent(60)
	var now := board.time
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var selected := board.selected
	var playing := board._playing
	var stage := board._preview_stage
	var start := key.get_global_rect().get_center()
	var moved := start - Vector2(0, 8)
	var away := row.scrub.get_global_rect().get_center()
	_check(win.visible and detached == (win != root) and key.get_global_rect().has_point(moved) and not key.get_global_rect().has_point(away),
		tag + " 実際の音量ボタンと非対象位置")
	board._canvas.seek(now, true)
	await create_timer(0.075).timeout
	var sound := _monitor_popup_audio(board)
	_check(not sound.is_empty(), tag + " 無音素材の有効な試聴ハンドル")
	var key_releases: Array[int] = []
	var key_zero_moves: Array[int] = []
	var observer := func(event: InputEvent):
		if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			key_releases.append(1)
		if event is InputEventMouseMotion and event.button_mask == 0:
			key_zero_moves.append(1)
	key.gui_input.connect(observer)
	var held := not route.ends_with("-idle")
	var expected := 64 if held else 60
	if held:
		_monitor_popup_mouse(win, start, true, false, 0)
		_monitor_popup_mouse(win, start, false, true, MOUSE_BUTTON_MASK_LEFT)
		_monitor_popup_mouse(win, moved, true, false, MOUSE_BUTTON_MASK_LEFT)
		await process_frame
	_check(volume._dragging == held and volume.readout.visible == held and volume.percent == expected,
		tag + " 開く前の実際の押下状態と数値")
	if route == "ordinary":
		_monitor_popup_mouse(win, moved, false, false, 0)
		await _monitor_popup_frames()
		_check(key_releases.size() == 1 and not volume._dragging and not volume.readout.visible,
			tag + " 通常の解放は元の音量ボタンに一度届く")
	else:
		if route.begins_with("transport"):
			_check(PreviewMenu.open(row.play, board), tag + " 通常の再生右メニュー入口")
		elif route.begins_with("stage"):
			_check(PreviewMenu.open(stage, board), tag + " 通常の映像面右メニュー入口")
		else:
			_check(PreviewMenu.open(key, board), tag + " 通常の音量右メニュー入口")
		await _monitor_popup_frames()
		var found := win.find_children("StoryPanelMenu", "PopupMenu", true, false).filter(func(m: Window): return m.visible)
		var menu: PopupMenu = found[0] if found.size() == 1 else null
		var valid := menu != null and menu.get_parent().get_window() == win and menu.item_count > 0
		if valid and route.begins_with("transport"):
			valid = menu.item_count == 9 and menu.get_item_text(0) == "再生" and menu.get_item_text(6) == "指定時間に移動"
		elif valid and route.begins_with("stage"):
			valid = menu.get_item_text(0) == "貼り付け"
		elif valid:
			valid = menu.item_count == 11 and menu.get_item_text(0) == "0%"
		_check(valid, tag + " 同じ窓に既存の正しいメニューが残る")
		_check(not volume._dragging and not volume.readout.visible and volume.percent == expected,
			tag + " メニューを開くと数値は保ち保持と表示だけ終了")
		if valid:
			var tap := MonitorPopupTap.new()
			menu.add_child(tap)
			var actions: Array[int] = []
			menu.id_pressed.connect(func(id: int): actions.append(id))
			var event := InputEventMouseButton.new()
			event.position = Vector2(18, 20)
			event.window_id = menu.get_window_id()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = false
			menu.push_input(event, true)
			await process_frame
			_check(is_instance_valid(tap) and tap.get_viewport() == menu and tap.releases == 1
				and key_releases.is_empty() and actions.is_empty(), tag + " 解放はメニューだけで処理し項目を実行しない")
			if is_instance_valid(menu) and menu.visible:
				menu.hide()
			await _monitor_popup_frames()
		var moves_before := key_zero_moves.size()
		_monitor_popup_mouse(win, away, true, false, 0)
		await _monitor_popup_frames()
		_check(key_zero_moves.size() == moves_before and not volume._dragging and not volume.readout.visible,
			tag + " ボタン外の無押下移動を復帰条件にしない")
	_check(volume.percent == expected and is_equal_approx(board.time, now) and board._playing == playing
		and board.shot == shot and board.get_edit_history() == history and not board.is_edit_dirty()
		and board.selected == selected and _monitor_popup_audio(board) == sound, tag + " 時計・再生・作品・履歴・選択・音を維持")
	key.gui_input.disconnect(observer)
	volume._cancel()
	board._canvas.seek(now, false)
