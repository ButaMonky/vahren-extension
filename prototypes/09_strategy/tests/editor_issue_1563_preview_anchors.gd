# #1563 O3・O4・O9：プレビューで物をつかむ操作と表示を AviUtl2 2.1.21a に合わせたことを、
# エディターに本当の入力イベントを送って確かめる（xvfb-run で動かす）。
#   O3：本体ドラッグ＝移動、頂点＝拡大、本体 Alt＝拡大、頂点 Alt＝Z軸回転、本体 Ctrl＋Alt＝中心座標、
#       回転アンカー＝X/Y軸回転（Alt で Z軸回転）、Alt＋ダブルクリック＝正面、Shift＝吸着。
#   O4：移動軌跡の線と1フレームごとの点、開始・終了の印、中心点。
#   O9：style.conf の色と大きさ。
extends "res://tests/editor_cutscene_object_guide.gd"

const Guide := preload("res://scripts/strategy/cutscene_object_guide.gd")
const ACTOR := "actor"
const STILL := "still"
const WINDOW := "window"
# 一枚絵の立ち絵は X・Y が絵の中央。足元を前と同じ所に置くため、y と y のキーは絵の高さ72×拡大率2÷2 だけ上げる。
const LIFT := 72.0 * 2.0 * 0.5


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://preview-anchors-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	_shot = _anchor_fixture(folder)
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work._show_aux_bars(true)
	_work.select_track(_index(ACTOR))
	_work.seek(PLAYHEAD)
	await process_frame
	await RenderingServer.frame_post_draw
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	if not _check(_guide != null and _guide.visible and not _item(ACTOR).is_empty() and not _item(STILL).is_empty(),
			"下見に操作枠が出る"):
		await _finish()
		return
	_check(_guide.show_rotation and _guide.show_center and _guide.show_move_points
		and not _guide.section_anchor_at_center, "回転アンカー・中心点・軌跡の点は既定で表示（system.conf の既定）")
	_check(Guide.ANCHOR == Color("c0c0c0") and Guide.ANCHOR_SELECT == Color("c8c8c8")
		and Guide.ANCHOR_HOVER == Color("ffffff80") and Guide.ANCHOR_EDGE == Color("00000080")
		and Guide.ANCHOR_LINE == Color("ffffff80") and Guide.ANCHOR_IN == Color("a0ffa0")
		and Guide.ANCHOR_OUT == Color("ffa0a0") and Guide.CENTER_GROUP == Color("60c060")
		and Guide.HANDLE_X == Color("f05050") and Guide.HANDLE_Y == Color("208020")
		and Guide.HANDLE_Z == Color("5050f0") and Guide.ANCHOR_POINT_SIZE == 8.0, "色と大きさは style.conf の値")
	await _path_and_colors()
	_guide.snap_enabled = false
	_move_and_scale()
	_rotate_z()
	_center_move()
	_tilt_and_front()
	_shift_snap()
	_window_anchors()
	await _section_moves()
	await _finish()


func _anchor_fixture(folder: String) -> Dictionary:
	var actor := _portrait(folder, ACTOR, Color.CORAL, Vector2(700, 800))
	actor.properties.scale = 2.0
	actor.properties.y = 800.0 - LIFT
	actor.keys = {"x": [[0.0, 600.0, "linear"], [2.0, 900.0, "linear"], [4.0, 1100.0, "linear"]],
		"y": [[0.0, 800.0 - LIFT, "linear"], [4.0, 700.0 - LIFT, "linear"]]}
	var still := _portrait(folder, STILL, Color.STEEL_BLUE, Vector2(1400, 620))
	still.properties.scale = 2.0
	still.properties.y = 620.0 - LIFT
	var window := {"id": WINDOW, "kind": "message_window", "start": 0.0, "end": 4.0,
		"properties": {"x": 300.0, "y": 860.0, "width": 400.0, "height": 120.0}}
	return {"duration": 4.0, "tracks": [actor, still, window]}


