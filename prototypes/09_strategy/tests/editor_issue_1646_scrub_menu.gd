extends "res://tests/editor_issue_1646_preview_context.gd"

const ITEMS := ["再生", "一時停止", "停止", "繰り返し", "再生バッファの最大まで取得して再生",
	"再生速度", "指定時間に移動", "フレーム範囲選択を解除", "フレーム範囲選択を再生範囲にする"]


func _run() -> void:
	var owner_only := "--preview-seek-owner-only" in OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	if owner_only:
		root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		await _check_seek_dialog_owners(extent)
		if owner_only:
			continue
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for separate in [false, true]:
			board.edit_shot({"duration":8.0, "tracks":[]})
			board.seek(4.0)
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				board._preview_row.get_window().size = Vector2i(1100,700)
			board._set_preview_percent(50)
			await _settle()
			print(extent, " 別窓 ", separate)
			await _exercise_bar(board)
		board._panel_layout._integrate("preview")
		await _settle()
		board.free()
	print("再生バー 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))


func _exercise_bar(board: Board) -> void:
	var scrub := board._preview_row.scrub
	var win := scrub.get_window()
	var point := scrub.get_global_rect().get_center()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var menu := await _open(win, point)
	var rows := []
	if menu:
		for i in menu.item_count:
			rows.append(menu.get_item_text(i))
	_check(rows == ITEMS, "再生バーの9項目 " + str(rows))
	if rows != ITEMS:
		if menu:
			menu.hide()
		await _settle()
		return
	_check(menu.visible and menu.get_parent().get_window() == win, "操作した窓に表示")
	_check(board.time == 4.0 and not board._playing, "右クリックでシークしない")
	_check(not menu.is_item_disabled(0) and menu.is_item_disabled(1) and menu.is_item_disabled(2), "再生前")
	_check(menu.is_item_disabled(7) and menu.is_item_checked(8), "範囲なし")
	_check(not menu.is_item_disabled(3) and menu.is_item_disabled(4) and not menu.is_item_disabled(8), "未接続項目だけ無効")
	var speed := menu.get_item_submenu_node(5)
	_check(speed.item_count == 9, "倍率の候補")
	var labels := ["×0.25","×0.5","×1.0","×1.2","×1.5","×2.0","×3.0","×5.0","×8.0"]
	for i in speed.item_count:
		_check(not speed.is_item_disabled(i) and speed.get_item_text(i) == labels[i] and speed.is_item_checked(i) == (i == 2), "速度 " + str(i))
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and root.size.x == 1920 and win != root:
		menu.get_texture().get_image().save_png(path)
	menu.set_focused_item(0)
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.window_id = menu.get_window_id()
		key.pressed = down
		Input.parse_input_event(key)
	await _settle()
	_check(board._playing, "再生を開始")
	menu = await _open(win, point)
	_check(menu.is_item_disabled(0) and not menu.is_item_disabled(1) and not menu.is_item_disabled(2), "再生中")
	_choose(menu, "一時停止")
	menu.hide()
	await _settle()
	_check(not board._playing and board.time > 4.0, "一時停止")
	board._timeline.frame_range.set_endpoint(board._timeline, true)
	menu = await _open(win, point)
	_choose(menu, "フレーム範囲選択を解除")
	menu.hide()
	await _settle()
	_check(board._timeline.frame_range.anchor < 0, "範囲解除")
	menu = await _open(win, point)
	_choose(menu, "停止")
	menu.hide()
	await _settle()
	_check(board.time == 4.0 and not board._playing, "開始位置に戻る")
	menu = await _open(win, point)
	_choose(menu, "指定時間に移動")
	menu.hide()
	await _settle()
	var dialog := root.find_child("StorySeekDialog", true, false) as Window
	_check(dialog != null and dialog.visible and dialog.get_parent() == win, "指定時間の入力窓は起動元の窓")
	if dialog:
		dialog.close_requested.emit()
	await _settle()
	_check(board.shot == original and board.get_edit_history() == history, "作品と履歴を維持")

# 正式GUI入口は描画待ちを保つ。Windowの親を調べる焦点試験だけheadlessの処理フレームを許す。
func _settle() -> void:
	if DisplayServer.get_name() == "headless" and "--preview-seek-owner-only" in OS.get_cmdline_user_args():
		for i in range(5):
			await process_frame
		return
	await super._settle()


func _check_seek_dialog_owners(extent: Vector2i) -> void:
	for arrangement: Array in [[false,false], [true,false], [true,true], [false,true]]:
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0, "layer_order":"free","tracks":[]})
		board.seek(4.0)
		for i in range(2):
			if arrangement[i]:
				board._panel_layout._detach(["preview","timeline"][i])
		await _settle()
		var timeline := board._timeline.get_window()
		var preview := board._preview_row.get_window()
		if arrangement[0]:
			preview.size = Vector2i(1090,600)
		if arrangement[1]:
			timeline.size = Vector2i(1090,420)
		await _settle()
		var tag := str(extent) + " プレビュー/時間軸の分離 " + str(arrangement)
		_check((timeline != root) == arrangement[1] and (preview != root) == arrangement[0]
			and (not arrangement[0] or not arrangement[1] or timeline != preview), tag + " 窓の構成")
		for trigger in range(2):
			await _check_preview_seek_owner(board, trigger, tag)
		if arrangement == [true,true]:
			await _check_other_seek_owners(board, tag)
		board.free()
		await _settle()


