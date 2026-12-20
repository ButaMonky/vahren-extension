extends "res://tests/editor_issue_1645_band_points.gd"

const Points := preload("res://scripts/strategy/cutscene_band_points.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line: Control = board._timeline
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"midpoints":[1.0,61.0/60],"properties":{"text":"渡し場"}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"対岸"}}]})
		board.seek(3.5)
		board._select_preview_objects(PackedStringArray(["a","b"]), "b")
		line.point_at_playhead = false
		await _settle()
		line.fit_view()
		await _settle()
		var single := {"start":0.0, "end":3.0, "midpoints":[2.0]}
		var left: float = line.time_at(Vector2(line.pixel(2.0) - 8.0, 0).x)
		_check(Points.menu_remove_time(line, single, left) == 2.0, "右端8pxも含む")
		var before := board.shot.duplicate(true)
		var menu := await _band(board, 1.0)
		_check(not _disabled(menu, "中間点を削除"), "既存の点を削除可能")
		# 隔離デスクトップのポインターが左上なので、比較画像で三角印を隠さないようにする。
		menu.position = Vector2i(extent.x / 2, 12)
		menu.set_focused_item(_index(menu, "中間点を追加"))
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _press_point(menu, "中間点を追加")
		_check(board.shot.tracks[0].midpoints == [1.0,61.0/60,62.0/60], "連続した点の次へ")
		_check(board.shot.tracks[1] == before.tracks[1] and board.time == 3.5, "別の選択帯と再生位置は維持")
		_check(board.undo_edit() and board.shot == before, "追加取消")
		await _settle()
		line.point_at_playhead = true
		await _press_point(await _band(board, 1.5), "中間点を追加")
		_check(is_equal_approx(board.shot.tracks[0].midpoints.back(), 178.0/60), "再生位置が外なら最終表示の一つ前")
		_check(board.undo_edit(), "末尾の追加取消")
		await _settle()
		await _press_point(await _band(board, line.time_at(line.pixel(1.0) - 7)), "中間点を削除")
		_check(board.shot.tracks[0].midpoints == [61.0/60], "再生位置オプションによらず7px先の印を削除")
		_check(board.undo_edit(), "削除取消")
		await _settle()
		menu = await _band(board, line.time_at(line.pixel(1.0) - 10))
		_check(_disabled(menu, "中間点を削除"), "10px先には届かない")
		menu.hide()
		await _settle()
		for lock_at in ["別組", "別組と同時選択", "同組", "自身"]:
			for label in ["中間点を追加", "中間点を削除"]:
				await _point_lock(board, lock_at, label)
		await _point_remove_radius(board)
		await _point_remove_order(board)
	var short := {"start": 0.0, "end": 5.0/60, "midpoints": [3.0/60]}
	_check(Points.menu_add_time(short, 3.0/60, 60) < 0, "空きが前だけなら戻らない")
	_check(Points.menu_add_time(short, 0.0, 60) == 1.0/60, "開始位置は1コマ進む")
	var edge := {"start": 0.9999995, "end": 2.0}
	_check(Points.menu_add_time(edge, 1.0, 60) == 61.0/60, "開始とほぼ重なるときは同じ区間の次のコマへ")
	board.free()
	print("右クリック中間点 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# Ctrl選択の別組だけに鍵があるときと、操作する帯や同じ組に鍵があるときを区別する。
func _point_lock(board: Control, lock_at: String, label: String) -> void:
	var tracks := [
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":4.0,"properties":{"text":"上"}},
		{"id":"b","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"中"},"band_group":"g","locked":true},
		{"id":"c","kind":"text","layer":3,"start":0.0,"end":4.0,"properties":{"text":"下"},"midpoints":[2.0]}]
	tracks[2 if lock_at == "同組" else 0].band_group = "g"
	if lock_at == "自身":
		tracks[2].locked = true
	board.edit_shot({"duration":6.0,"layer_order":"free","tracks":tracks})
	board.select_track(-1)
	board.seek(3.5)
	var line: Control = board._timeline
	line.point_at_playhead = false
	line.select_group_on_click = true
	await _settle()
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0.0)
	await _settle()
	var before: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	# 左クリックは中間点のつかみ判定を避け、右クリックだけを中間点に重ねる。
	var selected_c := lock_at == "別組と同時選択"
	var selection := {"a":true, "c":true} if selected_c else {"a":true}
	for row: int in ([0, 2] if selected_c else [0]):
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = Vector2(line.pixel(1.0), line.HEADER + row * line.row_height + 15)
			event.button_index = MOUSE_BUTTON_LEFT
			event.ctrl_pressed = true
			event.pressed = down
			line._gui_input(event)
	_check(board._ctrl_bands and board._band_selection == selection, "右クリック前のCtrl選択")
	await _right(line, Vector2(line.pixel(2.0), line.HEADER + 2 * line.row_height + 15))
	var menu := board.find_child("StoryBandMenu", true, false) as PopupMenu
	_check(not board._ctrl_bands and board._band_selection.is_empty(), "通常右クリックで明示選択を解除")
	var blocked := lock_at in ["同組", "自身"]
	_check(_disabled(menu, label) == blocked, lock_at + "の鍵と" + label)
	_check(_disabled(menu, "分割") == blocked, "通常右クリックの分割は押した帯の組だけを見る")
	if blocked or _disabled(menu, label):
		menu.hide()
		await _settle()
		_check(board.shot == before and board.get_edit_history().position == history, "無効な操作では変更なし")
		return
	await _press_point(menu, label)
	var expected := before.duplicate(true)
	if label == "中間点を追加":
		expected.tracks[2].midpoints = [2.0, 121.0/60]
	else:
		expected.tracks[2].erase("midpoints")
	_check(board.shot == expected and board.time == 3.5, "右クリックした帯の中間点だけを編集")
	_check(board.get_edit_history().position == history + 1, "中間点の履歴は1件")
	_check(board.undo_edit() and board.shot == before, "別組を維持して取り消す")
	_check(board.redo_edit() and board.shot == expected, "別組を維持してやり直す")
	await _settle()


# 削除候補の座標境界を実際の帯メニューで確認する。
func _point_remove_radius(board: Control) -> void:
	# 3つ目は投影した中間点の近くで単精度座標の刻み幅が変わる視点。
	for view: Array in [[27, 0.0, 0.6], [27, 0.75, 1.0], [27, 0.6533333066666667, 1.0],
			[18, 0.75, 1.0], [-1, 0.0, 2.0]]:
		var level: int = view[0]
		var scroll: float = view[1]
		var at: float = view[2]
		board.edit_shot({"duration": 75.0, "layer_order": "free", "tracks": [
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":4.0,"midpoints":[at],"properties":{"text":"中間点"}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"中間点なし"}}]})
		board.select_track(0)
		board.seek(3.5)
		var line: Control = board._timeline
		line.point_at_playhead = level == 27
		if level < 0:
			line.fit_view()
		else:
			line.set_scale_level(level, 0.0)
			line.scroll_to_time(scroll)
		await _settle()
		var x: float = line.pixel(at)
		var width: float = (line.pixel(at + 1.0) - x) / 60.0
		var label := "解像度%s・倍率%s・表示始点%s" % [root.content_scale_size, level, scroll]
		var fixture: bool = line._view_start == scroll and x - 9.0 > line.LABELS and x + 20.0 < line.size.x
		fixture = fixture and (is_equal_approx(width, 20.0 if level == 27 else 1.0) if level >= 0 else x != roundf(x))
		_check(fixture, "表示位置の前提 %s (x=%s, width=%s, px/frame=%s)" % [label, x, line.size.x, width])
		if not fixture:
			continue
		for test: Array in [[-9.0,false], [-8.01,false], [-8.0,true], [8.0,true], [8.01,false], [9.0,false], [20.0,false]]:
			var dx: float = test[0]
			var expected: bool = test[1]
			var point := Vector2(x + dx, line.HEADER + 15.0)
			await _check_radius_menu(board, point, expected, [], "%s・差%spx" % [label, dx])
		await _check_radius_menu(board, Vector2(x + 7.0, line.HEADER + line.row_height + 15.0),
			false, [], "中間点のない別帯 " + label)


# 個々の端点は対象。複数が対象なら従来のフレーム距離と早い点を優先する。
func _point_remove_order(board: Control) -> void:
	for test: Array in [[[2080.0/60], 0.0, []], [[2120.0/60], 0.0, []],
			[[2080.0/60,2120.0/60], 0.0, [2120.0/60]], [[2085.0/60,2115.0/60], 0.2, [2115.0/60]]]:
		var points: Array = test[0]
		var dx: float = test[1]
		var remaining: Array = test[2]
		board.edit_shot({"duration": 150.0, "layer_order": "free", "tracks": [
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":48.0,"midpoints":points,"properties":{"text":"比較"}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":49.0,"midpoints":[35.0],"properties":{"text":"別帯"}}]})
		board.select_track(0)
		board.seek(3.5)
		var line: Control = board._timeline
		line.set_scale_level(15, 0.0)
		line.scroll_to_time(21.0)
		await _settle()
		var x: float = line.pixel(35.0)
		_check(line._view_start == 21.0 and is_equal_approx((line.pixel(36.0) - x) / 60.0, 0.4),
			"縮小して横送りした位置")
		await _check_radius_menu(board, Vector2(x + dx, line.HEADER + 15.0), true, remaining,
			"端点・フレーム順位 %s %s" % [str(points), root.content_scale_size])


# 右クリック時に表示される削除項目と、実行・取消後の作品データと履歴を見る。
func _check_radius_menu(board: Control, point: Vector2, expected: bool, remaining: Array, label: String) -> void:
	var before: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	await _right(board._timeline, point)
	var menu := board.find_child("StoryBandMenu", true, false) as PopupMenu
	var shown := is_instance_valid(menu) and menu.visible and _index(menu, "中間点を削除") >= 0
	_check(shown, "帯のメニュー " + label)
	if not shown:
		return
	var enabled := not _disabled(menu, "中間点を削除")
	_check(enabled == expected, "クリック位置の左右8px " + label)
	_check(board.shot == before and board.time == 3.5 and board.get_edit_history() == history,
		"右クリックだけでは変更なし " + label)
	if enabled:
		_choose(menu, "中間点を削除")
	menu.hide()
	await _settle()
	if enabled and expected:
		var after := before.duplicate(true)
		if remaining.is_empty():
			after.tracks[0].erase("midpoints")
		else:
			after.tracks[0].midpoints = remaining
		_check(board.shot == after and board.time == 3.5 and board.get_edit_history().position == history.position + 1,
			"クリック帯の対象の点だけを削除 " + label)
		_check(board.undo_edit() and board.shot == before and board.time == 3.5, "履歴1件で元に戻す " + label)
	elif not expected:
		_check(board.shot == before and board.get_edit_history() == history, "範囲外では削除しない " + label)
		# REDの対照で誤って有効だった場合も、次の入力を初期状態に戻す。
		if enabled:
			board.undo_edit()
	await _settle()
