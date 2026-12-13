# 移動方法の4種（直線移動(回転)・補間移動(時間制御)・補間移動(回転)・回転）の値とメニューを確認する。
extends "res://tests/editor_issue_1643_movement_menu.gd"

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const Keys := preload("res://scripts/keyframes.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Menu := preload("res://scripts/strategy/cutscene_movement_menu.gd")
const Stage3D := preload("res://scripts/strategy/cutscene_3d.gd")
const TimeCurve := preload("res://scripts/strategy/cutscene_time_curve.gd")


func _run() -> void:
	_check_rotate()
	_check_rotation_methods()
	_check_spline_curve()
	_check_settings()
	await _check_menu()
	print("移動方法4種 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _near(a: float, b: float, limit := 0.01) -> bool:
	return absf(a - b) <= limit


func _turn(value: float) -> float:
	return fposmod(value + 180.0, 360.0) - 180.0


# 回転：終了点を中心に、開始点から時計回りの円を描く。
func _check_rotate() -> void:
	var settings := {"degrees": 360.0}
	var lanes := {"x": [[0.0, 100.0, "rotate", settings], [4.0, 0.0]], "y": [[0.0, 0.0, "rotate", settings], [4.0, 0.0]]}
	var at := func(time: float) -> Vector2:
		return Vector2(Motion.sample(lanes.x, time, "", lanes, "x"), Motion.sample(lanes.y, time, "", lanes, "y"))
	_check(at.call(0.0).is_equal_approx(Vector2(100, 0)), "回転の開始は開始点")
	_check(at.call(1.0).distance_to(Vector2(0, 100)) < 0.01, "右から下へ回る（画面上の時計回り）")
	_check(at.call(2.0).distance_to(Vector2(-100, 0)) < 0.01, "半分で反対側")
	_check(at.call(3.999).distance_to(Vector2(100, 0)) < 0.5, "360°で開始点へ戻る")
	var radius_ok := true
	for i in 16:
		radius_ok = radius_ok and _near(at.call(i * 0.25).length(), 100.0)
	_check(radius_ok, "半径は開始点と終了点の距離")
	settings.degrees = -360.0
	_check(at.call(1.0).distance_to(Vector2(0, -100)) < 0.01, "負の角度は反時計回り")
	settings.degrees = 720.0
	_check(at.call(1.0).distance_to(Vector2(-100, 0)) < 0.01, "720°は2周する")
	settings.degrees = 360.0
	# 時間制御の曲線は帯の time_curves に持つ（#1563 T1）。回転は X の曲線を X・Y の両方で使う。
	var ring := {"id": "ring", "kind": "text", "start": 0.0, "end": 4.0, "keys": lanes}
	TimeCurve.store(ring, "x", TimeCurve.from_handles([0.5, 0.0, 1.0, 1.0]), false)
	var progress := Keys.ease_t("curve", 0.5, [0.5, 0.0, 1.0, 1.0])
	var angle := PI * 0.5 + TAU * progress
	var eased := Vector2(Motion.sample(lanes.x, 2.0, "", lanes, "x", ring), Motion.sample(lanes.y, 2.0, "", lanes, "y", ring))
	_check(eased.distance_to(Vector2(100.0 * sin(angle), -100.0 * cos(angle))) < 0.01 and progress < 0.4,
		"回転に時間制御が効く")
	var alone := [[0.0, 100.0, "rotate", {"degrees": 360.0}], [4.0, 0.0]]
	_check(_near(Motion.sample(alone, 1.0, "", {"x": alone}, "x"), 0.0) and _near(Motion.sample(alone, 2.0, "", {"x": alone}, "x"), -100.0),
		"相方の無いXは相方が動かないとみなす")
	var depth := [[0.0, 30.0, "rotate", {"degrees": 360.0}], [4.0, 90.0]]
	_check(Motion.sample(depth, 2.0, "", {"z": depth}, "z") == 30.0, "Zは開始点の値のまま（未確認）")
	var track := {"id": "ring", "kind": "text", "start": 0.0, "end": 4.0, "properties": {"text": "輪"}, "keys": lanes}
	var pose: Dictionary = Cuts._track_pose(track, 1.0)
	_check(Vector2(pose.x, pose.y).distance_to(Vector2(0, 100)) < 0.01, "ゲーム側の再生も同じ円を描く")


# 直線移動(回転)・補間移動(回転)：3軸の回転をひとつの向きとして最短で回す。
func _check_rotation_methods() -> void:
	var lanes := {"rot_x": [[0.0, 0.0, "linear_rot"], [1.0, 0.0]], "rot_y": [[0.0, 0.0, "linear_rot"], [1.0, 0.0]],
		"rot_z": [[0.0, 350.0, "linear_rot"], [1.0, 10.0]]}
	var z := func(time: float) -> float: return Motion.sample(lanes.rot_z, time, "", lanes, "rot_z")
	_check(z.call(0.0) == 350.0, "開始時刻は元の値")
	_check(_near(_turn(z.call(0.5)), 0.0) and _near(_turn(z.call(0.25)), -5.0), "350°→10°は+20°回る")
	_check(_near(Motion.sample(lanes.rot_x, 0.5, "", lanes, "rot_x"), 0.0), "他の軸は動かない")
	_check(_near(Motion.sample(lanes.rot_z, 0.5), 180.0), "組でなければ普通の直線移動")
	var partial := {"rot_z": lanes.rot_z, "rot_x": lanes.rot_x}
	_check(_near(Motion.sample(lanes.rot_z, 0.5, "", partial, "rot_z"), 180.0), "3つ揃わなければ普通の直線移動")
	var plain := [[0.0, 350.0, "linear_rot"], [1.0, 10.0]]
	_check(_near(Motion.sample(plain, 0.5, "", {"x": plain}, "x"), 180.0), "回転の組以外は普通の直線移動")
	lanes.rot_z = [[0.0, 0.0, "linear_rot"], [1.0, 720.0]]
	_check(_near(_turn(z.call(0.5)), 0.0), "向きが同じなら回らない（複数回転は消える）")
	lanes.rot_z = [[0.0, 0.0, "linear_rot", {"accel": true}], [1.0, 90.0]]
	lanes.rot_x = [[0.0, 0.0, "linear_rot", {"accel": true}], [1.0, 0.0]]
	_check(_near(z.call(0.5), 90.0 * 0.3125), "加速は最初の区間に3次の曲線で効く")
	lanes.rot_z = [[0.0, 0.0, "linear_rot", {"decel": true}], [1.0, 40.0, "linear_rot"], [2.0, 90.0]]
	lanes.rot_x = [[0.0, 0.0, "linear_rot", {"decel": true}], [1.0, 0.0, "linear_rot"], [2.0, 0.0]]
	lanes.rot_y = [[0.0, 0.0, "linear_rot"], [1.0, 0.0, "linear_rot"], [2.0, 0.0]]
	_check(_near(z.call(0.5), 20.0) and _near(z.call(1.5), 40.0 + 50.0 * 0.6875), "減速は最後の区間だけ")
	# 2軸にまたがる回転は、中間の向きが両端からちょうど同じ角度になる（最短の回り方）。
	lanes = {"rot_x": [[0.0, 90.0, "linear_rot"], [1.0, 90.0]], "rot_y": [[0.0, 0.0, "linear_rot"], [1.0, 90.0]],
		"rot_z": [[0.0, 0.0, "linear_rot"], [1.0, 0.0]]}
	var q := func(values: Vector3) -> Quaternion:
		return Basis.from_euler(values * (PI / 180.0), Motion.ROTATION_ORDER).get_rotation_quaternion()
	var middle := Vector3()
	for i in 3:
		var name: String = ["rot_x", "rot_y", "rot_z"][i]
		middle[i] = Motion.sample(lanes[name], 0.5, "", lanes, name)
	var from: Quaternion = q.call(Vector3(90, 0, 0))
	var to: Quaternion = q.call(Vector3(90, 90, 0))
	var half: Quaternion = q.call(middle)
	_check(_near(half.angle_to(from), half.angle_to(to), 0.0001) and _near(half.angle_to(from) * 2.0, from.angle_to(to), 0.0001),
		"2軸の回転も最短の向きの中間を通る")
	var curve_lanes := {}
	for name: String in ["rot_x", "rot_y", "rot_z"]:
		curve_lanes[name] = [[0.0, 0.0, "spline_rot"], [1.0, 30.0, "spline_rot"], [2.0, 10.0, "spline_rot"], [3.0, 60.0]]
	curve_lanes.rot_x = [[0.0, 0.0, "spline_rot"], [1.0, 0.0, "spline_rot"], [2.0, 0.0, "spline_rot"], [3.0, 0.0]]
	curve_lanes.rot_y = curve_lanes.rot_x.duplicate(true)
	var passes := true
	for point: Array in curve_lanes.rot_z:
		passes = passes and _near(Motion.sample(curve_lanes.rot_z, point[0], "", curve_lanes, "rot_z"), point[1])
	_check(passes, "補間移動(回転)は中間点を通る")
	var bent: float = Motion.sample(curve_lanes.rot_z, 1.5, "", curve_lanes, "rot_z")
	_check(bent > 10.0 and bent < 30.0 and not _near(bent, 20.0, 0.1), "補間移動(回転)は直線でなく曲線")
	var lone: Array = curve_lanes.rot_z
	var spline := []
	for key: Array in lone:
		spline.append([key[0], key[1], "spline"] if key.size() > 2 else key)
	_check(_near(Motion.sample(lone, 1.5), Motion.sample(spline, 1.5), 0.000001), "組でなければ普通の補間移動")
	var board := {"keys": curve_lanes}
	var values: Dictionary = Stage3D.values_at(board, Stage3D.BOARD_DEFAULTS, 1.5)
	_check(_near(values.rot_z, bent), "3D板の再生も同じ向きの補間")


# 補間移動(時間制御)：補間移動の曲線を、時間制御の進み具合で通る。中間点の時刻は使わない。
func _check_spline_curve() -> void:
	var identity := [0.25, 0.25, 0.75, 0.75]
	var keys := [[0.0, 0.0, "spline_curve", identity], [1.0, 10.0, "spline_curve", identity], [4.0, 40.0]]
	var spline := [[0.0, 0.0, "spline"], [1.0, 10.0, "spline"], [4.0, 40.0]]
	_check(_near(Motion.sample(keys, 2.0), 10.0, 0.001) and not _near(Motion.sample(spline, 2.0), 10.0, 0.5),
		"中間点の時刻を無視して等間隔に通る（未確認）")
	var expected := 0.5 * ((2.0 * 0.0) + (-0.0 + 10.0) * 0.5 + (2.0 * 0.0 - 0.0 + 40.0 - 40.0) * 0.25 + (-0.0 + 0.0 - 30.0 + 40.0) * 0.125)
	_check(_near(Motion.sample(keys, 1.0), expected, 0.001), "補間移動と同じ曲線式")
	var single := [[0.0, 0.0, "spline_curve", identity], [2.0, 30.0]]
	var plain := [[0.0, 0.0, "spline"], [2.0, 30.0]]
	var same := true
	for i in 9:
		same = same and _near(Motion.sample(single, i * 0.25), Motion.sample(plain, i * 0.25), 0.001)
	_check(same, "直線の時間制御なら補間移動と同じ")
	var eased := [[0.0, 0.0, "spline_curve"], [2.0, 30.0]]
	var owner := {"id": "eased", "start": 0.0, "end": 2.0, "keys": {"x": eased}}
	TimeCurve.store(owner, "x", TimeCurve.from_handles([0.5, 0.0, 1.0, 1.0]), false)
	var progress := Keys.ease_t("curve", 0.5, [0.5, 0.0, 1.0, 1.0])
	_check(_near(Motion.sample(eased, 1.0, "", owner.keys, "x", owner), Motion.sample(plain, 2.0 * progress), 0.001) and progress < 0.4, "時間制御の曲線で進む")
	_check(Motion.sample(keys, 4.0) == 40.0 and Motion.sample(keys, 0.0) == 0.0, "両端の値")


func _check_settings() -> void:
	_check(not Motion.valid_settings("rotate", null).is_empty(), "回転は角度が必要")
	_check(Motion.valid_settings("rotate", {"degrees": -720.0}).is_empty(), "回転の負の角度")
	_check(not Motion.valid_settings("rotate", {"degrees": 360.0, "handles": [2.0, 0.0, 1.0, 1.0]}).is_empty(), "回転の時間制御の範囲")
	_check(Motion.valid_settings("spline_curve", null).is_empty() and Motion.valid_settings("linear_curve", null).is_empty(),
		"時間制御の方法はキーに制御点を持たない（帯の time_curves）")
	_check(Motion.valid_settings("linear_rot", null).is_empty() and Motion.valid_settings("spline_rot", {"decel": true}).is_empty(), "回転2種の設定")
	_check(not Motion.valid_settings("linear_rot", {"accel": 1}).is_empty(), "加速は真偽値")
	var key := [0.0, 10.0, "linear_curve"]
	Menu.set_method(key, "spline_curve")
	_check(key.size() == 3 and key[2] == "spline_curve", "時間制御の方法どうしの切り替えはキーに設定を持たない（曲線は帯に残る）")
	Menu.set_method(key, "rotate")
	_check(key[3] == {"degrees": 360.0}, "回転へ切り替える")
	Menu.set_method(key, "linear_rot")
	_check(key.size() == 3, "直線移動(回転)は設定を持たない")
	Menu.set_method(key, "rotate")
	_check(key[3] == {"degrees": 360.0}, "回転の初期値は360°")


func _check_menu() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var menu := await _open(board)
	_check(menu != null and menu.visible, "メニューを開く")
	if menu == null:
		return
	for i in [3, 5, 6, 11]:
		_check(not menu.is_item_disabled(i), "選べる " + menu.get_item_text(i))
	# 参照式とエイリアスは #1563 の計算式・参照式・エイリアスでつながった。
	_check(not menu.is_item_disabled(13) and not menu.is_item_disabled(14), "参照式とエイリアスも選べる")
	var methods := {3: "linear_rot", 5: "spline_curve", 6: "spline_rot", 11: "rotate"}
	for id: int in methods:
		menu = await _open(board)
		await _choose(menu, id)
		var track: Dictionary = board._current()
		_check(track.keys.x[0][2] == methods[id] and track.keys.y[0][2] == methods[id], "XとYに設定 " + methods[id])
		_check(Cuts.validate(board.shot).is_empty(), "保存できる形 " + methods[id])
		menu = await _open(board)
		_check(menu.is_item_checked(id), "選んだ項目に印 " + methods[id])
		menu.hide()
		await _settle()
	_check(board._current().keys.x[0][3] == {"degrees": 360.0}, "回転の初期角度")
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	var field := board.find_child("StoryMotion_degrees", true, false) as SpinBox
	_check(field != null, "回転角の欄")
	if field != null:
		field.value = 180.0
		_check(board._current().keys.x[0][3].degrees == 180.0, "回転角を変える")
	board.free()
