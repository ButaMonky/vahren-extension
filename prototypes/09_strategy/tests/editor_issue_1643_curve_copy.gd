# 右クリックで時間制御の全区間をコピーする。
extends "res://tests/editor_issue_1643_curve_view.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.add_short_text()
	board.add_short_text()
	board.shot.tracks[0].keys = {
		"x": [[0.0, 420.0, "curve", [0.5, 0.16, 0.08, 0.98]], [1.0, 710.0, "linear"]],
		"y": [[0.0, 320.0, "curve", [0.1, 0.2, 0.8, 0.8]], [0.8, 510.0, "curve", [0.3, 0.4, 0.9, 0.8]], [1.6, 200.0, "linear"]],
		"opacity": [[0.0, 1.0, "linear"], [1.0, 0.6, "linear"]]
	}
	board.shot.tracks[1].keys = {
		"x": [[0.0, 30.0, "in"], [0.4, 55.0, "linear"], [0.6, 70.0, "curve", [0.5, 0.3, 0.8, 0.9]], [1.5, 120.0, "linear"]]
	}
	board.shot.tracks[2].keys = board.shot.tracks[1].keys.duplicate(true)
	board.edit_shot(board.shot.duplicate(true))
	board._panel_layout._set_open("curve", true)
	var panel := board._curve_panel
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _target(board, 0, "y", 1)
		var menu := await _menu(board)
		if not menu:
			quit(1)
			return
		_check(not menu.is_item_disabled(_copy_index(menu)) and menu.get_item_text(_copy_index(menu)) == "コピー", "コピー可能")
		if extent.x == 1920:
			_check(menu.is_item_disabled(_paste_index(menu)), "未コピー")
		await _pick(menu, _copy_index(menu))
		_check(board.shot == before, "コピーで作品を変更しない")
		await _target(board, 0, "x", 0)
		menu = await _menu(board)
		_check(menu.is_item_disabled(_paste_index(menu)) and menu.get_item_tooltip(_paste_index(menu)).contains("区間数"), "異なる区間数は変更しない")
		menu.hide()
		await _target(board, 1, "x", 2)
		var history: int = board.get_edit_history().position
		menu = await _menu(board)
		_check(not menu.is_item_disabled(_paste_index(menu)) and menu.get_item_text(_paste_index(menu)) == "貼り付け", "貼り付け可能")
		_check(Rect2(menu.position, menu.size).grow(2).has_point(panel.graph._graph.get_global_rect().get_center()), "右クリック位置からメニューを開く")
		print(extent, panel.global_position, panel.size, menu.position, menu.size)
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick(menu, _paste_index(menu))
		var keys: Array = board.shot.tracks[1].keys.x
		_check(keys[0].slice(2) == before.tracks[0].keys.y[0].slice(2) and keys[2].slice(2) == before.tracks[0].keys.y[1].slice(2), "時間制御全体を反映")
		_check(keys[1] == before.tracks[1].keys.x[1] and keys[3] == before.tracks[1].keys.x[3], "通常移動と終点を保持")
		_check(keys[0].slice(0, 2) == [0.0, 30.0] and keys[2].slice(0, 2) == [0.6, 70.0], "時刻と座標を保持")
		_check(board.shot.tracks[0] == before.tracks[0] and panel.graph._handles == before.tracks[0].keys.y[1][3], "コピー元と対象グラフ")
		_check(board.get_edit_history().position == history + 1 and is_equal_approx(board.time, 0.7), "履歴1件と再生位置")
		_check(board.undo_edit() and board.shot == before, "貼り付けを一括で戻す")
		await _settle()
		menu = await _menu(board)
		_check(not menu.is_item_disabled(_paste_index(menu)), "対象を変える前は貼り付け可能")
		await _target(board, 2, "x", 2)
		_check(panel._curve_target().indices.size() == 2, "切り替え先も2区間")
		menu.id_pressed.emit(menu.get_item_id(_paste_index(menu)))
		menu.hide()
		_check(board.shot == before, "別の帯へ誤適用しない")
	board.free()
	await _mixed_clipboard_cases()
	print("時間制御コピー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _target(board: Board, track: int, prop: String, index: int) -> void:
	board.select_track(track)
	board.seek(0.7)
	board.channel = prop
	board.selected_key = index
	board._rebuild()
	await _settle()


func _menu(board: Board) -> PopupMenu:
	var point := board._curve_panel.graph._graph.get_global_rect().get_center()
	await _gesture(point, point, MOUSE_BUTTON_RIGHT)
	var menu := board._panel_layout.get_child(-1) as PopupMenu
	_check(menu != null and menu.visible, "グラフを右クリック")
	return menu


# 項目を選ぶ。メニューは AviUtl2 と同じく区切り線を挟むので、位置でなく項目の番号で押す。
func _pick(menu: PopupMenu, index: int) -> void:
	await create_timer(0.22).timeout
	menu.id_pressed.emit(menu.get_item_id(index))
	menu.hide()
	await _settle()
	_check(not menu.visible if is_instance_valid(menu) else true, "選ぶと閉じる")


func _copy_index(menu: PopupMenu) -> int:
	return _text_index(menu, "コピー")


func _paste_index(menu: PopupMenu) -> int:
	return _text_index(menu, "貼り付け")


func _text_index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


# 帯全体を見出しに残しながら、区間コピーの対象だけを分ける。
func _mixed_clipboard_cases() -> void:
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		for i in 4:
			board.add_short_text()
		board.shot.tracks[0].keys = {"x": [[0.0, 20.0, "in"], [0.4, 50.0, "out"], [1.2, 90.0, "linear"]]}
		board.shot.tracks[1].keys = {"x": [[0.0, 30.0, "inout"], [0.4, 55.0, "linear_curve"],
			[0.8, 61.0, "linear_curve"], [1.2, 100.0, "linear"]]}
		board.shot.tracks[1].time_curves = {"x": {"points": [[0.0, 0.0, 0.25, 0.25], [1.0, 1.0, 0.25, 0.25]], "link": true}}
		board.shot.tracks[2].keys = {"x": [[0.0, 40.0, "inout"], [0.4, 60.0, "linear_curve"],
			[0.8, 65.0, "inout"], [1.2, 95.0, "linear_curve"], [1.5, 110.0, "linear"]]}
		board.shot.tracks[2].time_curves = {"x": {"points": [[0.0, 0.0, 0.25, 0.25], [1.0, 1.0, 0.25, 0.25]], "link": false}}
		board.shot.tracks[3].keys = {"x": [[0.0, 10.0, "out"], [0.4, 20.0, "spline_curve"],
			[0.8, 70.0, "in"], [1.2, 80.0, "linear"]]}
		board.shot.tracks[3].time_curves = {"x": {"points": [[0.0, 0.0, 0.2, 0.2], [0.4, 0.7, 0.1, 0.05], [1.0, 1.0, 0.25, 0.25]], "link": false}}
		board.edit_shot(board.shot.duplicate(true))
		board._panel_layout._set_open("curve", true)
		var panel := board._curve_panel
		var original := board.shot.duplicate(true)
		await _target(board, 0, "x", 0)
		var menu := await _menu(board)
		if menu == null:
			board.free()
			continue
		_curve_menu_select(menu, _copy_index(menu))
		await _target(board, 1, "x", 0)
		var history: int = board.get_edit_history().position
		var clock := board.time
		menu = await _menu(board)
		if menu == null:
			board.free()
			continue
		_check(menu.is_item_disabled(_paste_index(menu)) and menu.get_item_tooltip(_paste_index(menu)).contains("コピー元2、貼り付け先1"),
			"帯全体を1区間として数えず、2→1を理由付きで拒否")
		# 無効項目へ誤って通知が届いても、編集経路が区間数を再確認する。
		_curve_menu_select(menu, _paste_index(menu))
		_check(board.shot == original and board.get_edit_history().position == history
			and board.time == clock and board.selected == 1 and board.selected_key == 0 and not board.is_edit_dirty(),
			"2→1では作品・選択・再生位置・履歴に変化なし")
		if board.get_edit_history().position != history:
			board.undo_edit()
			await _settle()

		await _target(board, 3, "x", 0)
		menu = await _menu(board)
		if menu == null:
			board.free()
			continue
		_curve_menu_select(menu, _copy_index(menu))
		_check(panel._curve_clipboard == [["out"], ["in"]], "混在するコピー元から実区間2つだけを時刻順に記憶")
		await _target(board, 2, "x", 2)
		clock = board.time
		history = board.get_edit_history().position
		menu = await _menu(board)
		if menu == null:
			board.free()
			continue
		_check(not menu.is_item_disabled(_paste_index(menu)), "帯全体の行があっても実区間2→2は有効")
		_curve_menu_select(menu, _paste_index(menu))
		await _settle()
		var expected := original.duplicate(true)
		expected.tracks[2].keys.x[0][2] = "out"
		expected.tracks[2].keys.x[2][2] = "in"
		_check(board.shot == expected and board.time == clock and board.selected == 2 and board.selected_key == 2,
			"実区間だけ更新し、方式・時刻・値・他の帯と選択を保持")
		_check(board.get_edit_history().position == history + 1 and board.undo_edit() and board.shot == original,
			"2→2は履歴1件で復元")
		await _settle()

		# 本物の帯全体は見出しの一覧から選び、別のコピー欄を使う。
		var segment: Array = panel._curve_clipboard.duplicate(true)
		await _choose_whole_for_test(board, 3)
		menu = await _menu(board)
		if menu == null:
			board.free()
			continue
		var whole_points: Array = panel.TimeCurve.resolve(board._current(), "x")
		_check(not menu.is_item_disabled(_copy_index(menu)) and whole_points.size() == 3, "帯全体のコピーは有効")
		_curve_menu_select(menu, _copy_index(menu))
		_check(panel._whole_clipboard == whole_points and panel._curve_clipboard == segment,
			"帯全体の写しと区間の写しを混ぜない")
		await _choose_whole_for_test(board, 2)
		menu = await _menu(board)
		if menu == null:
			board.free()
			continue
		history = board.get_edit_history().position
		var link_before: bool = panel.TimeCurve.linked(board._current(), "x")
		_check(not menu.is_item_disabled(_paste_index(menu)), "帯全体の貼り付けは区間数に依存しない")
		_curve_menu_select(menu, _paste_index(menu))
		await _settle()
		_check(panel.TimeCurve.resolve(board._current(), "x") == whole_points
			and panel.TimeCurve.linked(board._current(), "x") == link_before
			and board.shot.tracks[2].keys == original.tracks[2].keys
			and board.shot.tracks[1] == original.tracks[1] and board.shot.tracks[3] == original.tracks[3],
			"帯全体の制御点のみ変更し、キーとリンクを保持")
		_check(board.get_edit_history().position == history + 1 and board.undo_edit() and board.shot == original,
			"帯全体の変更も履歴1件で復元")
		board.free()
		await _settle()


# グラフの右クリックで開いた同じメニューの項目を選ぶ。
func _curve_menu_select(menu: PopupMenu, index: int) -> void:
	menu.id_pressed.emit(menu.get_item_id(index))
	menu.hide()


# 見出しのメニューの選択肢を使い、同じ項目の帯全体と実区間を区別する。
func _choose_whole_for_test(board: Board, track: int) -> void:
	await _target(board, track, "x", 0)
	var panel := board._curve_panel
	panel.targets.about_to_popup.emit()
	var list := panel.targets.get_popup()
	var found := -1
	for i in list.item_count:
		var item: Dictionary = list.get_item_metadata(i)
		if item.prop == "x" and item.get("whole", false):
			found = i
	_check(found >= 0 and list.item_count == 3, "見出しに帯全体1つと実区間2つを表示")
	if found >= 0:
		list.index_pressed.emit(found)
		await _settle()
	_check(panel.curve_channel == "x" and panel._curve_track == board._current().id,
		"見出しから帯全体を選択")