# O4・O9：軌跡の点の数と位置、区間の枠（開始・終了・中間点）、中心点、アンカーの色を画素で確かめる。
func _path_and_colors() -> void:
	_click(_screen(_grip(_item(ACTOR))))
	var item := _item(ACTOR)
	var world: Transform2D = item.world
	var path: PackedVector2Array = item.get("path", PackedVector2Array())
	_check(path.size() == 241, "4秒の帯の軌跡は1フレームごとに241点（%d）" % path.size())
	if path.size() != 241:
		return
	_check(path[0].distance_to(world * Vector2(600, 800 - LIFT)) < 0.1
		and path[-1].distance_to(world * Vector2(1100, 700 - LIFT)) < 0.1, "軌跡の始めと終わりは帯の開始・終了の位置")
	_check(path[75].distance_to(item.pivot) < 0.1, "再生位置（1.25秒＝75フレーム目）の点は今の中心座標の点に重なる")
	var sections: PackedVector2Array = item.get("path_sections", PackedVector2Array())
	_check(sections.size() == 1 and sections[0].distance_to(world * Vector2(900, 750 - LIFT)) < 0.1,
		"途中の中間点（2秒）にも区間の印がある")
	_check(_item(STILL).get("path", PackedVector2Array()).is_empty(), "中間点の無い物には軌跡が無い")
	var points: Dictionary = _guide.handle_points(ACTOR)
	_check(points.center.distance_to(item.anchor) < 0.1 and points.center.distance_to(_center(item)) < 0.5,
		"一枚絵の立ち絵の中心点は絵の中央（x・y の点）")
	var dots: PackedVector2Array = item.get("path_dots", PackedVector2Array())
	_check(dots.size() == 17 and dots[1].distance_to(path[15]) < 0.1 and dots[-1].distance_to(path[-1]) < 0.1,
		"軌跡の点は帯を16に分けたフレームごと（4秒＝240フレームは15フレームごと）と終わりの17点（%d）" % dots.size())
	var boxes: Array[Dictionary] = _guide.section_boxes(ACTOR)
	_check(boxes.size() == 3 and boxes[2].index == 0 and boxes[2].color == Guide.ANCHOR_IN
		and boxes[1].index == 1 and boxes[1].color == Guide.ANCHOR_OUT and boxes[0].index == 2
		and boxes[0].color == Guide.ANCHOR, "1.25秒は0〜2秒の区間：開始は緑、終了（2秒）は赤、4秒の中間点は灰の枠")
	var red: PackedVector2Array = boxes[1].quad
	var shift: Vector2 = red[0] - item.quad[0]
	_check(shift.distance_to(sections[0] - item.pivot) < 0.1, "枠は操作枠をその中間点の位置まで平行に動かした形")
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(_color_near(image, _screen(points.scale + Vector2(Guide.CORNER_RADIUS, 0.0)), Guide.ANCHOR, 1)
		and not _color_near(image, _screen(points.scale), Guide.ANCHOR, 0), "頂点のアンカーは Anchor の中空の丸")
	_check(_color_near(image, _screen(boxes[2].quad[0]), Guide.ANCHOR_IN, 1), "区間の開始の枠は AnchorIn の破線")
	_check(_color_near(image, _screen(boxes[1].quad[0]), Guide.ANCHOR_OUT, 1), "区間の終了の枠は AnchorOut の破線")
	_check(_color_near(image, _screen(boxes[0].quad[0]), Guide.ANCHOR, 1), "ほかの中間点の枠は Anchor の破線")
	_check(_color_near(image, _screen(points.center), Guide.ANCHOR, 0), "中心点は Anchor の色")
	var turn: Vector2 = points.rotate
	_check(_color_near(image, _screen(turn + Vector2(Guide.SIMPLE_ROTATION_DRAW_RADIUS, 0)), Guide.ANCHOR, 1),
		"回転アンカーは AviUtl2 の画面と同じ半径16の中空円")
	var dot := dots[3]
	_check(_color_near(image, _screen(dot), Guide.ANCHOR, 0), "軌跡の点が出る")
	_guide.show_move_points = false
	_guide.queue_redraw()
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	_check(not _color_near(image, _screen(dot), Guide.ANCHOR, 0), "点の表示を切ると線だけになる")
	_guide.show_move_points = true
	_click(_screen(_grip(_item(STILL))), true)
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	_check(_color_near(image, _screen(_guide.handle_points(STILL).center), Guide.CENTER_GROUP, 0),
		"二つ選ぶと中心点は CenterGroup の色")
	_click(_screen(_grip(_item(STILL))))
	# AviUtl2 の実機：中間点の無い物は、今の位置に細い実線の枠だけ。緑の破線は出ない。
	_guide.call("_set_hover", {})
	_guide.queue_redraw()
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	var edge: PackedVector2Array = _item(STILL).quad
	var solid := true
	var green := false
	for share: float in [0.3, 0.4, 0.5, 0.6, 0.7]:
		var at: Vector2 = _screen(edge[0].lerp(edge[1], share))
		solid = solid and _color_near(image, at, Guide.STILL_LINE, 1)
		green = green or _color_near(image, at, Guide.ANCHOR_IN, 1)
	_check(solid and not green and _guide.section_boxes(STILL).is_empty(),
		"中間点の無い物の枠は細い実線（選択時の色 c8c8c8）で、緑の破線ではない")


