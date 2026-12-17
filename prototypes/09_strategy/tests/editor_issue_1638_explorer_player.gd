# 素材の4枠とシーン再生を同時に表示する。
# 一時フォルダの独自のPNGを時間軸にドラッグする。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var layout := board._panel_layout
	var player := board._scene_player
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	var media: PopupMenu
	for i in menu.item_count:
		if menu.get_item_text(i) == "メディアエクスプローラー":
			media = menu.get_node(menu.get_item_submenu(i)) as PopupMenu
	if media == null:
		_check(false, "メディアエクスプローラーを表示から開ける")
		quit(1)
		return
	_check(media.item_count == 4, "メディア4枠")
	for i in 4:
		media.id_pressed.emit(media.get_item_id(i))
	menu.id_pressed.emit(layout.VIEW_IDS.find("player"))
	await _settle()
	var folder := ProjectSettings.globalize_path("user://素材")
	var picture := Image.create(120, 90, false, Image.FORMAT_RGBA8)
	picture.fill(Color.CORAL)
	for i in 4:
		var panel: Control = layout._panels["media%d" % (i + 1)]
		var sub := folder.path_join("背景%d" % (i + 1))
		DirAccess.make_dir_recursive_absolute(sub)
		picture.save_png(sub.path_join("夜明け.png"))
		panel.navigate(sub)
		_check(panel.is_visible_in_tree() and panel.files.item_count == 1, "素材の一覧%d" % i)
	await _settle()
	var first: Control = layout._panels.media1
	first._parent_folder()
	_check(first.files.item_count == 4 and layout._panels.media2.files.item_count == 1, "フォルダは独立")
	first._step(-1)
	_check(first.files.item_count == 1, "履歴を戻る")
	first._step(1)
	first._activate(0)
	_check(first.files.item_count == 1, "フォルダを開く")
	await _settle()
	var start: Vector2 = first.files.global_position + Vector2(50, 14)
	var end: Vector2 = board._timeline.global_position + Vector2(277, 61)
	await _drag(start, end)
	_check(board.shot.tracks.size() == 1, "PNGを時間軸へドラッグ")
	_check(player.is_visible_in_tree() and player.surface != board._canvas, "編集と別の下見")
	board.seek(2.0)
	_check(is_equal_approx(player.surface.seconds, 2.0), "編集から下見へ")
	player.scrub.value = 3.0
	_check(is_equal_approx(board.time, 3.0), "下見から編集へ")
	player._action(10)
	player.scrub.value = 1.5
	_check(is_equal_approx(board.time, 3.0) and is_equal_approx(player.surface.seconds, 1.5), "連動を解除")
	player._action(10)
	player._play()
	await _settle()
	_check(board._playing and board.time > 3.0, "再生")
	player._stop()
	_check(not board._playing and board.time == 0, "停止")
	await _settle()
	for frame in 60:
		player._step(1)
	_check(absf(board.time - 1.0) < 0.00001, "60回送って正確に一秒")
	board.select_track(-1)
	_check(first.path.text.begins_with("user://") and first.path.text.ends_with("背景1"), "作業用パスに利用者名を含めず末尾のフォルダを示す")
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	layout._detach("player")
	await _settle()
	_check(player.get_window() != root and first.is_visible_in_tree(), "再生面だけを別窓へ")
	layout._integrate("player")
	await _settle()
	board.end_edit_session()
	_check(player.surface.shot.get("tracks", []).is_empty() and player.surface._textures.is_empty(), "終了した場面の素材を解放")
	await _clip_refresh(board, false)
	await _clip_refresh(board, true)
	board.free()
	await _wait_resume_cases()
	await _step_fractional_cases()
	await _wait_button_display_cases()
	await _wait_audio_display_cases()
	print("素材と再生 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# ビューポートへ押下、移動、解放を順に送る。
func _drag(start: Vector2, end: Vector2) -> void:
	var previous := start
	for i in 6:
		var event: InputEventMouse
		if i == 1 or i == 5:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = i == 1
			event = click
		else:
			var motion := InputEventMouseMotion.new()
			motion.position = start if i == 0 else (start + Vector2(24, 0) if i == 2 else end)
			motion.relative = motion.position - previous
			previous = motion.position
			event = motion
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if i > 0 and i < 5 else 0
		event.position = previous
		event.global_position = previous
		root.push_input(event, true)
		await process_frame
	await _settle()


# 登録済みのシートを同じ場所で作り直す。実際の素材台帳は開かない。
func _store_sheet(folder: String, size: Vector2i, count: int) -> bool:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	if image.save_png(folder.path_join("sample.png")) != OK:
		return false
	var library := FileAccess.open(folder.path_join("library.json"), FileAccess.WRITE)
	if library == null:
		return false
	library.store_string(JSON.stringify({"anims": {"sample": {"image": "sample.png", "frames": count, "fps": 8}}}))
	library.close()
	return true


# 同値の素材も選び直せる。非連動時は編集と違う時刻で同じコマを下見する。
func _clip_refresh(board: Control, detached: bool) -> void:
	var panel: Control = board._scene_player
	var layout: Control = board._panel_layout
	if detached:
		layout._detach("player")
		await _settle()
	var base := "user://player-clip-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var folder := base.path_join("test")
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not _store_sheet(folder, Vector2i(32, 8), 2):
		_check(false, "試験用シートを作成")
		return
	board.frame_library_root = base
	var clip := {"id":"sample", "world":"test", "name":"sample", "fps":8.0, "frames":2.0,
		"durations_ms":[], "tags":{}, "images":[{"source":folder.path_join("sample.png")}]}
	board.edit_shot({"duration": 2.0, "layer_order": "free", "tracks": [
		{"id":"clip", "kind":"frame_clip", "start":0.0, "end":2.0, "layer":1, "frame_clip":clip, "properties":{"scale":1.0}}]})
	board.seek(0.9 if detached else 0.4)
	if detached:
		panel._action(10)
		panel.scrub.value = 0.4
	await _settle()
	var original: Dictionary = board.shot.duplicate(true)
	var surface: Control = panel.surface
	var first: Dictionary = surface._frame_clip_art(surface._pose.portraits[0])
	_check((panel.get_window() != root) == detached and first.region == Rect2(16, 0, 16, 8), "変更前のシートの2コマ目")
	board.select_track(-1)
	board.seek(0.25)
	board._settings_open = true
	board.select_track(0)
	board.seek(0.9 if detached else 0.4)
	var again: Dictionary = surface._frame_clip_art(surface._pose.portraits[0])
	_check(again.texture == first.texture, "通常の時刻移動・再選択では読み直さない")
	var count := 4 if detached else 2
	_check(_store_sheet(folder, Vector2i(96, 14), count), "同じパスのシートを更新")
	board.select_track(0)
	var pick := board.find_child("StoryFrameClipAsset", true, false) as OptionButton
	pick.select(1)
	pick.item_selected.emit(1)
	await _settle()
	var edit: Dictionary = board._canvas._frame_clip_art(board._canvas._pose.portraits[0])
	var shown: Dictionary = surface._frame_clip_art(surface._pose.portraits[0])
	var region := Rect2(72, 0, 24, 14) if detached else Rect2(48, 0, 48, 14)
	_check(edit.region == region and edit.index == count - 1, "編集面は新しいシート")
	_check(shown.index == edit.index and shown.region == region and shown.foot == edit.foot, "再生面のコマと足元を更新")
	_check(panel.follow != detached and is_equal_approx(surface.seconds, 0.4)
		and is_equal_approx(board.time, 0.9 if detached else 0.4), "連動設定と各面の表示時刻を維持")
	_check(board.selected == 0 and board.get_edit_history().position == int(detached), "選択は維持し変更分だけを記録")
	if detached:
		_check(board.undo_edit() and board.shot == original and board.redo_edit(), "コマ数の変更を一回で往復")
		panel._action(10)
		layout._integrate("player")
	else:
		_check(board.shot == original and not board.is_edit_dirty(), "画像のみの更新では作品を変更しない")
	board.select_track(-1)
	board.end_edit_session()
	await _settle()



# 合成の右クリックで再生バーのメニューを開き、有効な項目を選ぶ。
func _wait_menu_action(board: Board, id: int, caption: String) -> bool:
	var player := board._scene_player
	var point := player.scrub.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)
	await _settle()
	var menu := root.find_child("StoryPanelMenu", true, false) as PopupMenu
	var index := menu.get_item_index(id) if is_instance_valid(menu) else -1
	var correct := index >= 0 and menu.visible and menu.get_item_text(index) == caption and not menu.is_item_disabled(index)
	_check(correct, "再生バーの項目：%s" % caption)
	if correct:
		menu.hide()
		menu.id_pressed.emit(id)
		board.set_process(false)
		await _settle()
	return correct