func _check_preview_seek_owner(board: Board, trigger: int, tag: String) -> void:
	board.seek(4.0)
	await _settle()
	var control: Control = [board._preview_row.scrub,board._preview_row.play][trigger]
	var source := control.get_window()
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var dirty := board.is_edit_dirty()
	tag += " " + ("シーク部" if trigger == 0 else "再生ボタン")
	# 同じ右メニュー部品と項目を実行する。分離窓の実寸は無引数GUIのほうで確認する。
	var opened: bool = preload("res://scripts/strategy/cutscene_preview_context.gd").open(control,board)
	var menu := source.find_child("StoryPanelMenu",true,false) as PopupMenu
	_check(opened and menu != null and menu.get_parent().get_window() == source, tag + " 既存メニューの所在")
	if not menu:
		return
	_check(board.time == 4.0 and not board._playing, tag + " 開くだけではシーク・再生しない")
	_choose(menu,"指定時間に移動")
	menu.hide()
	await _settle()
	var dialog := root.find_child("StorySeekDialog",true,false) as Window
	_check(dialog != null and dialog.visible, tag + " 入力窓を表示")
	if not dialog:
		return
	_check(dialog.get_parent() == source, tag + " 入力窓は再生操作と同じWindow")
	_check(dialog.seconds.text == "4" and dialog.frames.text == "240", tag + " 4秒と240コマで開始")
	if trigger == 0:
		dialog.seconds.text = "1.25"
		dialog.seconds.text_changed.emit("1.25")
		_check(dialog.frames.text == "75", tag + " 秒とコマの連動")
		dialog.ok.pressed.emit()
		await _settle()
		_check(is_equal_approx(board.time,1.25), tag + " 確定で編集時刻だけ移動")
	else:
		dialog.close_requested.emit()
		await _settle()
		_check(board.time == 4.0, tag + " 取消で時刻を維持")
	_check(not is_instance_valid(dialog), tag + " 入力窓を閉じた")
	_check(board.shot == before and board.get_edit_history() == history and board.is_edit_dirty() == dirty,
		tag + " 作品・履歴・未保存表示を維持")


func _check_other_seek_owners(board: Board, tag: String) -> void:
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	board.seek(4.0)
	board._focus_seek()
	await _settle()
	var dialog := board._timeline.get_window().get_node_or_null("StorySeekDialog") as Window
	_check(dialog != null and dialog.visible and dialog.frames.text == "240", tag + " 時間軸従来の親と時刻")
	if dialog:
		dialog.close_requested.emit()
	await _settle()
	_check(board.time == 4.0, tag + " 時間軸の取消")
	board._panel_layout._set_open("player",true)
	board._panel_layout._detach("player")
	await _settle()
	var player := board._scene_player
	player.get_window().size = Vector2i(850,480)
	await _settle()
	if player.follow:
		player._action(10)
	player.seek_frame(2.0)
	player._action(6)
	await _settle()
	var host := player.get_window()
	dialog = host.get_node_or_null("StorySeekDialog") as Window
	_check(host != root and host != board._preview_row.get_window() and host != board._timeline.get_window()
		and dialog != null and dialog.visible and dialog.frames.text == "120", tag + " 独立プレイヤー従来の親と時刻")
	if dialog:
		dialog.frames.text = "90"
		dialog.frames.text_changed.emit("90")
		dialog.ok.pressed.emit()
	await _settle()
	_check(board.time == 4.0 and is_equal_approx(player.scrub.value,1.5) and is_equal_approx(player.surface.seconds,1.5),
		tag + " 確定は独立プレイヤーの時計だけ")
	_check(board.shot == before and board.get_edit_history() == history and not board.is_edit_dirty(), tag + " 対照からも作品・履歴不変")