# 本体のドラッグで移動、頂点のドラッグと本体の Alt＋ドラッグで拡大（中心座標の点は動かない）。
func _move_and_scale() -> void:
	var at := _grip(_item(STILL))
	var origin := _position(STILL)
	var count := _history()
	_drag(at, at + _delta(Vector2(40, -25)), false, false)
	_check(_position(STILL).distance_to(origin + Vector2(40, -25)) < 1.0 and _history() == count + 1,
		"本体のドラッグで移動し、一度の編集になる")
	_work.undo_edit()
	var points: Dictionary = _guide.handle_points(STILL)
	var vertex: Vector2 = points.scale
	var pivot: Vector2 = points.center
	count = _history()
	_drag(vertex, pivot + (vertex - pivot) * 1.5, false, false)
	_check(absf(float(_pose(STILL).scale) - 3.0) < 0.05 and _position(STILL).distance_to(origin) < 0.01
		and _history() == count + 1, "頂点のアンカーで拡大率だけが変わる")
	_work.undo_edit()
	at = _grip(_item(STILL))
	count = _history()
	_drag(at, pivot + (at - pivot) * 0.75, false, true)
	_check(absf(float(_pose(STILL).scale) - 1.5) < 0.05 and _position(STILL).distance_to(origin) < 0.01
		and _history() == count + 1 and _selected_id() == STILL, "本体の Alt＋ドラッグで拡大率を変える")
	_work.undo_edit()


# 頂点の Alt＋ドラッグで Z軸回転。回転アンカーの Alt＋ドラッグでも Z軸回転。
func _rotate_z() -> void:
	var points: Dictionary = _guide.handle_points(STILL)
	var vertex: Vector2 = points.vertices[1]
	var pivot: Vector2 = points.center
	var origin := _position(STILL)
	var count := _history()
	_drag(vertex, pivot + (vertex - pivot).rotated(deg_to_rad(-40.0)), false, true)
	_check(absf(float(_pose(STILL).rotation) + 40.0) < 0.5 and _position(STILL).distance_to(origin) < 0.01
		and float(_pose(STILL).scale) == 2.0 and _history() == count + 1, "頂点の Alt＋ドラッグでZ軸回転だけが変わる")
	_work.undo_edit()
	count = _history()
	_drag(pivot, pivot + Vector2(30, 0), false, true)
	_check(absf(float(_pose(STILL).rotation) - 30.0 * Guide.TILT_DEGREES_PER_PIXEL) < 0.1
		and float(_pose(STILL).rotation_x) == 0.0 and _history() == count + 1, "回転アンカーの Alt＋ドラッグは奥行きの軸（Z軸）")
	_work.undo_edit()


