# #1563 T1・T2：時間制御を項目ごとに物全体で1本の曲線にし、制御点の追加・削除・吸着・中間点とのリンクを確かめる。
extends "res://tests/editor_issue_1643_curve_view.gd"

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const TimeCurve := preload("res://scripts/strategy/cutscene_time_curve.gd")
const Presets := preload("res://scripts/strategy/cutscene_curve_presets.gd")
const Keys := preload("res://scripts/keyframes.gd")
const TimeControl := preload("res://scripts/strategy/cutscene_time_control.gd")


func _run() -> void:
	_check_sampling()
	_check_free_points()
	_check_link()
	_check_save()
	await _check_panel()
	print("時間制御の曲線 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _near(a: float, b: float, limit := 0.01) -> bool:
	return absf(a - b) <= limit


# 中間点2つ（1秒と2秒）、長さ4秒の文字の帯。X は 0→100→200→400 を直線移動(時間制御)で動く。
func _track() -> Dictionary:
	return {"id": "walk", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0, "midpoints": [1.0, 2.0],
		"properties": {"text": "歩く"},
		"keys": {"x": [[0.0, 0.0, "linear_curve"], [1.0, 100.0, "linear_curve"], [2.0, 200.0, "linear_curve"], [4.0, 400.0, "linear"]]}}


func _x(track: Dictionary, time: float) -> float:
	return Motion.sample(track.keys.x, time, track.id, track.keys, "x", track)


func _check_sampling() -> void:
	var track := _track()
	# 曲線が等速なら、中間点の時刻を無視して点を等間隔に通る（0→1 を3等分）。
	_check(_near(_x(track, 2.0), 150.0) and _near(_x(track, 4.0 / 3.0), 100.0), "等速：中間点の時刻を使わず等間隔に通る")
	_check(_near(_x(track, 0.0), 0.0) and _near(_x(track, 4.0), 400.0), "両端の値")
	# 加速移動の曲線を1本だけ持つ。区間ごとにやり直さず、物全体で1回だけ加速する。
	TimeCurve.store(track, "x", Presets.BUILTIN["加速移動"], false)
	var ok := true
	for i in 17:
		var t := i * 0.25
		var p := TimeCurve.progress(Presets.BUILTIN["加速移動"], t / 4.0)
		var place := p * 3.0
		var index := mini(floori(place), 2)
		var expected := lerpf([0.0, 100.0, 200.0, 400.0][index], [0.0, 100.0, 200.0, 400.0][index + 1], place - index)
		ok = ok and _near(_x(track, t), expected, 0.01)
	_check(ok, "物全体の1本の曲線で進み具合を決める")
	var speeds := []
	for i in 8:
		speeds.append(TimeCurve.progress(Presets.BUILTIN["加速移動"], (i + 1) / 8.0) - TimeCurve.progress(Presets.BUILTIN["加速移動"], i / 8.0))
	var faster := true
	for i in range(1, 8):
		faster = faster and speeds[i] >= speeds[i - 1] - 0.0001
	_check(faster, "加速は中間点をまたいでも続く（区間ごとに戻らない）")
	# 2点だけの曲線は、以前の取っ手2つの曲線と同じ値になる。
	var same := true
	for i in 11:
		var t := i / 10.0
		same = same and _near(TimeCurve.progress(TimeCurve.from_handles([0.5, 0.16, 0.08, 0.98]), t), Keys.ease_t("curve", t, [0.5, 0.16, 0.08, 0.98]), 0.000001)
	_check(same, "2点の曲線は以前の取っ手2つと同じ")
	# 補間移動(時間制御)・回転も同じ曲線を使う。
	var spline := _track()
	for key: Array in spline.keys.x:
		if key[2] == "linear_curve":
			key[2] = "spline_curve"
	TimeCurve.store(spline, "x", Presets.BUILTIN["加速移動"], false)
	var p := TimeCurve.progress(Presets.BUILTIN["加速移動"], 0.5)
	var place := p * 3.0
	var index := floori(place)
	_check(_near(_x(spline, 2.0), Motion._catmull_rom(spline.keys.x, index, place - index), 0.001), "補間移動(時間制御)も同じ曲線")
	var ring := {"id": "ring", "kind": "text", "start": 0.0, "end": 4.0, "properties": {"text": "輪"},
		"keys": {"x": [[0.0, 100.0, "rotate", {"degrees": 360.0}], [4.0, 0.0]], "y": [[0.0, 0.0, "rotate", {"degrees": 360.0}], [4.0, 0.0]]}}
	TimeCurve.store(ring, "x", Presets.BUILTIN["加速移動"], false)
	var angle := TAU * p
	var at := Vector2(Motion.sample(ring.keys.x, 2.0, "", ring.keys, "x", ring), Motion.sample(ring.keys.y, 2.0, "", ring.keys, "y", ring))
	_check(at.distance_to(Vector2(100.0 * sin(PI * 0.5 + angle), -100.0 * cos(PI * 0.5 + angle))) < 0.01, "回転は X の曲線で X・Y とも進む")


func _check_free_points() -> void:
	var track := _track()
	TimeCurve.store(track, "x", Presets.BUILTIN["加減速移動"], false)
	var before := []
	for i in 9:
		before.append(_x(track, i * 0.5))
	var points := TimeCurve.resolve(track, "x")
	points.insert(1, TimeCurve.point_on(points, 0.3))
	TimeCurve.store(track, "x", points, false)
	_check(TimeCurve.resolve(track, "x").size() == 3, "制御点を自由に足せる")
	_check(_near(TimeCurve.progress(TimeCurve.resolve(track, "x"), 0.3), TimeCurve.progress(Presets.BUILTIN["加減速移動"], 0.3), 0.0001), "足した点は曲線の上")
	# 「歩く→止まる→走る」：真ん中で値を止める点を足す。
	var stop := [[0.0, 0.0, 0.1, 0.1], [0.3, 0.4, 0.1, 0.0], [0.6, 0.4, 0.1, 0.0], [1.0, 1.0, 0.1, 0.1]]
	TimeCurve.store(track, "x", stop, false)
	_check(_near(_x(track, 1.6), _x(track, 2.0), 0.5) and _x(track, 4.0) == 400.0, "1本の曲線で止まってから進む")
	_check(TimeCurve.problem_points([[0.0, 0.0, 0, 0], [0.5, 0.2, 0, 0], [0.4, 0.3, 0, 0], [1.0, 1.0, 0, 0]]) != "", "時間の順でない点は受け付けない")


func _check_link() -> void:
	var track := _track()
	TimeCurve.set_link(track, "x", true)
	var points := TimeCurve.resolve(track, "x")
	_check(points.size() == 4 and _near(points[1][0], 0.25, 0.0001) and _near(points[2][0], 0.5, 0.0001), "リンクで中間点ごとに制御点")
	_check(_near(_x(track, 1.0), 100.0, 0.01) and _near(_x(track, 2.0), 200.0, 0.01), "リンク中は中間点の時刻にその値を通る")
	track.midpoints[0] = 1.5
	points = TimeCurve.resolve(track, "x")
	_check(_near(points[1][0], 0.375, 0.0001), "中間点を動かすと制御点も動く")
	track.keys.x[1][0] = 1.5
	_check(_near(_x(track, 1.5), 100.0, 0.01), "動かした中間点の時刻に通る")
	var index := TimeCurve.add_midpoint(track, 3.0)
	points = TimeCurve.resolve(track, "x")
	_check(index == 2 and track.midpoints == [1.5, 2.0, 3.0] and points.size() == 5 and _near(points[3][0], 0.75, 0.0001), "中間点を足すと制御点も足す")
	TimeCurve.remove_midpoint(track, 0)
	points = TimeCurve.resolve(track, "x")
	_check(track.midpoints == [2.0, 3.0] and points.size() == 4 and _near(points[1][0], 0.5, 0.0001), "中間点を消すと結んだ制御点も消す")
	TimeCurve.set_link(track, "x", false)
	track.midpoints = [1.0]
	_check(TimeCurve.resolve(track, "x").size() == 4 and not TimeCurve.linked(track, "x"), "リンクを外すと点は自由に残る")


func _check_save() -> void:
	var track := _track()
	TimeCurve.store(track, "x", [[0.0, 0.0, 0.2, 0.0], [0.4, 0.7, 0.1, 0.1], [1.0, 1.0, 0.3, 0.0]], false)
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [track]}
	_check(Cuts.validate(shot).is_empty(), "保存できる形")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(loaded).is_empty(), "読み直しても正しい")
	var same := true
	for i in 9:
		same = same and _near(_x(loaded.tracks[0], i * 0.5), _x(track, i * 0.5), 0.000001)
	_check(same, "読み直しても同じ動き")
	var broken: Dictionary = shot.duplicate(true)
	broken.tracks[0].time_curves.x.points[1][0] = 2.0
	_check(not Cuts.validate(broken).is_empty(), "範囲外の点は保存できない")
	broken = shot.duplicate(true)
	broken.tracks[0].time_curves.nothing = {"points": TimeCurve.DEFAULT_POINTS}
	_check(not Cuts.validate(broken).is_empty(), "無い項目の曲線は保存できない")
	var old: Dictionary = shot.duplicate(true)
	old.tracks[0].keys.x[0] = [0.0, 0.0, "spline_curve", [0.5, 0.0, 1.0, 1.0]]
	_check(Cuts.validate(old).is_empty(), "以前のキーの取っ手は読み飛ばす")


