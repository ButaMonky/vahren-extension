extends "res://tests/editor_issue_1646_preview_context.gd"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var focus_seek := "--seek-negative-fraction-only" in args
	var source_close_only := "--player-seek-source-close-only" in args
	if focus_seek and source_close_only:
		printerr("時刻指定試験の焦点モードは同時に指定できません。")
		quit(2)
		return
	if source_close_only and DisplayServer.get_name() == "headless":
		root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		if focus_seek:
			await _seek_negative_fraction_controls()
			continue
		if source_close_only:
			await _check_seek_source_close(extent)
			continue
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
		# 一枚絵の立ち絵は X・Y が絵の中央。足元を前と同じ y=540 に置くため、絵の高さ100×拡大率3÷2 だけ上げる。
		board.edit_shot({"duration":5.0,"tracks":[{"kind":"portrait","id":"circle","source":file,
			"start":0.0,"end":5.0,"properties":{"x":960.0,"y":540.0 - 100.0 * 3.0 * 0.5,"scale":3.0}}]})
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
		await _seek_negative_fraction_controls()
		await _check_seek_source_close(extent)
	print("シーン再生操作 成功 %d 件、失敗 %d 件" % [passed, failed])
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


# 編集側と再生側の入力窓で、負小数と本当の0を区別する。
func _seek_negative_fraction_controls() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 5.0, "tracks": []})
	board._panel_layout._set_open("player", true)
	await process_frame
	await process_frame
	await _seek_negative_inputs(board, false, true)
	for separated in [false, true]:
		if separated:
			board._panel_layout._detach("player")
			await process_frame
			await process_frame
			var owner_window: Window = board._scene_player.get_window()
			_check(owner_window != root and owner_window.visible, "負数対照の分離表示")
			if owner_window != root:
				owner_window.size = Vector2i(850, 480)
		await _seek_negative_inputs(board, true, true)
		await _seek_negative_inputs(board, true, false)
	board._panel_layout._integrate("player")
	await process_frame
	board.free()


# 負小数を先頭と誤認すると見逃せないよう、毎回途中の位置から確定する。
func _seek_negative_inputs(board: Board, from_player: bool, linked: bool) -> void:
	var player: Control = board._scene_player
	if from_player and player.follow != linked:
		player._action(10)
	var cases := [
		[true, ["-0.5"], -1, "0"],
		[false, ["-0.001"], -1, "0"],
		[false, ["-0.0166666666666667"], -1, "0"],
		[true, ["-1"], -1, "-0.016667"],
		[false, ["-1"], -1, "-59"],
		[true, ["0"], 0, "0"],
		[false, ["0"], 0, "0"],
		[true, ["-0.0"], 0, "0"],
		[false, ["0.001"], 0, "0"],
		[true, ["85.9"], 85, "1.416667"],
		[false, ["0.05"], 3, "3"],
		[true, ["1200"], 299, "20"],
		[false, ["20"], 299, "1200"],
		[false, ["-0.001", "0.25"], 15, "15"],
		[true, ["3", "-0.5"], -1, "0"],
	]
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	for row in cases:
		var as_frame: bool = row[0]
		var input_values: Array = row[1]
		var destination: int = row[2]
		var paired_text: String = row[3]
		board.seek(2.0)
		if not linked:
			player.seek_frame(1.5)
		await process_frame
		var win: Window = player.get_window() if from_player else board._timeline.get_window()
		var initial: int = 120 if linked else 90
		var mode := "再生・%s・%s" % ["統合" if win == root else "分離", "連動" if linked else "独立"] if from_player else "編集"
		var detail := "%s %s %s %s" % [root.content_scale_size, mode, "コマ" if as_frame else "秒", str(input_values)]
		_check(board.time == 2.0 and (not from_player or is_equal_approx(player.scrub.value, initial / float(board.MARKER_FPS))), detail + " 途中から開始")
		if from_player:
			player._action(6)
		else:
			board._focus_seek()
		await process_frame
		var dialog := win.get_node_or_null("StorySeekDialog") as Window
		_check(dialog != null and dialog.visible and dialog.frames.text == str(initial), detail + " 操作した窓と入力初期値")
		if not dialog:
			continue
		var field: LineEdit = dialog.frames if as_frame else dialog.seconds
		var other: LineEdit = dialog.seconds if as_frame else dialog.frames
		for value: String in input_values:
			field.text = value
			field.text_changed.emit(value)
		_check(not dialog.ok.disabled and other.text == paired_text, detail + " 従来の変換表示")
		if as_frame:
			dialog.ok.pressed.emit()
		else:
			field.text_submitted.emit(field.text)
		await process_frame
		await process_frame
		_check(not is_instance_valid(dialog), detail + " 確定後に閉じる")
		var editor_frame: int = destination if destination >= 0 and linked else 120
		var player_frame: int = destination if destination >= 0 else initial
		_check(is_equal_approx(board.time, editor_frame / float(board.MARKER_FPS))
			and (not from_player or (is_equal_approx(player.scrub.value, player_frame / float(board.MARKER_FPS))
			and is_equal_approx(player.surface.seconds, player_frame / float(board.MARKER_FPS)))), detail + " 誤って先頭に移動しない")
		_check(board.shot == shot and board.get_edit_history() == history and not board.is_edit_dirty()
			and not board._playing, detail + " 作品・履歴・未保存状態・停止を保つ")