# 画素ではなく、再生面の実際の描画に渡る座標を読む。
func _wait_moving_x(canvas: Control) -> float:
	for item: Dictionary in canvas._pose.texts:
		if item.pose.text == "待ちの間":
			return float(item.pose.x)
	return -1.0


# 元の受け渡し・素材再読込判定とは別に、二つの論理解像度で検査する。
func _wait_resume_cases() -> void:
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for route: String in ["右メニュー", "連動ON", "編集の再生", "通常の再生",
				"編集の一時停止", "同値の指定移動", "別位置", "編集側で再開後に停止", "編集側の同値シーク", "別シーン"]:
			await _wait_resume_case(route)


# 進行は固定刻み。実時間に依存させず、待った分と残りを別々に確かめる。
func _wait_resume_case(route: String) -> void:
	var model := {"duration": 6.0, "markers": [{"name": "止", "kind": "stop", "time": 1.0, "preview_wait": 1.5}],
		"tracks": [{"id": "moving", "kind": "text", "layer": 1, "start": 0.0, "end": 6.0, "run_during_wait": true,
			"properties": {"text": "待ちの間"}, "keys": {"x": [[0.0, 0.0], [6.0, 600.0]]}}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(model)
	board._panel_layout._set_open("player", true)
	await _settle()
	var player := board._scene_player
	if route != "連動ON":
		player._action(10)
	var label := "%d幅・%s：" % [root.size.x, route]
	_check(player.follow == (route == "連動ON") and player.is_visible_in_tree(), label + "連動設定")
	if not await _wait_menu_action(board, 0, "再生"):
		board.free()
		return
	board._process(1.0)
	board._process(0.75)
	var live := board._preview_clock
	_check(live.waiting and live.waits[0] == 0.75 and live.t == 1.0 and live.e == 1.75, label + "一時停止前")
	_check(_wait_moving_x(board._canvas) == 175.0 and _wait_moving_x(player.surface) == 175.0, label + "停止前の両面座標")
	if route == "編集の一時停止":
		board.pause()
	else:
		if not await _wait_menu_action(board, 1, "一時停止"):
			board.free()
			return
	_check(not board._playing and is_same(live, board._preview_clock) and board.time == 1.0
		and player.scrub.value == 1.0 and live.e == 1.75, label + "時計を止めて時刻は維持")
	var expected := 1.0
	if route == "同値の指定移動":
		player.seek_frame(1.0)
	elif route == "別位置":
		player.scrub.value = 1.5
		expected = 1.5
	elif route == "編集側で再開後に停止":
		board._play.pressed.emit()
		board.set_process(false)
		board.pause()
		_check(is_same(live, board._preview_clock) and live.e == 1.75, label + "編集側の操作では同じ時計")
	elif route == "編集側の同値シーク":
		board.seek(1.0)
		_check(not is_same(live, board._preview_clock) and board._preview_clock.e == 1.0, label + "同時刻への移動でも時計は新しい")
	elif route == "別シーン":
		var next_model := model.duplicate(true)
		board.edit_shot(next_model)
		_check(is_same(board.shot, next_model) and not is_same(model, next_model), label + "同じ内容の別辞書を開く")
		player.seek_frame(1.0)
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	if route == "通常の再生":
		player.play.pressed.emit()
		board.set_process(false)
	elif route == "編集の再生":
		board._play.pressed.emit()
		board.set_process(false)
	else:
		if not await _wait_menu_action(board, 0, "再生"):
			board.free()
			return
	_check(board._playing and board.time == expected and player.scrub.value == expected, label + "従来どおりの再生位置")
	var state := board._preview_clock
	if route in ["右メニュー", "連動ON", "編集の再生"]:
		_check(is_same(live, state) and state.waiting and state.waits[0] == 0.75 and state.e == 1.75, label + "待ち経過を維持")
		# 連動ONの再生直後だけ下見が再同期される既存挙動は変更しない。次の刻みで両面を検査。
		var preview_x := _wait_moving_x(player.surface)
		_check(_wait_moving_x(board._canvas) == 175.0 and (route == "連動ON" or preview_x == 175.0), label + "再開時の座標")
		board._process(0.75)
		_check(not state.waiting and state.next_stop == 1 and state.waits[0] == 1.5 and state.e == 2.5,
			label + "残り0.75秒で待ち解除")
		board._process(0.125)
		_check(board.time == 1.125 and player.surface.seconds == 1.125 and state.e == 2.625
			and _wait_moving_x(board._canvas) == 262.5 and _wait_moving_x(player.surface) == 262.5, label + "解除後の両面と時計")
	elif route == "別位置":
		_check(not is_same(live, state) and not state.waiting and state.next_stop == 1 and state.e == 3.0,
			label + "待ちを過ぎた指定時刻へシーク")
	else:
		_check(not is_same(live, state) and not state.waiting and state.waits[0] == 0.0 and state.e == 1.0,
			label + "従来のシークと待ち初期化")
	_check(board.shot == before and history == board.get_edit_history() and not board.is_edit_dirty(), label + "作品と履歴を変更しない")
	board.pause()
	board.free()
	await _settle()


# シークバーと前後ボタンに同じ窓の整数座標で押下・解放を送る。
func _step_click(control: Control, dx := 0) -> void:
	var point := control.get_global_rect().get_center().round() + Vector2(dx, 0)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)
	_check(root.gui_get_hovered_control() == control, "再生列の入力先 %s" % point)


# 1コマだけ出る字幕で、時刻だけでなく実際に描画に渡されるコマを確認する。
func _step_caption(board: Board, frame: int) -> bool:
	var player := board._scene_player
	var line := board._timeline
	var texts: Array = player.surface._pose.texts
	return line.frame_range._frame(line, player.scrub.value) == frame \
		and player.surface.seconds == player.scrub.value and texts.size() == 1 \
		and texts[0].pose.text == "F%03d" % frame and texts[0].visible_characters == -1


# 中央直前（59コマ目の後半）と直後（60コマ目の前半）から各方向へ1回だけ送る。
func _step_fractional_cases() -> void:
	var tracks := []
	for frame in range(58, 62):
		tracks.append({"kind":"text", "id":"label%d" % frame, "layer":1,
			"start":frame / 60.0, "end":(frame + 1) / 60.0, "properties":{"text":"F%03d" % frame}})
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":2.0, "layer_order":"free", "tracks":tracks.duplicate(true)})
		board._panel_layout._set_open("player", true)
		await _settle()
		var player := board._scene_player
		var before := board.shot.duplicate(true)
		var history := board.get_edit_history()
		for linked in [true, false]:
			if not linked:
				board.seek(0.5)
				player._action(10)
			_check(player.follow == linked and player.is_visible_in_tree(), "シーン再生の連動切替")
			for frame: int in [59, 60]:
				for direction: int in [-1, 1]:
					var label := "%d幅・連動%s・F%03dから%+d" % [extent.x, linked, frame, direction]
					_step_click(player.scrub, -2 if frame == 59 else 1)
					var t: float = player.scrub.value
					_check(_step_caption(board, frame) and ((t * 60.0 > 59.5) if frame == 59 else (t * 60.0 < 60.5)), label + "：出発")
					_step_click(player.previous if direction < 0 else player.next)
					var target: float = (frame + direction) / 60.0
					_check(_step_caption(board, frame + direction) and player.scrub.value == target \
						and board.time == (target if linked else 0.5), label + "：隣のコマ")
		_check(board.shot == before and history == board.get_edit_history() and not board.is_edit_dirty(), "送りで作品・履歴は不変")
		_step_limits(board)
		board.free()
		await _settle()


# 隣の実フレームがない側は従来の尺そのものへ。整数コマの乗算誤差も区別する。
func _step_limits(board: Board) -> void:
	var player := board._scene_player
	for limits: Array in [[2.0, 119, 119], [2.005, 120, 119], [0.01, 0, 0], [3.0, 179, 179]]:
		var duration: float = limits[0]
		board.edit_shot({"duration":duration,"tracks":[]})
		player.scrub.value = 0.0
		_check(player.previous.disabled and not player.next.disabled, "先頭では前へ戻れない")
		player.scrub.value = 0.004
		player._step(-1)
		_check(player.scrub.value == 0.0 and player.previous.disabled, "先頭コマから前へは0秒")
		var last: int = limits[1]
		player.scrub.value = last / 60.0
		player._step(1)
		_check(player.scrub.value == duration and player.next.disabled and not player.previous.disabled, "最終コマの次は尺そのもの")
		player._step(-1)
		var expected: int = limits[2]
		_check(player.scrub.value == expected / 60.0 and not player.next.disabled, "尺そのものからの戻りは不変")
	for direction: int in [-1, 1]:
		player.scrub.value = 123.0 / 60.0
		player._step(direction)
		_check(player.scrub.value == (123 + direction) / 60.0, "123コマ目の丸め誤差でずれない")


# 同じクリック待ちを進めるボタンは待ちの案内を表示し、実際に一度で続く。
func _wait_button_display_cases() -> void:
	root.gui_embed_subwindows = true
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for linked: bool in [true, false]:
			await _wait_button_display_case(linked)


# 正規の再生ボタンを通し、待ち中と通常・停止の案内を分けて調べる。
func _wait_button_display_case(linked: bool) -> void:
	var model := {"duration":6.0, "markers":[{"name":"止", "kind":"stop", "time":1.0, "preview_wait":1.5}],
		"tracks":[{"id":"moving", "kind":"text", "layer":1, "start":0.0, "end":6.0,
			"run_during_wait":true, "properties":{"text":"待ちの間"},
			"keys":{"x":[[0.0,0.0],[6.0,600.0]]}}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(model)
	board._panel_layout._set_open("player", true)
	await _settle()
	var player := board._scene_player
	if not linked:
		player._action(10)
	var label := "待ち案内 %d幅・連動%s：" % [root.size.x, linked]
	var start := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var pressed: Array[int] = []
	player.play.pressed.connect(func(): pressed.append(1))
	_check(player.follow == linked and player.is_visible_in_tree() and not player.play.disabled, label + "再生枠")
	_check(not board._playing and player.play.text == "▶" and player.play.tooltip_text == "再生", label + "停止時")
	_step_click(player.play)
	board.set_process(false)
	_check(board._playing and pressed.size() == 1 and player.play.text == "Ⅱ"
		and player.play.tooltip_text == "一時停止", label + "通常再生時")
	board._process(1.0)
	board._process(0.25)
	var live := board._preview_clock
	_check(live.waiting and live.waits[0] == 0.25 and board.time == 1.0
		and player.surface.seconds == 1.0, label + "実際の待ち到達")
	print("WAIT_BUTTON_OBS ",label, " text=",player.play.text," tooltip=", player.play.tooltip_text)
	_check(player.play.text == "▶", label + "WAIT_ICON")
	_check(player.play.tooltip_text == Board.TEXT_RESUME_WAIT, label + "WAIT_HINT")
	_step_click(player.play)
	board.set_process(false)
	_check(pressed.size() == 2 and board._playing and is_same(live, board._preview_clock) and not live.waiting,
		label + "ボタン一回で同じ時計の待ちを解除")
	board._process(0.125)
	_check(board.time == 1.125 and player.surface.seconds == 1.125 and player.play.text == "Ⅱ"
		and player.play.tooltip_text == "一時停止", label + "解除後の時刻と通常案内")
	board.pause()
	board.seek(0.0)
	player.seek_frame(0.0)
	if await _wait_menu_action(board, 0, "再生"):
		board._process(1.0)
		board._process(0.25)
		var menu_clock := board._preview_clock
		_check(menu_clock.waiting and menu_clock.waits[0] == 0.25, label + "右メニューの対照条件")
		if await _wait_menu_action(board, 1, "一時停止"):
			_check(not board._playing and is_same(menu_clock, board._preview_clock) and menu_clock.waiting
				and menu_clock.waits[0] == 0.25 and player.play.text == "▶" and player.play.tooltip_text == "再生",
				label + "右メニューは待ちを続けず一時停止")
	_check(board.shot == start and history == board.get_edit_history() and not board.is_edit_dirty(),
		label + "作品と履歴を変更しない")
	board.pause()
	board.free()
	await _settle()


# 作品素材を使わず、無音の合成WAVを既存の再生経路に通す。
func _wait_audio_display_cases() -> void:
	var folder := ProjectSettings.globalize_path("user://wait_audio_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var created := not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) == OK
	_check(created, "待ち音：専用試料フォルダ")
	if not created:
		return
	var source := folder.path_join("silence.wav")
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var silence := PackedByteArray()
	silence.resize(stream.mix_rate * 4 * 2)
	silence.fill(0)
	stream.data = silence
	var saved := stream.save_to_wav(source) == OK
	_check(saved, "待ち音：4秒の合成無音WAV")
	if saved:
		for linked: bool in [true, false]:
			for kind: String in ["none", "voice", "nested"]:
				await _wait_audio_display_case(source, linked, kind)
	if FileAccess.file_exists(source):
		DirAccess.remove_absolute(source)
	DirAccess.remove_absolute(folder)


# 編集側でだけ有効な音源を実際のノードから確認する。
func _wait_audio_editor_source(canvas: Control, expected: bool, muted: bool) -> bool:
	if not expected:
		return canvas._playing.is_empty()
	if canvas._playing.size() != 1:
		return false
	var voice: AudioStreamPlayer = canvas._playing.values()[0] as AudioStreamPlayer
	return is_instance_valid(voice) and voice.get_parent() == canvas and voice.stream != null and voice.playing \
		and (is_zero_approx(voice.volume_linear) if muted else voice.volume_linear > 0.0)


# 子が別の表示層で実際に進むことを座標で確かめる。
func _wait_audio_child_pose(canvas: Control, at: float) -> bool:
	var viewport: SubViewport = canvas._compositions.get("wait_audio_child") as SubViewport
	if not is_instance_valid(viewport) or viewport.get_child_count() == 0:
		return false
	var child: Control = viewport.get_child(0) as Control
	return child != null and is_equal_approx(child.seconds, at) and is_equal_approx(_wait_moving_x(child), at * 100.0)


# 通常→待ち→待ち中消音→続行→停止。連動外でも下見に別の音源を作らない。
func _wait_audio_display_case(source: String, linked: bool, kind: String) -> void:
	var tracks: Array[Dictionary] = [
		{"id":"wait_audio_text", "kind":"text", "layer":1, "start":0.0, "end":4.0,
			"run_during_wait":true, "properties":{"text":"待ちの間"}, "keys":{"x":[[0.0,0.0],[4.0,400.0]]}},
		{"id":"wait_audio_voice", "kind":"text", "layer":2, "start":0.0, "end":4.0,
			"properties":{"text":"合成の台詞"}}
	]
	if kind == "voice":
		tracks[1]["voice"] = source
	elif kind == "nested":
		var children: Array[Dictionary] = [
			{"id":"wait_audio_child_text", "kind":"text", "layer":1, "start":0.0, "end":1.25,
				"properties":{"text":"待ちの間"}, "keys":{"x":[[0.0,0.0],[1.25,125.0]]}},
			{"id":"wait_audio_child_sound", "kind":"audio", "layer":2, "start":0.0, "end":1.25,
				"source":source, "audio_group":"music", "properties":{"volume":0.5}}
		]
		tracks.append({"id":"wait_audio_child", "kind":Board.Cuts.COMPOSITION, "layer":3, "start":0.0, "end":4.0,
			"loop":true, "run_during_wait":true, "shot":{"duration":1.25, "tracks":children}})
	var model := {"duration":4.0, "markers":[{"name":"待ち", "kind":"stop", "time":1.0, "preview_wait":1.5}], "tracks":tracks}
	var label := "待ち音・連動%s・%s：" % [linked, kind]
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(model)
	board._skip_waits.button_pressed = false
	board._panel_layout._set_open("player", true)
	await _settle()
	var player := board._scene_player
	if not linked:
		player._action(10)
	var main: Control = board._canvas
	var side: Control = player.surface
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var has_audio := kind != "none"
	_check(player.follow == linked and player.is_visible_in_tree() and side != main and not player.play.disabled,
		label + "独立した下見を開く")
	player.play.pressed.emit()
	board.set_process(false)
	board._process(0.75)
	await _settle()
	_check(board._playing and _wait_audio_editor_source(main, has_audio, false) and side._playing.is_empty(),
		label + "通常時の音源")
	board._process(0.5)
	await _settle()
	var wait_clock := board._preview_clock
	_check(wait_clock.waiting and board.time == 1.0 and wait_clock.e == 1.25 and side.seconds == 1.0,
		label + "待ちの時計")
	_check(_wait_audio_editor_source(main, has_audio, false), label + "待ち中に編集側だけの音源が有効")
	_check(side._playing.is_empty(), label + "待ち中の副画面には音源を登録しない")
	player.volume._set_percent(0)
	board._process(0.125)
	await _settle()
	_check(is_zero_approx(main.monitor_gain) and _wait_audio_editor_source(main, has_audio, true),
		label + "編集側の消音設定")
	_check(side._playing.is_empty(), label + "待ち中の消音でも副画面に音源なし")
	_check(is_equal_approx(_wait_moving_x(main), 137.5) and is_equal_approx(_wait_moving_x(side), 137.5),
		label + "待ち中にも両面の絵を進める")
	if kind == "nested":
		_check(_wait_audio_child_pose(main, 0.125) and _wait_audio_child_pose(side, 0.125),
			label + "入れ子の独立ループを両面に描く")
	player.volume._set_percent(100)
	player.play.pressed.emit()
	board.set_process(false)
	board._process(0.125)
	await _settle()
	_check(is_same(wait_clock, board._preview_clock) and not wait_clock.waiting and board.time == 1.125
		and side.seconds == board.time and _wait_audio_editor_source(main, has_audio, false) and side._playing.is_empty(),
		label + "一度の続行で同じ時計・正しい音に戻る")
	player._stop()
	await _settle()
	_check(not board._playing and main._playing.is_empty() and side._playing.is_empty()
		and board.shot == before and board.get_edit_history() == history and not board.is_edit_dirty(),
		label + "停止で解放・作品と履歴は不変")
	board.free()
	await _settle()
