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