# 本体の Ctrl＋Alt＋ドラッグ：見た目がマウスに付いて動き、変わるのは中心X・中心Yだけ。
func _center_move() -> void:
	var at := _grip(_item(STILL))
	var before: PackedVector2Array = _item(STILL).quad.duplicate()
	var origin := _position(STILL)
	var count := _history()
	var move := Vector2(36, 18)
	_drag(at, at + move, false, true, true)
	var pose := _pose(STILL)
	var after: PackedVector2Array = _item(STILL).quad
	var stage_move := _stage_transform().affine_inverse().basis_xform(move) / 2.0
	_check(_position(STILL).distance_to(origin) < 0.01 and absf(float(pose.center_x) + stage_move.x) < 0.2
		and absf(float(pose.center_y) + stage_move.y) < 0.2, "Ctrl＋Alt＋ドラッグで中心X・中心Yだけが変わる")
	_check(after[0].distance_to(before[0] + move) < 1.0 and _history() == count + 1,
		"中心をずらした分だけ絵がマウスに付いて動き、一度の編集になる")
	_check(_guide.handle_points(STILL).center.distance_to(_item(STILL).anchor) < 0.1,
		"中心点（回転の支点）は x・y の点のまま")
	_work.undo_edit()


# 回転アンカーのドラッグで X/Y軸回転、Alt＋ダブルクリックで正面に向ける。
func _tilt_and_front() -> void:
	var pivot: Vector2 = _guide.handle_points(STILL).rotate
	var count := _history()
	_drag(pivot, pivot + Vector2(40, 20), false, false)
	var pose := _pose(STILL)
	_check(absf(float(pose.rotation_y) - 40.0 * Guide.TILT_DEGREES_PER_PIXEL) < 0.1
		and absf(float(pose.rotation_x) - 20.0 * Guide.TILT_DEGREES_PER_PIXEL) < 0.1
		and float(pose.rotation) == 0.0 and _history() == count + 1,
		"回転アンカーを横へ引くとY軸、縦へ引くとX軸で回る")
	var vertex: Vector2 = _guide.handle_points(STILL).vertices[1]
	_drag(vertex, pivot + (vertex - pivot).rotated(deg_to_rad(25.0)), false, true)
	_check(float(_pose(STILL).rotation) != 0.0, "Z軸も回しておく")
	count = _history()
	var body := _grip(_item(STILL))
	_double_click(_screen(body), true)
	pose = _pose(STILL)
	_check(float(pose.rotation_x) == 0.0 and float(pose.rotation_y) == 0.0 and float(pose.rotation) == 0.0
		and _history() == count + 1, "Alt＋ダブルクリックでX/Y/Z軸回転を0にして正面に向け、一度の編集になる")
	_double_click(_screen(body), false)
	_check(_history() == count + 1 and _selected_id() == STILL, "Alt の無いダブルクリックでは向きを変えない")
	count = _history()
	pivot = _guide.handle_points(STILL).rotate
	_drag(pivot, pivot + Vector2(50, 0), true, false)
	_check(absf(float(_pose(STILL).rotation_y) - 30.0) < 0.01 and _history() == count + 1,
		"Shift を足すと回転アンカーも15度刻みに吸着する")
	_work.undo_edit()
	_work.undo_edit()
	_work.undo_edit()
	_work.undo_edit()