# 再生側の表示を明示的に閉じた後、残った時刻指定を別の操作へ持ち越さない。
func _check_seek_source_close(extent: Vector2i) -> void:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var pcm := PackedByteArray()
	pcm.resize(22050 * 9 * 2)
	wave.data = pcm
	var path := ProjectSettings.globalize_path("user://player-seek-source-close.wav")
	if wave.save_to_wav(path) != OK:
		_check(false, "閉鎖前後の無音素材")
		return
	for detached in [false, true]:
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"sound","kind":"audio","layer":1,"source":path,"start":0.0,"end":8.0,"properties":{"volume":0.73}}]})
		var layout: Control = board._panel_layout
		var player: Control = board._scene_player
		layout._set_open("player", true)
		await _seek_source_frames()
		if detached:
			layout._detach("player")
			await _seek_source_frames()
			player.get_window().size = Vector2i(850,480)
			await _seek_source_frames()
		for linked in [false, true]:
			var label := "%s / 分離=%s / 連動=%s" % [extent, detached, linked]
			_check((player.get_window()!=root) == detached and player.is_visible_in_tree(), label + " 実際の再生パネル")
			await _seek_source_close_cases(board, layout, player, linked, label)
			await _seek_source_audio_sentinel(board, layout, player, linked, label)
			if detached:
				await _seek_source_hidden_editor(board, layout, player, linked, label)
			else:
				await _seek_source_hidden_tab(board, layout, player, linked, label)
		board.free()
		await _seek_source_frames()


func _seek_source_frames() -> void:
	await process_frame
	await process_frame


func _seek_source_open(board: Board, player: Control) -> Window:
	player._action(6)
	var dialog := player.get_window().get_node_or_null(^"StorySeekDialog") as Window
	if dialog != null:
		dialog.seconds.text = "4.5"
		dialog.seconds.text_changed.emit("4.5")
	return dialog


func _seek_source_reset(board: Board, layout: Control, player: Control, linked: bool) -> void:
	board.pause()
	layout._set_open("player", true)
	await _seek_source_frames()
	player.follow = linked
	board.seek(2.5)
	if not linked:
		player.seek_frame(1.75)


func _seek_source_close_cases(board: Board, layout: Control, player: Control, linked: bool, label: String) -> void:
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	for reopen in [false, true]:
		await _seek_source_reset(board, layout, player, linked)
		var old := _seek_source_open(board, player)
		await _seek_source_frames()
		var valid: bool = is_instance_valid(old) and old.visible and old.get_parent() == player.get_window() \
			and not old.ok.disabled and old.frames.text == "270"
		_check(valid, label + " 閉鎖前は起動元の有効な入力")
		if not valid:
			continue
		layout._set_open("player", false)
		_check(not player.is_visible_in_tree(), label + " 元のパネルを閉鎖")
		if reopen:
			layout._set_open("player", true)
		var local_before: float = player.scrub.value
		# 待機中の旧確定が到着しても、非表示の窓への物理クリックとは扱わない。
		if is_instance_valid(old):
			old.ok.pressed.emit()
		await _seek_source_frames()
		_check(not is_instance_valid(old) and is_equal_approx(board.time,2.5) \
			and is_equal_approx(player.scrub.value,local_before), label + " 閉鎖で旧確定を取り消す 再表示=" + str(reopen))
		if is_instance_valid(old):
			old.close_requested.emit()
			await _seek_source_frames()
	await _seek_source_reset(board, layout, player, linked)
	var origin := player.get_window()
	var fresh := _seek_source_open(board, player)
	layout._set_open("system", true)
	await _seek_source_frames()
	var fresh_valid := is_instance_valid(fresh) and fresh.visible and fresh.get_parent() == origin and player.get_window() == origin
	_check(fresh_valid, label + " 再表示後の新規入力は別パネルの並べ直しで取り消さない")
	if fresh_valid:
		fresh.ok.pressed.emit()
		await _seek_source_frames()
		_check(not is_instance_valid(fresh) and is_equal_approx(board.time,4.5 if linked else 2.5) \
			and is_equal_approx(player.scrub.value,4.5), label + " 新規入力だけ正しい時計を移動")
	layout._set_open("system", false)
	_check(board.shot==shot and board.get_edit_history()==history and not board.is_edit_dirty(), label + " 時刻指定で編集内容・履歴は不変")