func _check_panel() -> void:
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
	_check(panel.curve_channel == "x" and view.is_visible_in_tree(), "時間制御の方法を選ぶと物全体の曲線を編集")
	_check(panel.title.text.contains("[X] 直線移動(時間制御)"), "見出しに項目と方法")
	var track: Dictionary = board._current()
	var origin: Vector2 = view.global_position
	# AviUtl2 と同じ向き：横が時間、縦が値。
	_check(view.plot_position(Vector2(0.0, 0.0)).x < view.plot_position(Vector2(1.0, 0.0)).x
		and view.plot_position(Vector2(0.0, 0.0)).y > view.plot_position(Vector2(0.0, 1.0)).y, "横が時間・縦が値（下が開始値）")
	# ダブルクリックでは制御点を足さない（AviUtl2 の時間制御編集に無い）。
	var history: int = board.get_edit_history().position
	var before := board.shot.duplicate(true)
	await _double(origin + view.plot_position(Vector2(0.45, 0.3)))
	_check(TimeCurve.resolve(board._current(), "x").size() == 2 and board.get_edit_history().position == history, "ダブルクリックでは足さない")
	# 何も無い所を押すと再生位置がそこへ動く（コマにそろう）。
	var empty_seek: Vector2 = origin + view.plot_position(Vector2(0.25, 0.8))
	await _gesture(empty_seek, empty_seek, MOUSE_BUTTON_LEFT)
	track = board._current()
	var seek_at: float = Cuts.key_origin(track) + 0.25 * TimeCurve.span(track)
	_check(absf(board.time - seek_at) <= 1.0 / 60.0 + 0.0001 and _near(roundf(board.time * 60.0) / 60.0, board.time, 0.0001), "空所を押すと再生位置を動かす")
	_check(board.get_edit_history().position == history, "再生位置の移動は履歴に入れない")
	# 右クリックの「制御点を追加」で、押した所（時間・値）に点を足す。取っ手は横向き。
	var menu := await _curve_menu(board, view, origin + view.plot_position(Vector2(0.45, 0.3)))
	_check(_item(menu, "制御点を追加") >= 0 and not menu.is_item_disabled(_item(menu, "制御点を追加")), "右クリックで追加を選べる")
	await _press(menu, "制御点を追加")
	track = board._current()
	var points: Array = TimeCurve.resolve(track, "x")
	_check(points.size() == 3 and _near(points[1][0], 0.45, 0.02) and _near(points[1][1], 0.3, 0.02) and points[1][3] == 0.0, "押した所に制御点を追加")
	_check(board.get_edit_history().position == history + 1, "追加は履歴1件")
	# マウスを載せた点は強調する（AnchorSelect の塗った丸）。
	var over: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	await _move(over)
	_check(view.hover_part == TimeControl.Part.POINT and view.hover_index == 1, "載せた点を覚える")
	await _move(origin + view.plot_position(Vector2(0.9, 0.9)))
	_check(view.hover_part == TimeControl.Part.NONE, "離れると強調を消す")
	# 再生位置へ 8px 以内なら吸着する（時間は横）。
	board.seek(float(track.start) + length * 0.5)
	await _settle()
	var head: float = (board.time - Cuts.key_origin(track)) / TimeCurve.span(track)
	var grab: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	var near: Vector2 = origin + view.plot_position(Vector2(head, 0.6)) + Vector2(5, 0)
	await _gesture(grab, near, MOUSE_BUTTON_LEFT)
	points = TimeCurve.resolve(board._current(), "x")
	_check(_near(points[1][0], head, 0.000001), "再生位置に吸着")
	_check(board.get_edit_history().position == history + 2, "ドラッグは履歴1件")
	var far: Vector2 = origin + view.plot_position(Vector2(head, 0.6)) + Vector2(14, 0)
	await _gesture(near - Vector2(5, 0), far, MOUSE_BUTTON_LEFT)
	points = TimeCurve.resolve(board._current(), "x")
	_check(not _near(points[1][0], head, 0.001), "8pxより遠ければ吸着しない")
	# 右クリックで制御点を削除。
	var spot: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	menu = await _curve_menu(board, view, spot)
	_check(menu != null and not menu.is_item_disabled(_item(menu, "制御点を削除")) and menu.is_item_disabled(_item(menu, "制御点を追加")), "点の上で削除だけ選べる")
	await _press(menu, "制御点を削除")
	_check(TimeCurve.resolve(board._current(), "x").size() == 2, "制御点を削除")
	_check(board.undo_edit() and TimeCurve.resolve(board._current(), "x").size() == 3, "削除を取り消す")
	await _settle()
	board.undo_edit()
	board.undo_edit()
	board.undo_edit()
	await _settle()
	_check(board.shot == before, "全部取り消すと元どおり")
	# 始点の値は縦にだけ動かせる（時間は 0 のまま）。
	var start_point: Vector2 = origin + view.plot_position(Vector2.ZERO)
	await _gesture(start_point, start_point + Vector2(30, -40), MOUSE_BUTTON_LEFT)
	points = TimeCurve.resolve(board._current(), "x")
	_check(points[0][0] == 0.0 and points[0][1] > 0.05 and Cuts.validate(board.shot).is_empty(), "始点は値だけ動く")
	board.undo_edit()
	await _settle()
	# リンク：右クリックのメニューで切り替え、制御点の横移動で中間点が動く。
	var empty: Vector2 = origin + view.plot_position(Vector2(0.9, 0.1))
	menu = await _curve_menu(board, view, empty)
	var link := _item(menu, "中間点と制御点をリンク")
	_check(link >= 0 and not menu.is_item_disabled(link) and not menu.is_item_checked(link), "リンクの項目")
	await _press(menu, "中間点と制御点をリンク")
	track = board._current()
	points = TimeCurve.resolve(track, "x")
	_check(TimeCurve.linked(track, "x") and points.size() == 4, "リンクで中間点ごとの制御点")
	var first: float = track.midpoints[0]
	var value_before: float = points[1][1]
	grab = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	await _gesture(grab, grab + Vector2(30, -20), MOUSE_BUTTON_LEFT)
	track = board._current()
	var moved: float = track.midpoints[0]
	var absolute: float = Cuts.key_origin(track) + moved
	_check(moved > first + 0.05 and _near(roundf(absolute * 60.0) / 60.0, absolute, 0.0001), "制御点の横移動で中間点が動く（コマにそろう）")
	_check(_near(TimeCurve.resolve(track, "x")[1][0], moved / TimeCurve.span(track), 0.0001), "動かした中間点に制御点が付く")
	_check(_near(TimeCurve.resolve(track, "x")[1][1], value_before, 0.000001), "リンク中は時間だけ動き、値は変わらない")
	# リンク中の右クリックは中間点の追加になる（帯の中間点の操作）。
	menu = await _curve_menu(board, view, origin + view.plot_position(Vector2(0.85, 0.5)))
	_check(_item(menu, "中間点を追加") >= 0 and _item(menu, "制御点を追加") < 0, "リンク中は「中間点を追加」")
	await _press(menu, "中間点を追加")
	track = board._current()
	_check(track.midpoints.size() == 3 and TimeCurve.resolve(track, "x").size() == 5, "リンク中の追加は中間点の追加")
	# ゲーム側の再生と編集画面の値が同じ。
	var same := true
	for i in 21:
		var at := float(track.start) + length * i / 20.0
		var pose: Dictionary = Cuts._track_pose(track, at - Cuts.key_origin(track))
		var shown: float = board._property_at(track, "x", 0.0, at - Cuts.key_origin(track))
		same = same and _near(float(pose.x), shown, 0.000001)
	_check(same, "ゲームの再生と編集画面が同じ値")
	_check(Cuts.validate(board.shot).is_empty(), "編集後も保存できる")
	# オプション「時間制御へ変更した時に中間点と制御点のリンクを有効にする」。
	board.add_short_text()
	board._current().midpoints = [0.5]
	panel.link_on_change = true
	var movement := board.MovementMenu.new()
	board.add_child(movement)
	movement.setup(board, "x")
	movement.id_pressed.emit(2)
	await _settle()
	var added: Dictionary = board._current()
	_check(added.keys.x[0][2] == "linear_curve" and TimeCurve.linked(added, "x") and TimeCurve.resolve(added, "x").size() == 3,
		"オプションが有効なら時間制御へ変えたときにリンクする")
	_check(Cuts.validate(board.shot).is_empty(), "リンクした帯も保存できる")
	board.free()


# 右クリックしてメニューを開く。
func _curve_menu(board: Variant, _view: Variant, point: Vector2) -> PopupMenu:
	await _gesture(point, point, MOUSE_BUTTON_RIGHT)
	return board._panel_layout.get_child(-1) as PopupMenu


func _item(menu: PopupMenu, label: String) -> int:
	if menu == null:
		return -1
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


func _press(menu: PopupMenu, label: String) -> void:
	var index := _item(menu, label)
	if menu == null or index < 0:
		_check(false, "メニューに「%s」がある" % label)
		return
	menu.id_pressed.emit(menu.get_item_id(index))
	menu.hide()
	await _settle()


func _move(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame
	await _settle()


func _double(point: Vector2) -> void:
	for twice in [false, true]:
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = point
			click.global_position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.double_click = twice and down
			click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			root.push_input(click, true)
			await process_frame
	await _settle()