# Shift＋ドラッグで吸着する。吸着の設定を切っていても Shift の間は吸着する。
func _shift_snap() -> void:
	var stage: Rect2 = _guide.get("_stage")
	var right: float = _item(STILL).quad[1].x
	var at := _grip(_item(STILL))
	var shift := stage.end.x - right - 3.0
	_drag(at, at + Vector2(shift, 0), false, false)
	_check(absf(_item(STILL).quad[1].x - (stage.end.x - 3.0)) < 0.5, "吸着を切った本体のドラッグは端へ寄せない")
	_work.undo_edit()
	at = _grip(_item(STILL))
	_drag(at, at + Vector2(shift, 0), true, false)
	_check(absf(_item(STILL).quad[1].x - stage.end.x) < 0.5, "Shift＋ドラッグで画面の端へ吸着する")
	_work.undo_edit()


# 窓にも標準描画の拡大・回転のアンカーが出て、回した枠が描いた窓に合う。
func _window_anchors() -> void:
	var box := _item(WINDOW)
	_click(_screen(_center(box)))
	var points: Dictionary = _guide.handle_points(WINDOW)
	if not _check(points.has("rotate") and points.has("scale") and _selected_id() == WINDOW
			and points.center.distance_to(_center(box)) < 0.1, "窓の中心点は枠の中央で、拡大と回転のアンカーがある"):
		return
	var count := _history()
	var vertex: Vector2 = points.vertices[2]
	var pivot: Vector2 = points.center
	_drag(vertex, pivot + (vertex - pivot).rotated(deg_to_rad(20.0)), false, true)
	var rotation := float(_window_pose().get("rotation", 0.0))
	var quad: PackedVector2Array = _item(WINDOW).quad
	_check(absf(rotation - 20.0) < 0.5 and _history() == count + 1, "窓も頂点の Alt＋ドラッグでZ軸回転する")
	_check(quad[2].distance_to(pivot + (vertex - pivot).rotated(deg_to_rad(rotation))) < 1.0,
		"回した窓の枠と頂点のアンカーが描いた向きに合う")
	_work.undo_edit()


