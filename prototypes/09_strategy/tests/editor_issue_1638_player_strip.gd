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
		board.edit_shot({"duration":5.0,"tracks":[]})
		await _settle()
		var editor_hints := _edit_preview_hints(board)
		var layout := board._panel_layout
		layout._set_open("player",true)
		await _settle()
		await _strip(board,false,editor_hints)
		layout._detach("player")
		await _settle()
		board._scene_player.get_window().size = Vector2i(1359,320)
		await _settle()
		await _strip(board,true,editor_hints)
		layout._integrate("player")
		await _settle()
		board.free()
	print("シーン再生列 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _strip(board: Board, separate: bool, editor_hints: Array[Array]) -> void:
	var player := board._scene_player
	var win := player.get_window()
	board.seek(0.0)
	await _settle()
	var rect := Rect2i(player.controls.get_global_rect())
	var strip := win.get_texture().get_image().get_region(rect)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if separate and root.size.x==1920 and not path.is_empty():
		strip.save_png(path)
	_check(strip.get_pixel(120,0).r8==32 and strip.get_pixel(120,39).r8==32,"背景の上下端")
	_check(rect.size.y==40 and player.play.size==Vector2(28,28),"操作列と再生ボタン")
	_check(player.play.position.x == rect.size.x-214 and player.play.position.y==6,"右からの位置")
	_check(player.previous.disabled and not player.next.disabled,"先頭で前コマを無効にする")
	_check(strip.get_pixel(96,4).r8==96 and strip.get_pixel(107,35).r8==96,"つまみの両端")
	_check(strip.get_pixel(120,17).r8==72 and strip.get_pixel(120,22).r8==72,"6pxの溝")
	_check(strip.get_pixel(120,16).r8==32 and strip.get_pixel(120,23).r8==32,"溝の上下")
	_tooltips(board)
	var point := player.volume.key.get_global_rect().get_center()
	var master := AudioServer.get_bus_volume_db(0)
	var start := player.volume.percent
	await _drag(win,point,Vector2(0,20))
	await _settle()
	_check(board._preview_row.volume.percent == start-10,"音量をドラッグして試聴に共有")
	var menu := await _open(win,point)
	_check(menu != null and menu.item_count==11 and menu.is_item_checked((start-10)/10),"音量の右クリック")
	if menu:
		menu.id_pressed.emit(80)
		menu.hide()
		await _settle()
	_check(board._preview_row.volume.percent==80 and player.volume.percent==80,"音量の指定")
	_check(master==AudioServer.get_bus_volume_db(0),"全体の音量は不変")
	await _drag(win,player.next.get_global_rect().get_center(),Vector2.ZERO)
	await _settle()
	_check(not player.previous.disabled and is_equal_approx(board.time,1.0/board.MARKER_FPS),"一コマ先へ")
	await _drag(win,player.scrub.get_global_rect().get_center(),Vector2.ZERO)
	await _settle()
	_check(absf(board.time-2.5)<0.05,"シークバーの中央へ")
	_check(editor_hints.size() == 3 and editor_hints == _edit_preview_hints(board),
		"シーン再生の操作前後で編集プレビューの各ボタンと案内は不変")



# 統合／別窓の同じ操作列で、実コントロールが返す説明を確かめる。
func _tooltips(board: Board) -> void:
	var player := board._scene_player
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var previous_time: float = board.time
	var monitor_gain: float = board._canvas.monitor_gain
	var master_gain := AudioServer.get_bus_volume_db(0)
	var buttons: Dictionary[String, Button] = {}
	for child in player.controls.get_children():
		if child is Button:
			buttons[child.text] = child
	var stop: Button = buttons.get("■")
	var zoom: Button = buttons.get("⊕")
	var scenes: Button = buttons.get("☷")
	_check(stop != null and stop.get_tooltip(stop.size * 0.5) == "プレビュー停止", "シーン再生: 停止のツールチップ")
	var volume := player.volume.key
	_check(volume.get_tooltip(volume.size * 0.5) == "プレビュー再生の音量を変更", "シーン再生: 音量のツールチップ")
	_check(zoom != null and zoom.get_tooltip(zoom.size * 0.5) == "プレビュー表示の拡大率を変更", "シーン再生: 拡大のツールチップ")
	_check(player.play.get_tooltip() == "再生" and player.previous.get_tooltip() == "前のコマ" \
		and player.next.get_tooltip() == "次のコマ" and scenes != null and scenes.get_tooltip() == "シーンリスト", "残り4個の説明は不変")
	_check(board.shot == shot and board.get_edit_history() == history and board.time == previous_time \
		and not board._playing and board._canvas.monitor_gain == monitor_gain \
		and AudioServer.get_bus_volume_db(0) == master_gain, "作品・履歴・再生位置・音量は不変")


# 編集プレビューの字面は各専用試験へ委ね、ここでは別ボタンへの波及を調べる。
func _edit_preview_hints(board: Board) -> Array[Array]:
	var row := board._preview_row
	var hints: Array[Array] = []
	var seen: Dictionary[int, bool] = {}
	for key: Button in [row.stop, row.volume.key, row.lens.key]:
		if not is_instance_valid(key) or key.get_parent() != row:
			return hints
		var id := key.get_instance_id()
		var hint := key.get_tooltip(key.size * 0.5)
		if seen.has(id) or hint.strip_edges().is_empty():
			return hints
		seen[id] = true
		hints.append([id, hint])
	return hints
