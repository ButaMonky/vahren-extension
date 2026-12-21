# 時刻順に並ぶ目印の移動とレイヤー設定の対象切替を確認する。
# 作品の再生処理を変更せず隔離画面で入力と描画を調べる。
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


# 指定した行にマウス入力を届ける。
func _click(panel: Control, x: float, row: int) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = panel.get_global_transform_with_canvas() * Vector2(x, 36 + row * 27)
		panel.get_viewport().push_input(event, true)
	await _settle()


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.add_short_text()
	var marks := board._mark_panel
	var layer := board._layer_panel
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i) in ["マークリスト", "レイヤー設定"]:
			menu.id_pressed.emit(menu.get_item_id(i))
	await _settle()
	_check(marks.is_visible_in_tree() and layer.is_visible_in_tree(), "二枚を開く")
	_check(layer.get_global_rect().end.x <= root.size.x and layer.get_global_rect().end.y <= root.size.y, "設定を画面内に配置")
	board.seek(5.0)
	await _click(marks, marks.size.x - 35, -1)
	board.seek(2.0)
	await _click(marks, marks.size.x - 35, -1)
	_check(marks.rows == [1, 0], "追加順によらず時刻で並べる")
	await _click(marks, 42, 1)
	_check(is_equal_approx(board.time, 5.0) and board._marker_index == 0, "後の目印へ移動")
	await _click(marks, 42, 0)
	_check(is_equal_approx(board.time, 2.0) and board._marker_index == 1, "先の目印へ移動")
	_check(layer.target == 1, "初期状態で対象を固定")
	_right_click(root, layer)
	await _settle()
	var popup := board.find_child("StoryLayerPanelMenu", true, false) as PopupMenu
	_check(popup != null and popup.get_item_text(0) == "オプション", "右クリックの設定")
	if popup:
		var options := popup.get_node(popup.get_item_submenu(0)) as PopupMenu
		options.id_pressed.emit(0)
		popup.hide()
	board.select_track(1)
	await _settle()
	_check(layer.target == 2, "選択に追従")
	var original := board.shot.duplicate(true)
	layer._fields.X.value = 48
	board.select_track(0)
	_check(layer._fields.X.value == 0, "別の段と分離")
	board.select_track(1)
	# レイヤー設定は作品に書き、再生に効かせる（既定と違う段だけ）。
	var saved := original.duplicate(true)
	saved.layer_settings = {"2": {"x": 48.0, "y": 0.0, "volume": 100.0, "pan": 0.0}}
	_check(layer._fields.X.value == 48 and board.shot == saved, "作品に保存")
	layer._toggle_follow(0)
	board.select_track(0)
	_check(layer.target == 2, "追従を解除")
	await _click(layer, layer._lock.position.x + 10, -1)
	_check(board.shot.tracks[1].get("locked", false) and not board.shot.tracks[0].get("locked", false), "指定した段の鍵")
	for prop: String in layer._fields:
		var label := layer._fields[prop].get_parent().get_child(0).get_child(0) as Label
		_check(label.is_visible_in_tree() and label.text == prop and label.size.x >= 96, "項目名 " + prop)
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board._panel_layout._detach("markers")
	await _settle()
	await _click(marks, 42, 1)
	_check(marks.get_window() != root and is_equal_approx(board.time, 5.0), "別窓から移動")
	board._panel_layout._integrate("markers")
	await _settle()
	for i in 60:
		board.shot.markers.append({"name": str(i), "time": 6.0 + i * 0.02})
	board._select_marker(61)
	_check(marks._scroll.value > 0 and marks._scroll.value + marks._scroll.page >= marks.rows.size(), "末尾の目印まで送る")
	board._select_marker(1)
	_check(marks._scroll.value == 0, "先頭の目印に戻る")
	await _click(marks, marks.size.x - 10, -1)
	_check(not marks.visible and layer.visible, "マークだけ閉じる")
	board.end_edit_session()
	_check(layer.target == 1 and layer._member == -1 and layer._fields.X.value == 0, "場面終了後に対象と補正を消す")
	board.free()
	await _check_mark_add_tooltip()
	print("マークとレイヤー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 見えている行を右クリックする。
func _right_click(win: Window, panel: Control) -> void:
	var point := panel.get_global_transform_with_canvas() * Vector2(42, 36)
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	win.push_input(hover, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		win.push_input(event, true)



# 検査用のポインターを同じ窓の座標に変換する。
func _mark_tip_motion(panel: Control, at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = panel.get_global_transform_with_canvas() * at
	motion.global_position = motion.position
	panel.get_window().push_input(motion, true)
	await _settle()


# ＋の既存当たり判定の縁と、隣接する見出し・行・閉じるを対照にする。
func _mark_tip_region(board: Control, marks: Control, label: String) -> void:
	var width := marks.size.x
	var plus := Vector2(width - 35, 9)
	var original: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	var ordered: Array = marks.rows.duplicate()
	var selected: int = board._marker_index
	var before: float = board.time
	await _mark_tip_motion(marks, plus)
	_check(marks.get_tooltip(plus) == "現在のフレームをマーク", label + " ＋中心の案内")
	_check(marks.get_tooltip(Vector2(width - 46, 0)) == "現在のフレームをマーク", label + " ＋左上端の案内")
	for at: Vector2 in [
		Vector2(width - 46.25, 9), Vector2(width - 22, 9),
		Vector2(width - 10, 9), Vector2(width - 35, 23), Vector2(width - 35, 36),
	]:
		_check(marks.get_tooltip(at).is_empty(), "%s 隣接点%sは案内なし" % [label, at])
	await _mark_tip_motion(marks, Vector2(width - 46.25, 9))
	_check(board.shot == original and board.get_edit_history() == history and marks.rows == ordered
			and board._marker_index == selected and board.time == before, label + " ポインター移動だけでは作品・履歴・選択・順序を変えない")
	await _click(marks, plus.x, -1)
	var added: Array = board._markers()
	_check(added.size() == ordered.size() + 1 and is_equal_approx(float(added.back().time), before)
			and board._marker_index == added.size() - 1, label + " 左クリックでだけ現在位置を追加・選択")
	_check(board.undo_edit() and board.shot == original, label + " 追加をUndoで戻せる")


# 画面幅と所属窓ごとに、既存の押下と案内が同じ領域にあることを調べる。
func _check_mark_add_tooltip() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [], "markers": [
			{"name": "後", "time": 5.0}, {"name": "先", "time": 2.0},
		]})
		var marks := board._mark_panel
		board._panel_layout._set_open("markers", true)
		board.seek(3.25)
		await _settle()
		_check(marks.get_window() == root and marks.rows == [1, 0], str(extent) + " 統合一覧の時刻順")
		await _mark_tip_region(board, marks, str(extent) + " 統合")
		for other: Control in [board._scenes, board._objects]:
			_check(other.get_tooltip(Vector2(other.size.x - 35, 9)).is_empty(), str(extent) + " 他の一覧は案内なし")
		board._panel_layout._detach("markers")
		await _settle()
		_check(marks.get_window() != root, str(extent) + " 分離先は別Window")
		await _mark_tip_region(board, marks, str(extent) + " 分離")
		board._panel_layout._integrate("markers")
		await _settle()
		board.end_edit_session()
		_check(marks.get_tooltip(Vector2(marks.size.x - 35, 9)).is_empty(), str(extent) + " 編集対象がない場合は案内なし")
		board.free()