# 移動の操作は AviUtl2 2.1.21a の実機と同じく中間点を増やさない。本体のドラッグはすべての中間点の
# X・Y に同じ量を足して軌跡ごと平行に動かし、区間の枠をつかむとその中間点の X・Y だけを動かす。
func _section_moves() -> void:
	_work.seek(PLAYHEAD)
	await process_frame
	_click(_screen(_grip(_item(ACTOR))))
	var track: Dictionary = _shot.tracks[_index(ACTOR)]
	var before := _shot.duplicate(true)
	var count := _history()
	var at := _grip(_item(ACTOR))
	_drag(at, at + _delta(Vector2(40, -30)), false, false)
	var x: Array = track.keys.x
	var y: Array = track.keys.y
	_check(x.size() == 3 and absf(float(x[0][1]) - 640.0) < 0.5 and absf(float(x[1][1]) - 940.0) < 0.5
		and absf(float(x[2][1]) - 1140.0) < 0.5, "区間の途中のドラッグは X のすべての中間点に同じ量を足す")
	_check(y.size() == 2 and absf(float(y[0][1]) - (770.0 - LIFT)) < 0.5 and absf(float(y[1][1]) - (670.0 - LIFT)) < 0.5,
		"Y もすべてのキーに同じ量を足し、キーは増やさない")
	_check(_position(ACTOR).distance_to(Vector2(600.0 + 300.0 * PLAYHEAD / 2.0, 800.0 - LIFT - 100.0 * PLAYHEAD / 4.0) + Vector2(40, -30)) < 1.0
		and _history() == count + 1, "今の位置はマウスに付いて動き、一度の編集になる")
	_work.undo_edit()
	_check(_shot == before, "元に戻せる")
	_work.seek(0.0)
	await process_frame
	track = _shot.tracks[_index(ACTOR)]
	at = _grip(_item(ACTOR))
	_drag(at, at + _delta(Vector2(-20, 10)), false, false)
	# AviUtl2 の解析：区間の開始フレームでは本体と開始の枠が同じ所に重なり、番号の小さい開始の枠が勝つ。
	_check(absf(float(track.keys.x[0][1]) - 580.0) < 0.5 and absf(float(track.keys.x[1][1]) - 900.0) < 0.5
		and absf(float(track.keys.y[0][1]) - (810.0 - LIFT)) < 0.5 and absf(float(track.keys.y[1][1]) - (700.0 - LIFT)) < 0.5,
		"区間の開始フレームで本体の所を押すと、重なった開始の枠をつかみ、開始の値だけを動かす")
	_work.undo_edit()
	_work.seek(PLAYHEAD)
	await process_frame
	track = _shot.tracks[_index(ACTOR)]
	var boxes: Array[Dictionary] = _guide.section_boxes(ACTOR)
	var last: Dictionary = boxes[0]
	var corners: PackedVector2Array = last.quad
	var middle := (corners[0] + corners[2]) * 0.5
	count = _history()
	_drag(middle, middle + _delta(Vector2(-60, 25)), false, false)
	_check(absf(float(track.keys.x[2][1]) - 1040.0) < 0.5 and absf(float(track.keys.y[1][1]) - (725.0 - LIFT)) < 0.5
		and float(track.keys.x[1][1]) == 900.0 and track.keys.x.size() == 3 and _history() == count + 1,
		"灰の枠（4秒の中間点）をつかむと、その中間点の X・Y だけが動く")
	var pin: Dictionary = _guide.section_pin
	var pair: Control = _work._property_rows["x"].input.pair
	_check(float(pin.get("time", -1.0)) == 4.0 and _guide.section_boxes(ACTOR)[-1].index == 1
		and float(pair.get_child(1).key_time) == 4.0,
		"枠を離すと、つかんだ中間点の区間に設定欄と枠の色が切り替わる（再生位置はそのまま）")
	_work.undo_edit()
	_check(_shot == before, "枠のドラッグも元に戻せる")
	_guide.section_pin = {}
	_guide.queue_redraw()
	# AviUtl2 の解析（PR #2539）：Ctrl を押して枠をつかむと、その物の本体をつかんで軌跡ごと動かす。
	track = _shot.tracks[_index(ACTOR)]
	count = _history()
	var snapping: bool = _guide.get("snap_enabled")
	_guide.set("snap_enabled", false)
	_drag(middle, middle + _delta(Vector2(-60, 25)), false, false, true)
	_guide.set("snap_enabled", snapping)
	_check(absf(float(track.keys.x[0][1]) - 540.0) < 0.5 and absf(float(track.keys.x[1][1]) - 840.0) < 0.5
		and absf(float(track.keys.x[2][1]) - 1040.0) < 0.5 and absf(float(track.keys.y[0][1]) - (825.0 - LIFT)) < 0.5
		and absf(float(track.keys.y[1][1]) - (725.0 - LIFT)) < 0.5 and track.keys.x.size() == 3 and _history() == count + 1,
		"Ctrl を押して枠をつかむと、本体と同じく全部の中間点に同じ量を足す")
	_work.undo_edit()
	_check(_shot == before, "Ctrl＋枠のドラッグも元に戻せる")
	_guide.section_pin = {}
	# 重なった本体どうしは、中心が押した所に近い（_pick_score の小さい）物を先につかむ。同じなら選んでいる物。
	var near_body := {"id": "near", "score": 10.0, "layer": 1}
	var far_body := {"id": "far", "score": 500.0, "layer": 0}
	var chosen := {"id": ACTOR, "score": 10.0, "layer": 2}
	_check(bool(_guide.call("_body_pick_before", near_body, far_body))
		and not bool(_guide.call("_body_pick_before", far_body, near_body))
		and bool(_guide.call("_body_pick_before", chosen, near_body)),
		"重なった本体は中心の近い物を先につかみ、同じ近さなら選んでいる物、次に手前の物")
	# 次に手前の物を先にする。順送りの並びは選択に左右されず、同じ位置の3枚を全部回れる。
	_check(bool(_guide.call("_body_pick_before", {"id": "a", "score": 1.0, "layer": 0}, {"id": "b", "score": 1.0, "layer": 1})),
		"同じ近さで選んでいなければ手前の物が先")
	var kept = _guide.items
	var kept_selected: PackedStringArray = _guide.selected
	var point: Vector2 = _guide.get("_stage").get_center()
	var square := PackedVector2Array([point + Vector2(-50, -50), point + Vector2(50, -50), point + Vector2(50, 50), point + Vector2(-50, 50)])
	var stacked: Array[Dictionary] = [{"id": "p", "quad": square}, {"id": "q", "quad": square}, {"id": "r", "quad": square}]
	_guide.items = stacked
	_guide.selected = PackedStringArray(["r"])
	var ring: PackedStringArray = _guide.call("_bodies_by_pick", point, false)
	var grab: PackedStringArray = _guide.call("_bodies_by_pick", point)
	_guide.selected = PackedStringArray(["p"])
	_check(ring == _guide.call("_bodies_by_pick", point, false) and ring.size() == 3 and grab[0] == "r",
		"順送りの並びは選択で変わらず、つかむ物は選んでいる物")
	_guide.items = kept
	_guide.selected = kept_selected
	# Ctrl を押して枠を押すだけなら、選択は変えずに区間を切り替える。
	var picked: PackedStringArray = _guide.selected.duplicate()
	for down: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		press.ctrl_pressed = true
		press.position = _screen(middle) - _guide.get_global_rect().position
		_guide.call("_gui_input", press)
	_check(_guide.selected == picked and float(_guide.section_pin.get("time", -1.0)) == 4.0 and _shot == before,
		"Ctrl＋枠のクリックは選択を変えない")
	_guide.section_pin = {}
	_guide.queue_redraw()
	await _same_value_boxes()
	# 枠のドラッグで足したキーは分けた区間の移動方法を受け継ぎ、元の位置へ戻すと消える。
	track = _shot.tracks[_index(ACTOR)]
	track.keys.y[0][2] = "inout"
	var red: PackedVector2Array = _guide.section_boxes(ACTOR)[1].quad
	at = red[2].lerp(red[0], 0.1)
	_drag(at, at + _delta(Vector2(0, 30)), false, false)
	var added: Array = _shot.tracks[_index(ACTOR)].keys.y
	_check(added.size() == 3 and String(added[1][2]) == "inout", "足した Y のキーは分けた区間の移動方法を受け継ぐ")
	_work.undo_edit()
	var pressed := _screen(at)
	_mouse(pressed, true, false, false, false)
	for step: Vector2 in [Vector2(0, 20), Vector2(0, 0)]:
		var motion := InputEventMouseMotion.new()
		motion.position = pressed + _delta(step)
		motion.global_position = motion.position
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
	_mouse(pressed, false, false, false, false)
	_check(_shot.tracks[_index(ACTOR)].keys.y.size() == 2, "元の位置へ戻したら、このドラッグで足したキーは残らない")
	_work.undo_edit()
	track = _shot.tracks[_index(ACTOR)]
	track.keys.y[0][2] = "linear"
	# Alt＋ダブルクリック（正面に向ける）は、区間の途中でも書き換える区間の値を0にする。
	track.keys["rotation"] = [[0.0, 0.0, "linear"], [2.0, 80.0, "linear"]]
	_work.seek(PLAYHEAD)
	await process_frame
	_double_click(_screen(_grip(_item(ACTOR))), true)
	var turned: Array = _shot.tracks[_index(ACTOR)].keys.rotation
	_check(turned.size() == 2 and float(turned[1][1]) == 0.0 and float(turned[0][1]) == 0.0,
		"区間の途中の Alt＋ダブルクリックは終了の値を0にする（足し算にしない）")
	_work.undo_edit()
	_shot.tracks[_index(ACTOR)].keys.erase("rotation")


