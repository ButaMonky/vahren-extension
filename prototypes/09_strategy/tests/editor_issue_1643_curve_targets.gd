# 時間制御の見出しをクリックし、表示した候補を座標で選ぶ。
extends "res://tests/editor_issue_1643_color_target.gd"


const GroupedMovement := preload("res://scripts/strategy/cutscene_movement_menu.gd")
const REOPEN_POINTS := [[0.0, 0.0, 0.25, 0.25], [0.55, 0.33, 0.08, 0.12], [1.0, 1.0, 0.25, 0.25]]


func _run() -> void:
	if "--group-title-only" in OS.get_cmdline_user_args():
		await _group_title_cases()
		await _reopen_group_sizes()
		print("時間制御のグループ表示 成功 %d 失敗 %d" % [passed, failed])
		quit(int(failed > 0))
		return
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
	board.shot.tracks[0].keys = {
		"x": [[0.0, 420.0, "curve", [0.5, 0.16, 0.08, 0.98]], [1.0, 710.0, "linear"]],
		"y": [[0.0, 320.0, "curve", [0.1, 0.2, 0.8, 0.8]], [0.8, 510.0, "curve", [0.3, 0.4, 0.9, 0.8]], [1.6, 200.0, "linear"]],
		"opacity": [[0.0, 1.0, "linear"], [1.0, 0.6, "linear"]]
	}
	board.edit_shot(board.shot.duplicate(true))
	var panel := board._curve_panel
	board._panel_layout._set_open("curve", true)
	var selector := panel.targets
	var menu := selector.get_popup()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.select_track(0)
		board.seek(0.4)
		await _settle()
		var before := board.shot.duplicate(true)
		var position: int = board.get_edit_history().position
		_check(not selector.disabled and not panel.graph.visible, "未選択から見出しで選べる")
		await _click(selector.get_global_rect().get_center())
		_check(menu.visible and menu.item_count == 3, "時間制御だけを列挙")
		if not menu.visible or menu.item_count != 3:
			quit(1)
			return
		_check(menu.get_item_text(0).begins_with("[X]") and menu.get_item_text(2).contains("0.800秒"), "複数区間を区別")
		await _pick_color(menu, 0)
		# "curve" はベジェ移動（区間ごとの曲線）。直線移動(時間制御) は物全体の曲線（#1563 T1）になった。
		_check(panel.graph.visible and panel.title.text.contains("テキスト [X] " + board.Terms.text("motion.curve")), "対象名と移動方法")
		await _click(selector.get_global_rect().get_center())
		_check(menu.is_item_checked(0) and not menu.is_item_checked(2), "編集中の区間にチェック")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		print(extent, panel.global_position, panel.size, menu.position, menu.size)
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick_color(menu, 2)
		_check(board.channel == "y" and board.selected_key == 1 and panel.graph.handle_at(0).is_equal_approx(Vector2(0.3, 0.4)), "Yの後半へ切替")
		_check(is_equal_approx(board.time, 0.4) and board.shot == before and board.get_edit_history().position == position, "再生位置と作品を維持")
		panel.graph.drag_to(0, Vector2(0.15, 0.6))
		panel.graph.finish_drag()
		var keys: Dictionary = board.shot.tracks[0].keys
		_check(is_equal_approx(keys.y[1][3][1], 0.6), "選んだ区間を編集")
		_check(keys.y[0] == before.tracks[0].keys.y[0] and keys.x == before.tracks[0].keys.x, "他の区間を維持")
		_check(board.undo_edit() and board.shot == before, "取り消し")
		await _settle()
		await _click(selector.get_global_rect().get_center())
		board.select_track(1)
		await _settle()
		_check(not menu.visible and selector.disabled and not panel.graph.visible, "帯の変更で候補を解除")
		menu.index_pressed.emit(0)
		_check(board.selected == 1 and board.shot == before, "古いメニューから変更しない")
	await _check_default_group_reopen(board, true)
	board.free()
	await _group_title_cases()
	print("時間制御対象 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 無引数では元の描画待ちを使う。論理専用でも下の同じ操作を2寸法で実行する。
func _reopen_wait(draw: bool) -> void:
	if draw:
		await _settle()
	else:
		await _settle_group_title()


func _reopen_group_sizes() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		board.add_short_text()
		board.select_track(1)
		board.seek(0.4)
		await _check_default_group_reopen(board, false)
		board.free()
		await _settle_group_title()


# 未編集の帯に既存メニューで時間制御を追加すると初回はXYZ。表示だけでなく実保存とUndoまで確認する。
func _check_default_group_reopen(board: Board, draw: bool) -> void:
	var panel := board._curve_panel
	var layout := board._panel_layout
	panel.auto_open = false
	layout._set_open("curve", false)
	var movement := board.MovementMenu.new()
	board.add_child(movement)
	movement.setup(board, "x")
	_check(movement.grouped and movement.targets == ["x", "y", "z"], "未編集の帯を初めて操作すると既存どおりXYZ")
	movement.id_pressed.emit(2)
	await _reopen_wait(draw)
	_check(not panel.is_visible_in_tree() and panel.curve_channel == "x", "自動表示オフを尊重")
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var dirty := board.is_edit_dirty()
	var playhead := board.time
	var selected := board.selected
	var x_title := "テキスト [X] 直線移動(時間制御)"
	var xyz_title := "テキスト [X,Y,Z] 直線移動(時間制御)"
	panel.auto_open = true
	board._rebuild()
	await _reopen_wait(draw)
	_check(panel.is_visible_in_tree(), "自動表示オン")
	_check(panel.title.text == " ◷  " + xyz_title, "自動表示で物全体のXYZを見出しに表示: " + panel.title.text)
	_check(board.shot == before and board.get_edit_history() == history and board.is_edit_dirty() == dirty,
		"自動表示の切替だけなら作品・履歴・保存状態は不変")
	layout._detach("curve")
	await _reopen_wait(draw)
	var win: Window = layout._windows.get("curve")
	if win == null:
		_check(false, "自動表示から分離した同じ時間制御編集を確認できる")
		return
	_triplet(board, win, xyz_title, ["x", "y", "z"], "初回グループを分離")
	_assert_reopen_save(board, before, ["x", "y", "z"], history.position, dirty)
	await _reopen_wait(draw)
	var after_undo := board.get_edit_history()
	_check(_movement(board, "x", "group"), "自動グループを同じ移動方法メニューから解除")
	await _reopen_wait(draw)
	_check(layout._windows.get("curve") == win and board._curve_panel == panel, "グループを解除しても同じパネルと別窓")
	_triplet(board, win, x_title, ["x"], "初回グループを解除")
	_check(board.shot == before and board.get_edit_history() == after_undo and board.is_edit_dirty() == dirty
		and is_equal_approx(board.time, playhead) and board.selected == selected and board.channel == "x",
		"解除だけなら作品・履歴・保存状態・時刻・帯・軸は不変")
	_assert_reopen_save(board, before, ["x"], history.position, dirty)
	await _reopen_wait(draw)
	_check(_movement(board, "x", "group"), "補間移動の元の確認条件へ戻す")
	layout._integrate("curve")
	movement = board.MovementMenu.new()
	board.add_child(movement)
	movement.setup(board, "x")
	movement.id_pressed.emit(5)
	await _reopen_wait(draw)
	_check(panel.title.text.contains("[X] 補間移動(時間制御)") and panel.curve_channel == "x", "移動方法の変更を見出しに反映")
	# 通常の瞬間移動は対象に混ぜず、時間制御のある非座標軸は以前どおり選べる。
	var unrelated := before.duplicate(true)
	unrelated.tracks[0].keys = {
		"x": [[0.0, 10.0, "hold"], [1.0, 30.0, "linear"]],
		"opacity": [[0.0, 0.9, "linear_curve"], [1.0, 0.5, "linear"]],
	}
	board.edit_shot(unrelated)
	board.select_track(0)
	board.seek(0.4)
	await _reopen_wait(draw)
	_check(_pick_axis(board, "opacity"), "非座標軸の不透明度を選べる")
	await _reopen_wait(draw)
	var choices: Array = panel._curve_choices()
	_check(choices.size() == 1 and choices[0].prop == "opacity" and panel._curve_targets(board._current()) == ["opacity"]
		and not panel.title.text.contains("X,Y,Z"), "非座標軸は単独、時間制御でないXは対象外")


# 目印・内部の対象一覧だけではなく、作品本体に保存されたキー・点・他データまで照合する。
func _assert_reopen_save(board: Board, before: Dictionary, axes: Array, undo_at: int, dirty: bool) -> void:
	board._curve_panel.apply_whole_points(REOPEN_POINTS, "自動グループの保存先を確認")
	var curves: Dictionary = board._current().get("time_curves", {})
	var actual := curves.keys()
	actual.sort()
	_check(actual == axes, "実保存軸: %s（期待 %s）" % [actual, axes])
	for axis: String in axes:
		_check(curves.get(axis, {}).get("points", []) == REOPEN_POINTS, "実保存した点: " + axis)
	var after := board.shot.duplicate(true)
	var old_track: Dictionary = before.tracks[board.selected]
	if old_track.has("time_curves"):
		after.tracks[board.selected].time_curves = old_track.time_curves
	else:
		after.tracks[board.selected].erase("time_curves")
	_check(after == before and board.get_edit_history().position == undo_at + 1, "曲線の1件だけ保存し作品の他部分は不変")
	_check(board.undo_edit() and board.shot == before and board.get_edit_history().position == undo_at
		and board.is_edit_dirty() == dirty, "曲線を1回のUndoで復元")


# 画素ではなく対象名と選択状態を調べるため、専用経路では描画を待たない。
func _group_title_cases() -> void:
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		await _group_title_case(extent)


func _settle_group_title() -> void:
	for i in 4:
		await process_frame



func _triplet(board: Board, win: Window, label: String, axes: Array, phase: String) -> void:
	var panel := board._curve_panel
	var actual := panel._curve_targets(board._current())
	actual.sort()
	_check(actual == axes, phase + " 保存対象軸は従来どおり " + str(actual))
	_check(panel.title.text == " ◷  " + label, phase + " 前面見出し: " + panel.title.text)
	_check(win.title == label, phase + " 別窓タイトル: " + win.title)


func _pick_axis(board: Board, axis: String) -> bool:
	var panel := board._curve_panel
	panel._list_curves()
	var popup := panel.targets.get_popup()
	for i in popup.item_count:
		var item: Dictionary = popup.get_item_metadata(i)
		if item.prop == axis and item.get("whole", false):
			popup.index_pressed.emit(i)
			return true
	return false


func _movement(board: Board, axis: String, method: String) -> bool:
	var popup := GroupedMovement.new()
	board.add_child(popup)
	popup.setup(board, axis)
	var found := false
	for i in GroupedMovement.ITEMS.size():
		if GroupedMovement.ITEMS[i][1] == method:
			var pos := popup.get_item_index(i)
			if pos >= 0 and not popup.is_item_disabled(pos):
				popup.id_pressed.emit(i)
				found = true
			break
	popup.queue_free()
	return found


func _group_title_case(extent: Vector2i) -> void:
	root.size = extent
	root.content_scale_size = extent
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var shot: Dictionary = board.shot.duplicate(true)
	for axis: String in GroupedMovement.AXES:
		shot.tracks[0].get_or_add("keys", {})[axis] = [[0.0, 20.0, "linear_curve"], [1.0, 60.0, "linear"]]
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(0.4)
	var layout := board._panel_layout
	layout._set_open("curve", true)
	layout._detach("curve")
	await _settle_group_title()
	var win: Window = layout._windows.get("curve")
	if win == null or not _pick_axis(board, "x"):
		_check(false, "分離した論理窓と時間制御Xが必要")
		board.free()
		return
	await _settle_group_title()
	var baseline: Dictionary = board.shot.duplicate(true)
	var undo_at: int = board.get_edit_history().position
	var dirty := board.is_edit_dirty()
	var single_x := "テキスト [X] 直線移動(時間制御)"
	var single_y := "テキスト [Y] 直線移動(時間制御)"
	var group := "テキスト [X,Y,Z] 直線移動(時間制御)"
	_triplet(board, win, single_x, ["x"], "① 単独でX")
	var panel := board._curve_panel
	panel._list_curves()
	var target_menu := panel.targets.get_popup()
	var target_count := target_menu.item_count
	var presets := panel.curve_presets
	presets._list()
	var preset_target: Array = presets._target.duplicate()
	var preset_count: int = presets.get_popup().item_count
	if target_count != 3 or preset_target.is_empty() or preset_count == 0:
		_check(false, "対象メニューとプリセット対照の前提が必要")
		board.free()
		return
	_check(_movement(board, "x", "group"), "② グループ化の現行メニュー")
	await _settle_group_title()
	_check(target_menu.item_count == target_count, "② 対象メニュー保持")
	_check(presets._target == preset_target and presets.get_popup().item_count == preset_count, "② プリセット選択対象保持")
	_triplet(board, win, group, ["x", "y", "z"], "② グループ化してX")
	_check(_pick_axis(board, "y"), "① Yを見出しの現行メニューから選択")
	await _settle_group_title()
	_triplet(board, win, group, ["x", "y", "z"], "① グループを維持してYへ切替")
	_check(board.channel == "y", "グループ表示に変えても選択はY")
	var curve_points: Array = [[0.0, 0.0, 0.25, 0.25], [0.5, 0.28, 0.08, 0.12], [1.0, 1.0, 0.25, 0.25]]
	board._curve_panel.apply_whole_points(curve_points, "比較36の時刻曲線")
	var curves: Dictionary = board._current().get("time_curves", {})
	_check(curves.has_all(["x", "y", "z"]), "既存の曲線編集で実際にXYZすべてへ保存")
	for axis: String in GroupedMovement.AXES:
		_check(curves.get(axis, {}).get("points", []) == curve_points, "保存した曲線 " + axis)
	_check(board.undo_edit() and board.shot == baseline, "曲線編集を1回で元へ戻す")
	await _settle_group_title()
	_check(board._curve_panel.curve_channel == "y", "曲線Undo後もY")
	_check(_movement(board, "y", "group"), "② 現行メニューでグループ解除")
	await _settle_group_title()
	_triplet(board, win, single_y, ["y"], "② グループ解除直後のY")
	_check(board.shot == baseline and board.get_edit_history().position == undo_at and board.is_edit_dirty() == dirty
		and is_equal_approx(board.time, 0.4), "選択・グループ切替だけは値・履歴・時刻・保存状態不変")
	_check(_movement(board, "y", "spline_curve"), "③ 単独Yを補間移動へ")
	await _settle_group_title()
	_triplet(board, win, "テキスト [Y] 補間移動(時間制御)", ["y"], "③ 単独Yの方式変更後")
	_check(board._current().keys.x == baseline.tracks[0].keys.x and board._current().keys.z == baseline.tracks[0].keys.z
		and board.get_edit_history().position == undo_at + 1, "方式変更はYだけ・履歴1件")
	_check(board.undo_edit() and board.shot == baseline, "Undoで元の単独Y")
	board.free()
	await _settle_group_title()
