# #1563 T4・T6・T2 の残り：時間制御編集の中間点の表示の切り替え、プリセットの1ファイル保存、
# リンク中の Shift＋移動（前後の中間点もまとめて動かす）を確かめる。
extends "res://tests/editor_issue_1563_time_curve.gd"

const Ease := preload("res://scripts/strategy/cutscene_time_control.gd")
const MenuSettings := preload("res://scripts/strategy/cutscene_curve_menu_settings.gd")


func _run() -> void:
	_check_positions()
	_check_preset_text()
	await _check_editor()
	print("時間制御編集の細部 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 中間点の位置の計算（描く場所）。
func _check_positions() -> void:
	var straight := [[0.0, 0.0, 0.25, 0.25], [1.0, 1.0, 0.25, 0.25]]
	var spots := TimeCurve.midpoint_positions(straight, [0.25, 0.5], false)
	_check(spots.size() == 2 and _near(spots[0].y, 1.0 / 3.0, 0.0001) and _near(spots[1].y, 2.0 / 3.0, 0.0001), "リンクなし：中間点を値の上に等間隔")
	_check(_near(spots[0].x, 1.0 / 3.0, 0.01) and _near(spots[1].x, 2.0 / 3.0, 0.01), "リンクなし：曲線がその値に届く時刻")
	var accel: Array = Presets.BUILTIN["加速移動"]
	spots = TimeCurve.midpoint_positions(accel, [0.5], true)
	_check(_near(spots[0].x, 0.5, 0.000001) and _near(spots[0].y, TimeCurve.progress(accel, 0.5), 0.000001), "リンク中：中間点の時刻で曲線を読んだ値")
	var back := [[0.0, 0.0, 0.1, 0.0], [0.5, 0.3, 0.1, 0.0], [1.0, 1.0, 0.1, 0.0]]
	_check(_near(TimeCurve.progress(back, TimeCurve.time_of(back, 0.2)), 0.2, 0.01), "値から時刻を探す")
	_check(TimeCurve.time_of([[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]], 1.5) < 0.0, "届かない値は負")
	_check(Ease.SHOW_POSITION_DEFAULT and Ease.SHOW_TIME_DEFAULT, "既定は両方 有効（DisplaySectionPosition=1、DisplaySectionTime=1）")


# プリセットのファイルの中身の読み書き。
func _check_preset_text() -> void:
	var three := [[0.0, 0.0, 0.2, 0.1], [0.4, 0.7, 0.1, 0.05], [1.0, 1.0, 0.3, 0.0]]
	var text := Presets.write_text(three)
	_check(text.ends_with("\r\n") and text.split("\r\n")[1].split(",").size() == 12, "制御点ごとに4つの数（3点で12）")
	_check(Presets.read_points(text) == three, "書いて読むと同じ点")
	_check(Presets.read_points("0.5,0,0,0") == Presets.BUILTIN["加速移動"], "4つの数は始点と終点の速さだけの短い書き方")
	_check(Presets.read_points("等速移動=") == Presets.BUILTIN["等速移動"], "数が無ければ等速")
	_check(Presets.read_points("; 説明\r\nx=0,0,0.5,0,1,1,0,0\r\n") == Presets.BUILTIN["加速移動"], "説明の行と「名前=」を飛ばす")
	_check(Presets.read_points("0,0,0,0,1") == null, "数の数が4の倍数でなければ読まない")
	_check(Presets.read_points("0,0,0,0,0.5,2,0,0,1,1,0,0") == null, "範囲外の値は読まない")
	_check(Presets.read_points("0,0,a,0") == null, "数でない値は読まない")


func _check_editor() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var data: Dictionary = board.shot.tracks[0]
	var length := float(data.end) - float(data.start)
	data.midpoints = [snappedf(length / 3.0, 1.0 / 60.0), snappedf(length * 2.0 / 3.0, 1.0 / 60.0)]
	data.keys = {"x": [[0.0, 0.0, "linear_curve"], [data.midpoints[0], 100.0, "linear_curve"], [data.midpoints[1], 200.0, "linear_curve"], [length, 400.0, "linear"]]}
	board.edit_shot(board.shot.duplicate(true))
	board._panel_layout._set_open("curve", true)
	board.select_track(0)
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	var panel := board._curve_panel
	var view: Variant = panel.graph._graph
	_check(panel.curve_channel == "x" and view.is_visible_in_tree(), "物全体の曲線を編集")
	await _check_display(board, panel, view)
	await _check_shift(board, panel, view)
	await _check_presets(board, panel)
	board.free()


# T4：右クリックのオプション「中間点の位置を表示」「中間点の時間を表示」。
# AviUtl2 と同じく、時間は縦の線、位置は横の線、両方のときは交点に丸。文字は描かない。
func _check_display(board: Board, panel: Variant, view: Variant) -> void:
	var origin: Vector2 = view.global_position
	var model: Dictionary = panel._curve_model()
	var ratios: Array = model.ratios
	_check(ratios.size() == 2 and model.get("values", []).size() == 2 and model.get("fps", 0.0) > 0.0 and model.get("length", 0.0) > 0.0, "表示に中間点の時間と値を渡す")
	var shown: Dictionary = await _pixels(view, ratios[0], model.values[0])
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	_check(shown.time and shown.position and shown.mark, "既定で中間点の時間の縦線・位置の横線・交点の丸を描く")
	for label: String in ["中間点の位置を表示", "中間点の時間を表示"]:
		var menu := await _curve_menu(board, view, origin + view.plot_position(Vector2(0.9, 0.1)))
		var index := _item(menu, label)
		_check(index >= 0 and menu.is_item_checkable(index), label + " はチェックの項目")
		if index >= 0:
			_check(not menu.is_item_disabled(index) and menu.is_item_checked(index), label + " は押せて有効")
		await _press(menu, label)
	_check(not panel.graph.show_section_position and not panel.graph.show_section_time, "押すと切り替わる")
	var hidden: Dictionary = await _pixels(view, ratios[0], model.values[0])
	_check(not hidden.time and not hidden.position and not hidden.mark, "無効にすると線と丸を描かない")
	var again := await _curve_menu(board, view, origin + view.plot_position(Vector2(0.9, 0.1)))
	_check(again != null and not again.is_item_checked(_item(again, "中間点の位置を表示")) and not again.is_item_checked(_item(again, "中間点の時間を表示")), "メニューのチェックも外れる")
	if again:
		again.hide()
	panel.graph.set_section_display(true, true)
	await _settle()
	var back: Dictionary = await _pixels(view, ratios[0], model.values[0])
	_check(back.time, "戻すとまた描く")


# 中間点の時間の縦線・位置の横線・交点の丸があるか。画面の色で調べる（Border を半分の濃さで Grouping に重ねた色）。
func _pixels(view: Variant, ratio: float, value: float) -> Dictionary:
	await _settle()
	var image := root.get_texture().get_image()
	var guide: Color = Ease.GROUPING.blend(Ease.GUIDE)
	var rect: Rect2 = view._plot_rect()
	var x := floori(view.global_position.x + view.plot_position(Vector2(ratio, 0.0)).x)
	var y := floori(view.global_position.y + view.plot_position(Vector2(0.0, value)).y)
	# 中央の点線（同じ色）と交わる所は数えない。
	var mid: Vector2 = view.global_position + rect.get_center()
	var time := false
	for column in range(x - 1, x + 2):
		for row in range(int(view.global_position.y + rect.position.y + 4), int(view.global_position.y + rect.end.y - 4), 7):
			if absf(row - mid.y) > 3 and absf(row - y) > 6:
				time = time or _same(image.get_pixel(column, row), guide)
	var position := false
	for row in range(y - 1, y + 2):
		for column in range(int(view.global_position.x + rect.position.x + 4), int(view.global_position.x + rect.end.x - 4), 7):
			# 曲線（中間点の所を通る）のぼかしの色も外す。
			if absf(column - mid.x) > 3 and absf(column - x) > 6:
				position = position or _same(image.get_pixel(column, row), guide)
	var mark := 0
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if _same(image.get_pixel(x + dx, y + dy), guide):
				mark += 1
	return {"time": time, "position": position, "mark": mark >= 9}


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.04 and absf(a.g - b.g) < 0.04 and absf(a.b - b.b) < 0.04


# T2 の残り：リンク中の Shift＋移動で前後の中間点もまとめて動かす。
func _check_shift(board: Board, panel: Variant, view: Variant) -> void:
	var origin: Vector2 = view.global_position
	panel._toggle_link()
	await _settle()
	var track: Dictionary = board._current()
	_check(TimeCurve.linked(track, "x"), "リンクする")
	var gap: float = float(track.midpoints[1]) - float(track.midpoints[0])
	var first: float = track.midpoints[0]
	var points := TimeCurve.resolve(track, "x")
	var history: int = board.get_edit_history().position
	# 点の右側（後ろ側）をつかんで後ろへ：つかんだ点より後ろの中間点も同じだけ動く。
	var grab: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1])) + Vector2(2, 0)
	await _shift_drag(grab, grab + Vector2(24, 0))
	track = board._current()
	_check(float(track.midpoints[0]) > first + 0.02, "Shift＋移動でつかんだ中間点が動く")
	_check(_near(float(track.midpoints[1]) - float(track.midpoints[0]), gap, 1.0 / 60.0 + 0.0001), "後ろの中間点も同じだけ動く（間隔を保つ）")
	_check(board.get_edit_history().position == history + 1, "まとめ移動は履歴1件")
	_check(_near(TimeCurve.resolve(track, "x")[2][0], float(track.midpoints[1]) / TimeCurve.span(track), 0.0001), "動いた中間点に制御点が付く")
	# 点の左側（前側）をつかんで前へ：つかんだ点より前の中間点も動き、後ろは動かない。
	var second: float = track.midpoints[1]
	first = track.midpoints[0]
	points = TimeCurve.resolve(track, "x")
	grab = origin + view.plot_position(Vector2(points[1][0], points[1][1])) + Vector2(-2, 0)
	await _shift_drag(grab, grab + Vector2(-20, 0))
	track = board._current()
	_check(float(track.midpoints[0]) < first - 0.02 and _near(float(track.midpoints[1]), second, 0.000001), "前側をつかむと前の中間点だけ動く")
	# Shift を押していなければ、つかんだ中間点だけ動く。
	gap = float(track.midpoints[1]) - float(track.midpoints[0])
	points = TimeCurve.resolve(track, "x")
	grab = origin + view.plot_position(Vector2(points[2][0], points[2][1])) + Vector2(2, 0)
	first = track.midpoints[0]
	await _gesture(grab, grab + Vector2(20, 0), MOUSE_BUTTON_LEFT)
	track = board._current()
	_check(_near(float(track.midpoints[0]), first, 0.000001) and float(track.midpoints[1]) - float(track.midpoints[0]) > gap + 0.02, "Shift なしは1つだけ")
	# 終点を越えては動かない（物の長さは変えない）。
	points = TimeCurve.resolve(track, "x")
	grab = origin + view.plot_position(Vector2(points[1][0], points[1][1])) + Vector2(2, 0)
	await _shift_drag(grab, grab + Vector2(900, 0))
	track = board._current()
	var last: float = float(track.midpoints[-1]) / TimeCurve.span(track)
	_check(last < 1.0 and float(track.midpoints[0]) < float(track.midpoints[1]), "終点を越えず順番も保つ")
	_check(Cuts.validate(board.shot).is_empty(), "まとめ移動の後も保存できる")
	panel._toggle_link()
	await _settle()