# 直線移動で開始と終了が同じ値（物と二つの枠が重なる）でも、枠を一つずつ動かせる。
# 動かない物には破線の枠を出さず、今の位置に AnchorSelect（白に近い色）の細い実線の枠だけを出す。
# 重なった枠と本体は、重心が近くて小さい印が勝ち、同じなら番号の小さい開始の枠が勝つ（AviUtl2 の解析）。
func _same_value_boxes() -> void:
	_click(_screen(_grip(_item(STILL))))
	await RenderingServer.frame_post_draw
	var quad: PackedVector2Array = _item(STILL).quad
	var image := root.get_texture().get_image()
	_check(_guide.section_boxes(STILL).is_empty()
		and _color_near(image, _screen(quad[0].lerp(quad[1], 0.3)), Guide.ANCHOR_SELECT, 1)
		and not _color_near(image, _screen(quad[0].lerp(quad[1], 0.3)), Guide.ANCHOR_IN, 1),
		"動かない物は緑の破線ではなく、白に近い細い実線の枠")
	var before := _shot.duplicate(true)
	var still: Dictionary = _shot.tracks[_index(STILL)]
	still.keys = {"x": [[0.0, 1400.0, "linear"], [4.0, 1400.0, "linear"]]}
	_work.seek(PLAYHEAD)
	await process_frame
	var at := _grip(_item(STILL))
	_drag(at, at + _delta(Vector2(-150, 0)), false, false)
	var keys: Array = _shot.tracks[_index(STILL)].keys.x
	_check(absf(float(keys[0][1]) - 1250.0) < 0.5 and float(keys[1][1]) == 1400.0,
		"開始と終了が同じ値のとき、重なった所は手前の緑の枠（開始）だけを動かす")
	_drag(at, at + _delta(Vector2(100, 0)), false, false)
	keys = _shot.tracks[_index(STILL)].keys.x
	_check(absf(float(keys[0][1]) - 1250.0) < 0.5 and absf(float(keys[1][1]) - 1500.0) < 0.5,
		"残った終了の枠をつかむと、終了の値だけを動かす")
	_work.undo_edit()
	_work.undo_edit()
	_shot.tracks[_index(STILL)].erase("keys")
	_guide.section_pin = {}
	_check(_shot.tracks[_index(STILL)] == before.tracks[_index(STILL)], "元に戻す")
	_click(_screen(_grip(_item(ACTOR))))
	await process_frame


