extends "res://tests/editor_issue_1645_right_cursor.gd"

const FOCUS := "シングルクリックでオブジェクトをフォーカス(レイヤー)"
const LAYER := "オブジェクトのクリック時にレイヤーを選択"


func _option(board: Control, label: String, value: bool) -> void:
	var menu := preload("res://scripts/strategy/cutscene_blank_menu.gd").build(board, 3, 0, true)
	board.add_child(menu)
	var options := _sub(menu, "オプション")
	var i := _index(options, label)
	_check(i >= 0 and not options.is_item_disabled(i), label)
	if options.is_item_checked(i) != value:
		options.index_pressed.emit(i)
	menu.free()


func _click_band(line: Control, twice := false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = _row(line, 2, 3.0)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.double_click = twice and down
		line._gui_input(event)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,"properties":{"text":"渡し舟"}},
			{"id":"b","kind":"text","layer":2,"start":1.0,"end":5.0,"properties":{"text":"夜明け","y":700.0}}]})
		await _settle()
		var line := board._timeline
		var bar := board.find_child("StoryMainMenu", true, false)
		var before := board.shot.duplicate(true)
		_check(line.focus_on_click and line.select_layer_on_click, "既定で両方有効")
		for focus in [false,true]:
			for layer in [false,true]:
				board._select_band(0,false)
				board.seek(2.0)
				_option(board,FOCUS,focus)
				_option(board,LAYER,layer)
				await _click_band(line)
				_check(board.selected == (1 if focus else 0), "設定対象 %s %s" % [focus,layer])
				_check(bar._current_layer() == (2 if focus and layer else 1), "対象段 %s %s" % [focus,layer])
				_check(board.time == 2.0 and before == board.shot and not board.can_undo_edit(), "再生位置と履歴を保持")
				if not focus:
					await _click_band(line,true)
					_check(board.selected == 1 and board.time == 2.0, "ダブルクリックでフォーカス")
				elif path:
					var suffix := "" if extent.x == 1920 else "-small"
					root.get_texture().get_image().save_png(path.get_basename() + suffix + (".png" if layer else "-keep.png"))
		board.free()
		for select_layer in [false, true]:
			for follow in [false, true]:
				await _midpoint_focus(select_layer, follow, extent)
	print("帯と中間点のフォーカス 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


# 描画のある通常実行では従来方針のまま待つ。無描画時も同じ採点を最後まで実行する。
func _settle() -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _point_mouse(target: Vector2, down: bool) -> void:
	var input := InputEventMouseButton.new()
	input.position = target
	input.global_position = target
	input.button_index = MOUSE_BUTTON_LEFT
	input.pressed = down
	input.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(input, true)


func _point_on(line: Control, layer: int, seconds: float) -> Vector2:
	return line.get_global_transform_with_canvas() * _row(line, layer, seconds)


func _point_click(target: Vector2) -> void:
	_point_mouse(target, true)
	_point_mouse(target, false)
	await _settle()


func _midpoint_focus(select_layer: bool, follow: bool, extent: Vector2i) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,"properties":{"text":"左の段"}},
		{"id":"b","kind":"text","layer":2,"start":1.0,"end":5.0,"midpoints":[2.0],"properties":{"text":"中間点の段"}},
		{"id":"c","kind":"text","layer":3,"start":0.0,"end":5.0,"properties":{"text":"触れない段"}}]})
	board.seek(2.0)
	board._panel_layout._set_open("layer", true)
	var line := board._timeline
	var panel := board._layer_panel
	var bar := board.find_child("StoryMainMenu", true, false)
	_option(board, FOCUS, true)
	_option(board, LAYER, select_layer)
	panel.follow = true
	await _settle()
	await _settle()
	var seen: Array[bool] = []
	line.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			seen.append(e.pressed))
	await _point_click(_point_on(line, 1, 2.25))
	if not follow:
		panel._toggle_follow(0)
	var original := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var label := "%d 段選択=%s 追従=%s" % [extent.x, select_layer, follow]
	_check(panel.follow == follow and panel.is_visible_in_tree() and [bar._current_layer(), panel.target] == [1, 1],
		"実操作の開始段 " + label)

	await _point_click(_point_on(line, 2, 2.25))
	var want_layer := 2 if select_layer else 1
	var want_panel := want_layer if follow else 1
	_check(board._current().get("id") == "b" and [bar._current_layer(), panel.target] == [want_layer, want_panel],
		"帯本体でBを選んだ段 " + label)
	var position := _point_on(line, 2, 3.0)
	_point_mouse(position, true)
	var started: int = line._points._index
	var at_press := [bar._current_layer(), panel.target]
	_point_mouse(position, false)
	await _settle()
	var at_release := [bar._current_layer(), panel.target]
	_check(seen == [true,false,true,false,true,false] and started == 0 and line._points._index < 0,
		"帯2回とB中間点の押下・解放が実際に届く " + label)
	_check(at_press == [want_layer, want_panel], "中間点押下で段選択の設定を保つ " + label)
	_check(at_release == [want_layer, want_panel], "中間点解放後も段選択の設定を保つ " + label)
	_check(board.shot == original and board.get_edit_history().position == history and board.time == 2.0
		and board._current().get("id") == "b" and board._command_band_ids() == {"b":true},
		"選択・中間点・時刻・作品・履歴は不変 " + label)

	var lock := panel._lock as Button
	var pressed := [0]
	lock.pressed.connect(func(): pressed[0] += 1)
	await _point_click(lock.get_global_rect().get_center())
	var state := [board._layer_is_locked(1), board._layer_is_locked(2), board._layer_is_locked(3)]
	_check(pressed[0] == 1 and state == [want_panel == 1, want_panel == 2, false]
		and board.shot.tracks[2] == original.tracks[2] and board.get_edit_history().position == history + 1
		and board.time == 2.0, "実鍵で設定対象だけを一度変更 " + label)
	_check(board.undo_edit() and board.shot == original and board.get_edit_history().position == history and board.time == 2.0,
		"鍵を1回で取り消す " + label)
	print("POINT_LAYER ", JSON.stringify({"width":extent.x,"select_layer":select_layer,"follow":follow,
		"press":at_press,"release":at_release,"locks":state,"input":seen.size(),"lock_input":pressed[0]}))

	# まだ選択していないBの点は、Bを選ぶ既存の経路を変えない。
	if follow and not select_layer:
		await _point_click(_point_on(line, 1, 2.25))
		_check(board._current().get("id") == "a", "別の帯を先に選ぶ " + label)
		var next_seen := seen.size()
		await _point_click(_point_on(line, 2, 3.0))
		_check(board._current().get("id") == "b" and [bar._current_layer(), panel.target] == [2, 2]
			and seen.size() == next_seen + 2, "未選択の点は従来どおりBを選ぶ " + label)
		_check(board.shot == original and board.get_edit_history().position == history and board.time == 2.0,
			"未選択の点からの操作でも作品・時刻・履歴を保持 " + label)
	board.free()
	await _settle()