func _shift_drag(start: Vector2, end: Vector2) -> void:
	for down in [true, false]:
		var point := start if down else end
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.shift_pressed = true
		if not down:
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.relative = end - start
		root.push_input(motion, true)
		await process_frame
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.shift_pressed = true
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		if down:
			click.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(click, true)
		await process_frame
	await _settle()


# T6：プリセットを1つ1ファイルで保存する。
func _check_presets(board: Board, panel: Variant) -> void:
	var button: Variant = panel.curve_presets
	var dir := "user://test_time_details_%d" % Time.get_ticks_usec()
	button.use_folder(dir)
	var global := ProjectSettings.globalize_path(dir)
	# 前の形のファイル（3点の曲線・さらに前の取っ手の形・ファイル名に使えない文字・既定の名前）。
	var old := ConfigFile.new()
	old.set_value("time", "presets", {
		"三段": {"points": [[0.0, 0.0, 0.1, 0.0], [0.5, 0.2, 0.1, 0.1], [1.0, 1.0, 0.2, 0.0]]},
		"古い取っ手": {"kind": "curve", "handles": [0.5, 0.0, 0.5, 1.0]},
		"速い/遅い": {"points": [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.3, 0.0]]},
		"加速移動": {"points": [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]]},
		"壊れた": {"points": [[0.0, 0.0]]},
	})
	old.save(button.old_file)
	var menu: PopupMenu = button.get_popup()
	button._list()
	var labels := []
	for i in menu.item_count:
		labels.append(menu.get_item_text(i))
	_check(DirAccess.dir_exists_absolute(global), "フォルダが無いときだけ前の形から写す")
	_check(FileAccess.file_exists(dir.path_join("三段.params")) and FileAccess.file_exists(dir.path_join("古い取っ手.params")) and FileAccess.file_exists(dir.path_join("速い_遅い.params")), "1プリセット1ファイル（名前.params）")
	_check(not FileAccess.file_exists(dir.path_join("加速移動.params")) and not FileAccess.file_exists(dir.path_join("壊れた.params")), "既定の名前と壊れた点は写さない")
	_check(FileAccess.file_exists(button.old_file), "前のファイルは消さない")
	_check(labels.slice(0, 4) == ["等速移動", "加速移動", "減速移動", "加減速移動"] and labels.has("三段") and labels.has("速い_遅い") and labels.back() == "プリセットを作成", "メニューに既定と写したプリセット " + str(labels))
	_check(button.custom["三段"].points.size() == 3 and button.custom["古い取っ手"].points == TimeCurve.from_handles([0.5, 0.0, 0.5, 1.0]), "3点の曲線と取っ手の形を読む")
	# フォルダができた後は、前の形のファイルが変わっても写さない。
	old.set_value("time", "presets", {"あとから": {"points": [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]]}})
	old.save(button.old_file)
	button._read()
	_check(not button.custom.has("あとから"), "写すのは一度だけ")
	# 3点のプリセットを当てる（物全体の時間制御は何点でも使える）。
	var index := labels.find("三段")
	_check(not menu.is_item_disabled(index), "物全体では3点のプリセットも選べる")
	menu.index_pressed.emit(index)
	await _settle()
	var applied := TimeCurve.resolve(board._current(), "x")
	_check(applied.size() == 3 and _near(applied[1][0], 0.5, 0.000001) and _near(applied[1][1], 0.2, 0.000001), "3点のプリセットを適用")
	# 制御点を足して4点にした曲線を保存する。
	panel._add_curve_point(0.8)
	await _settle()
	var four := TimeCurve.resolve(board._current(), "x")
	_check(four.size() == 4, "制御点を足して4点")
	button._list()
	menu.index_pressed.emit(menu.item_count - 1)
	await _settle()
	var form: ConfirmationDialog = button.dialog
	_check(form != null and form.visible and form.title == "プリセットを作成 - 時間制御編集", "題名は「操作 - ウィンドウ名」 " + (form.title if form else ""))
	button.field.text = "減速移動"
	form.confirmed.emit()
	_check(form.visible and not button.warning.text.is_empty(), "既定の名前では保存できない")
	button.field.text = "a/b"
	form.confirmed.emit()
	_check(form.visible and button.warning.text.contains("使えません"), "ファイル名に使えない文字は断る")
	button.field.text = "Walk"
	form.confirmed.emit()
	await _settle()
	_check(not form.visible and FileAccess.file_exists(dir.path_join("Walk.params")), "4点の曲線を1ファイルで保存")
	var saved: Variant = Presets.read_points(FileAccess.get_file_as_string(dir.path_join("Walk.params")))
	var same: bool = saved is Array and saved.size() == 4
	if same:
		for i in 4:
			for j in 4:
				same = same and _near(saved[i][j], four[i][j], 0.000001)
	_check(same, "保存した点を読み戻すと同じ")
	# 同じ名前（大文字と小文字だけ違う）は上書きの確認。「いいえ」は入力に戻り、「はい」で上書き。
	panel.apply_whole_points(Presets.BUILTIN["加減速移動"].duplicate(true), "テスト")
	await _settle()
	button._list()
	menu.index_pressed.emit(menu.item_count - 1)
	await _settle()
	button.field.text = "walk"
	form.confirmed.emit()
	await _settle()
	var ask: ConfirmationDialog = button.ask
	_check(ask != null and ask.visible and ask.title == form.title, "上書きの確認（題名は作成と同じ）")
	if ask:
		ask.canceled.emit()
		ask.hide()
	await _settle()
	_check(form.visible and FileAccess.file_exists(dir.path_join("Walk.params")), "「いいえ」で入力に戻り、ファイルは前のまま")
	form.confirmed.emit()
	await _settle()
	ask = button.ask
	if ask:
		ask.confirmed.emit()
		ask.hide()
	await _settle()
	var names := Array(DirAccess.get_files_at(global))
	_check(not form.visible and names.has("walk.params") and not names.has("Walk.params"), "「はい」で上書き（新しい名前のファイル）")
	_check(Presets.read_points(FileAccess.get_file_as_string(dir.path_join("walk.params"))) == Presets.BUILTIN["加減速移動"], "上書きした中身")
	# 時間制御メニューの設定（並び・階層・表示）とつながっている。
	button.open_settings()
	var settings: Variant = button.settings
	var rows: VBoxContainer = settings.rows
	var row_names := []
	for row in rows.get_children():
		row_names.append(row.get_child(1).text)
	_check(row_names.has("walk") and row_names.has("三段"), "設定画面に保存したプリセット")
	for row in rows.get_children():
		if row.get_child(1).text == "三段":
			(row.get_child(0) as CheckBox).button_pressed = false
		if row.get_child(1).text == "walk":
			row.get_child(2).text = "自作\\速さ"
	settings.confirmed.emit()
	await _settle()
	_check(FileAccess.file_exists(button.menu_file), "メニューの設定を保存")
	button._list()
	labels.clear()
	var folder_menu: PopupMenu = null
	for i in menu.item_count:
		labels.append(menu.get_item_text(i))
		if menu.get_item_text(i) == "自作":
			folder_menu = menu.get_item_submenu_node(i)
	_check(not labels.has("三段"), "非表示にしたプリセットは出ない")
	var inner: PopupMenu = folder_menu.get_item_submenu_node(0) if folder_menu and folder_menu.item_count > 0 else null
	_check(inner != null and inner.get_item_text(0) == "walk", "階層「自作\\速さ」の中に入る")
	# 区間の曲線（取っ手2つ）を編集しているときは、3点以上のプリセットは選べない。
	board.add_short_text()
	board._current().keys = {"y": [[0.0, 0.0, "curve", [0.1, 0.2, 0.8, 0.8]], [1.0, 10.0, "linear"]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(1)
	board.channel = "y"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	if panel.curve_channel.is_empty() and not button.disabled:
		for row in rows.get_children():
			(row.get_child(0) as CheckBox).button_pressed = true
			row.get_child(2).text = ""
		settings.confirmed.emit()
		button._list()
		var three_index := -1
		var two_index := -1
		for i in menu.item_count:
			if menu.get_item_text(i) == "三段":
				three_index = i
			if menu.get_item_text(i) == "walk":
				two_index = i
		_check(three_index >= 0 and menu.is_item_disabled(three_index) and two_index >= 0 and not menu.is_item_disabled(two_index), "区間の曲線では3点以上のプリセットを選べない")
	else:
		_check(false, "区間の曲線を編集できる " + str([panel.curve_channel, button.disabled]))
	for entry in DirAccess.get_files_at(global):
		DirAccess.remove_absolute(global.path_join(entry))
	DirAccess.remove_absolute(global)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(button.old_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(button.menu_file))