# 本体をつかむ点。一枚絵の立ち絵は絵の中央が中心座標の点（回転のアンカー）で、一つだけ選んだ時は
# XYZ回転の円（画面で半径16px）も当たるので、中央から真下へ絵の高さの35%外した絵の上を押す。
func _grip(row: Dictionary) -> Vector2:
	return _center(row) + (row.quad[3] - row.quad[0]) * 0.35


func _window_pose() -> Dictionary:
	for frame: Dictionary in Cuts.sample(_shot, PLAYHEAD).message_windows:
		if frame.id == WINDOW:
			return frame.pose
	return {}


func _double_click(point: Vector2, alt: bool) -> void:
	for double in [false, true]:
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			event.pressed = down
			event.double_click = double and down
			event.alt_pressed = alt
			root.push_input(event, true)


func _color_near(image: Image, point: Vector2, color: Color, reach: int) -> bool:
	var center := Vector2i(point.floor())
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var pixel := center + Vector2i(dx, dy)
			if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
				continue
			var found := image.get_pixelv(pixel)
			if absf(found.r - color.r) < 0.02 and absf(found.g - color.g) < 0.02 and absf(found.b - color.b) < 0.02:
				return true
	return false


func _finish() -> void:
	_work.queue_free()
	await process_frame
	print("プレビューのアンカー（O3・O4・O9）：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