func _seek_source_audio_player(board: Board) -> AudioStreamPlayer:
	var sound: AudioStreamPlayer = board._canvas._playing.get("sound")
	return sound if is_instance_valid(sound) and sound.playing and sound.has_stream_playback() else null


func _seek_source_audio_sentinel(board: Board, layout: Control, player: Control, linked: bool, label: String) -> void:
	await _seek_source_reset(board, layout, player, linked)
	layout._set_open("player", false)
	board._toggle()
	board.set_process(false) # 自動で時計を進めず、再生フラグとDummy音声は実際に動かす。
	await create_timer(0.07).timeout
	var sound := _seek_source_audio_player(board)
	_check(board._playing and sound != null, label + " 編集側の無音プレーヤーが実際に稼働")
	if sound == null:
		board.pause()
		return
	var playback := sound.get_stream_playback()
	var gain := sound.volume_linear
	var before: float = board.time
	var host := player.get_window()
	var stale := _seek_source_open(board,player)
	await _seek_source_frames()
	var current := _seek_source_audio_player(board)
	_check(not is_instance_valid(stale) and host.get_node_or_null(^"StorySeekDialog")==null \
		and board._playing and is_equal_approx(board.time,before) and current==sound \
		and current.get_stream_playback()==playback and is_equal_approx(current.volume_linear,gain), \
		label + " 閉じた再生パネルでは遅れた起動が編集の再生と音を止めない")
	if is_instance_valid(stale):
		stale.close_requested.emit()
		await _seek_source_frames()
	layout._set_open("player", true)
	if not board._playing:
		board._toggle()
		board.set_process(false)
	else:
		# 統合枠の付け直しで外れた音も、無効にした自動時計の代わりに次の描画で戻す。
		board._render_time()
	await create_timer(0.07).timeout
	var active := board._playing and _seek_source_audio_player(board) != null
	var normal := _seek_source_open(board, player)
	await _seek_source_frames()
	_check(active and is_instance_valid(normal) and normal.visible and not board._playing \
		and _seek_source_audio_player(board)==null and is_equal_approx(board.time,before), \
		label + " 表示中に開く場合は従来どおり編集再生と音を停止")
	if is_instance_valid(normal):
		normal.close_requested.emit()
		await _seek_source_frames()
		_check(not is_instance_valid(normal) and not board._playing and is_equal_approx(board.time,before), \
			label + " 通常の取消でシークや再開を行わない")


# タブで隠れているだけのときは入力を残すが、続けて明示的に閉じたら旧入力は取消。
func _seek_source_hidden_tab(board: Board, layout: Control, player: Control, linked: bool, label: String) -> void:
	await _seek_source_reset(board,layout,player,linked)
	layout._set_open("system",true)
	await _seek_source_frames()
	var old := _seek_source_open(board, player)
	await _seek_source_frames()
	var initial: bool = is_instance_valid(old) and old.visible and old.get_parent()==player.get_window() \
		and player.is_visible_in_tree() and not old.ok.disabled
	_check(initial,label + " タブ対照の入力が表示中")
	if not initial:
		layout._set_open("system",false)
		return
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	layout._join("player",{})
	layout._join("system",layout._group_of("player"))
	_check(not player.is_visible_in_tree() and not layout._closed.has("player") and is_instance_valid(old) \
		and old.visible,label + " 別タブで隠すだけなら既存入力を取り消さない")
	layout._set_open("player",false)
	var pending: bool = is_instance_valid(old) and old.visible
	layout._set_open("player",true)
	var before: float = player.scrub.value
	if is_instance_valid(old):
		old.ok.pressed.emit()
	await _seek_source_frames()
	_check(not pending and not is_instance_valid(old) and is_equal_approx(board.time,2.5) \
		and is_equal_approx(player.scrub.value,before), label + " 既に隠れているタブの明示閉鎖も古い確定を無効にする")
	if is_instance_valid(old):
		old.close_requested.emit()
	layout._set_open("system",false)
	await _seek_source_frames()
	var fresh := _seek_source_open(board,player)
	await _seek_source_frames()
	var valid := is_instance_valid(fresh) and fresh.visible and fresh.get_parent()==player.get_window()
	_check(valid,label + " タブ閉鎖後に開いた新規入力は現在の起動元に出る")
	if valid:
		fresh.ok.pressed.emit()
		await _seek_source_frames()
	_check(valid and not is_instance_valid(fresh) and is_equal_approx(board.time,4.5 if linked else 2.5) \
		and is_equal_approx(player.scrub.value,4.5) and board.shot==shot \
		and board.get_edit_history()==history and not board.is_edit_dirty(),label + " 新規入力だけを確定し履歴は不変")


# 分離窓の親が隠れても、明示閉鎖されるまでは現在の入力を保持する。
func _seek_source_hidden_editor(board: Board, layout: Control, player: Control, linked: bool, label: String) -> void:
	await _seek_source_reset(board, layout, player, linked)
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var origin := player.get_window()
	var old := _seek_source_open(board, player)
	await _seek_source_frames()
	var initial: bool = origin != root and is_instance_valid(old) and old.visible and old.get_parent() == origin and not old.ok.disabled
	_check(initial, label + " 分離元に既存入力が表示中")
	if not initial:
		return
	board.hide()
	await _seek_source_frames()
	_check(not origin.visible and not layout._closed.has("player") and is_instance_valid(old) and old.visible,
		label + " エディターを隠すだけなら既存入力を取り消さない")
	board.show()
	await _seek_source_frames()
	_check(origin.visible and is_instance_valid(old) and old.visible and old.get_parent() == origin,
		label + " エディター再表示で同じ入力を保持")
	board.hide()
	await _seek_source_frames()
	# 同一フレームの明示閉鎖・再表示と、遅れてきた旧ボタン通知を分離して確認する。
	var hides := [0]
	var sources: Array[Control] = []
	var count_close := func(source: Control): sources.append(source)
	var observes_close := layout.has_signal(&"player_closed")
	if observes_close:
		layout.connect(&"player_closed", count_close)
	if is_instance_valid(old):
		old.visibility_changed.connect(func():
			if not old.visible:
				hides[0] += 1)
	layout._set_open("player", false)
	layout._set_open("player", false)
	if observes_close:
		layout.disconnect(&"player_closed", count_close)
	_check(not observes_close or sources == [player], label + " 明示閉鎖通知は起動元一つに一度だけ")
	var pending: bool = is_instance_valid(old) and old.visible
	layout._set_open("player", true)
	board.show()
	var local_before: float = player.scrub.value
	if is_instance_valid(old):
		old.ok.pressed.emit()
	await _seek_source_frames()
	_check(not pending and hides[0] == 1 and not is_instance_valid(old) and is_equal_approx(board.time, 2.5) \
		and is_equal_approx(player.scrub.value, local_before), label + " 非表示の分離元の明示閉鎖で旧入力を一度だけ取り消す")
	if is_instance_valid(old):
		old.close_requested.emit()
		await _seek_source_frames()
	var fresh := _seek_source_open(board, player)
	await _seek_source_frames()
	var valid := is_instance_valid(fresh) and fresh.visible and fresh.get_parent() == origin and player.get_window() == origin
	_check(valid, label + " 分離元を再表示した後の新規入力は元の窓")
	if valid:
		fresh.ok.pressed.emit()
		await _seek_source_frames()
	_check(valid and not is_instance_valid(fresh) and is_equal_approx(board.time, 4.5 if linked else 2.5) \
		and is_equal_approx(player.scrub.value, 4.5) and board.shot == shot \
		and board.get_edit_history() == history and not board.is_edit_dirty(), label + " 分離元の新規入力だけを確定し履歴は不変")
