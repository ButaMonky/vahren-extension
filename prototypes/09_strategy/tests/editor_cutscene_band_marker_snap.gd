# #1218：演出タイムラインで帯の端・帯全体を Shift 付きでドラッグすると、近くの目印・クリック待ちの時刻へぴったり合う。
# 端のShift移動では長さを維持し、Alt では吸着しない。離したときに1回だけ編集し、Undo 1回で戻る。
# 鍵のかかった帯は動かない。目印や待ちそのものは変えない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const MarkerSnap := preload("res://scripts/strategy/cutscene_marker_snap.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 12.0, "markers": [
		{"name": "扉", "time": 6.13},
		{"name": "始まり", "time": 0.637},
		{"name": "待ち", "time": 6.137, "kind": "stop"}],
		"tracks": [
			{"id": "letter", "kind": "text", "source": "", "start": 1.0, "end": 4.0, "properties": {"text": "合図"}},
			{"id": "fixed", "kind": "text", "source": "", "start": 1.0, "end": 3.0, "locked": true, "properties": {"text": "鍵"}}]})
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	var y: float = row_y(board, "letter")
	var markers: Array = board.shot.markers.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	# 右端を、6.13秒の目印の少し左（2px）へ Shift 付きでドラッグ。6.137秒の待ちもすぐ右にあるが、近いほうの「扉」に合う。
	var target: float = timeline.pixel(6.13) - 2.0
	button(timeline, Vector2(timeline.pixel(4.0), y), true)
	move(timeline, Vector2(target, y), true)
	var snap: Dictionary = snap_of(timeline)
	check(not snap.is_empty() and String(snap.name) == "扉" and not bool(snap.stop), "ドラッグ中、吸着先は目印「扉」と分かる：%s" % MarkerSnap.label(snap))
	var alt := InputEventKey.new()
	alt.keycode = KEY_ALT
	alt.shift_pressed = true
	alt.pressed = true
	timeline._gui_input(alt)
	check(snap_of(timeline).is_empty() and timeline._band_guide[1] != 6.13, "動かさずにAltを押して吸着を解除")
	alt.pressed = false
	timeline._gui_input(alt)
	check(snap_of(timeline).get("time") == 6.13 and timeline._band_guide[1] == 6.13, "Altを離すだけで再吸着")
	timeline.queue_redraw()
	await process_frame
	button(timeline, Vector2(target, y), false, true)
	check(float(band(board, "letter").end) == 6.13, "右端が目印の6.13秒ぴったりに合う（いま %.4f 秒）" % float(band(board, "letter").end))
	check(board.get_edit_history().labels.size() == history + 1, "離したときに1回だけ編集する")
	check(board.undo_edit() and is_equal_approx(float(band(board, "letter").end), 4.0), "Undo 1回で元の長さに戻る")
	# クリック待ちのほうに近ければ、待ちの6.137秒へ。
	target = timeline.pixel(6.137) + 2.0
	button(timeline, Vector2(timeline.pixel(4.0), y), true)
	move(timeline, Vector2(target, y), true)
	button(timeline, Vector2(target, y), false, true)
	check(float(band(board, "letter").end) == 6.137, "クリック待ちの6.137秒にも0.01秒の刻みで丸めずに合う（いま %.4f 秒）" % float(band(board, "letter").end))
	board.undo_edit()
	# 目印から遠ければ端をマウスに合わせて帯全体を動かす。
	target = timeline.pixel(8.07)
	button(timeline, Vector2(timeline.pixel(4.0), y), true)
	move(timeline, Vector2(target, y), true)
	check(snap_of(timeline).is_empty(), "目印が遠いときは目印に吸着しない")
	button(timeline, Vector2(target, y), false, true)
	var end := float(band(board, "letter").end)
	check(is_equal_approx(end, 8.07) and is_equal_approx(end - band(board, "letter").start, 3.0), "長さを保って移動（いま %.4f 秒）" % end)
	board.undo_edit()
	# Alt を足すと吸着しない。
	target = timeline.pixel(6.13) - 2.0
	button(timeline, Vector2(timeline.pixel(4.0), y), true)
	move(timeline, Vector2(target, y), true, true)
	check(snap_of(timeline).is_empty(), "Alt では目印にも吸着しない")
	button(timeline, Vector2(target, y), false, true, true)
	var free_end := float(band(board, "letter").end)
	check(free_end != 6.13 and absf(free_end - 6.13) < 0.1, "Alt では離した位置のまま（いま %.4f 秒）" % free_end)
	board.undo_edit()
	# 帯全体を動かして、開始を目印に合わせる（つかむときは Shift なし、途中で Shift）。
	var grab: float = timeline.pixel(2.5)
	button(timeline, Vector2(grab, y), true)
	move(timeline, Vector2(grab + timeline.pixel(6.13) - timeline.pixel(1.0) - 2.0, y), true)
	check(not snap_of(timeline).is_empty() and String(snap_of(timeline).name) == "扉", "帯全体でも開始の近くの目印を吸着先にする")
	button(timeline, Vector2(grab + timeline.pixel(6.13) - timeline.pixel(1.0) - 2.0, y), false, true)
	check(is_equal_approx(float(band(board, "letter").start), 6.13) and is_equal_approx(float(band(board, "letter").end), 9.13),
		"帯全体を動かすと開始が6.13秒に合い、長さは変わらない（%.4f〜%.4f）" % [float(band(board, "letter").start), float(band(board, "letter").end)])
	check(board.undo_edit() and is_equal_approx(float(band(board, "letter").start), 1.0), "Undo 1回で元の位置に戻る")
	# 左端を合わせると右端も同じ量だけ動く。
	target = timeline.pixel(0.637) + 2.0
	button(timeline, Vector2(timeline.pixel(1.0), y), true)
	move(timeline, Vector2(target, y), true)
	button(timeline, Vector2(target, y), false, true)
	check(band(board, "letter").start == 0.637 and is_equal_approx(band(board, "letter").end, 3.637),
		"左端を目印に合わせ長さを維持")
	check(board.undo_edit() and band(board, "letter").start == 1.0, "左端の変更を一度で戻す")
	# 鍵のかかった帯は動かない。目印は変わらない。
	var locked_y: float = row_y(board, "fixed")
	button(timeline, Vector2(timeline.pixel(3.0), locked_y), true)
	move(timeline, Vector2(timeline.pixel(6.13), locked_y), true)
	button(timeline, Vector2(timeline.pixel(6.13), locked_y), false, true)
	check(is_equal_approx(float(band(board, "fixed").end), 3.0), "鍵のかかった帯は変えない")
	check(board.shot.markers == markers, "目印と待ちは変わらない")
	await _group_case(board)
	board.free()
	# 吸着先の選び方（近いほう。同じ距離なら早い時刻）。
	var list := [{"name": "後", "time": 2.0}, {"name": "前", "time": 1.0, "kind": "stop"}]
	check(String(MarkerSnap.nearest(list, PackedFloat64Array([1.4]), 0.5).name) == "前", "近いほうの目印を選ぶ")
	check(String(MarkerSnap.nearest(list, PackedFloat64Array([1.5]), 0.5).name) == "前", "同じ距離なら早い時刻を選ぶ")
	check(MarkerSnap.nearest(list, PackedFloat64Array([5.0]), 0.5).is_empty(), "遠ければ選ばない")
	print("帯の端を目印に吸着　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

# つかんだ帯の右端を基準にしてほかの帯も動かし、衝突回避時には吸着を解除する。
func _group_case(board: Board) -> void:
	board.edit_shot({"duration": 12.0, "layer_order": "free", "markers": [
		{"name": "合図", "time": 5.137, "kind": "stop"},
		{"name": "後半", "time": 6.137, "kind": "stop"}], "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 1.0, "end": 3.0, "properties": {"text": "先"}},
		{"id": "second", "kind": "text", "layer": 2, "start": 2.0, "end": 4.0, "properties": {"text": "後"}},
		{"id": "block", "kind": "text", "layer": 3, "start": 4.0, "end": 7.0,
			"locked": true, "properties": {"text": "固定"}}]})
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	var y := row_y(board, "first")
	board.select_track(0)
	var grab := Vector2(timeline.pixel(2.0), y)
	var drop := Vector2(timeline.pixel(4.137) + 2.0, y)
	button(timeline, grab, true)
	move(timeline, Vector2(drop.x, row_y(board, "block")), true)
	check(snap_of(timeline).is_empty(), "単独で移動先の固定字幕と重なるときは吸着表示を出さない")
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	timeline._gui_input(cancel)
	board._band_selection = {"first": true, "second": true}
	button(timeline, grab, true)
	move(timeline, drop, true)
	check(snap_of(timeline).get("stop", false) and band(board, "first").end == 3.0,
		"複数選択でつかんだ帯の右端が待ちに合い、確定前の作品は変わらない")
	var down := Vector2(drop.x, row_y(board, "second"))
	move(timeline, down, true)
	check(snap_of(timeline).is_empty() and is_zero_approx(timeline._group_plan.shift),
		"固定字幕の前にずれたら目印への吸着表示を消す")
	move(timeline, Vector2(timeline.pixel(5.137)+2.0, down.y), true)
	check(snap_of(timeline).is_empty() and is_equal_approx(timeline._group_plan.shift,5.0),
		"固定字幕の後ろにずれたら目印への吸着表示を消す")
	move(timeline, drop, true)
	button(timeline, drop, false, true)
	check(is_equal_approx(band(board, "first").end, 5.137) and is_equal_approx(band(board, "second").end, 6.137),
		"二本の間隔を維持して待ちに合わせる")
	check(board.undo_edit() and band(board, "first").end == 3.0 and band(board, "second").end == 4.0,
		"二本まとめて一操作で戻す")
	var edge_plan := board._band_drag_plan(band(board, "first"), Board.Timeline.BandHit.RIGHT_EDGE, 9.0000005, 1, 12.0000005)
	check(edge_plan.guide[1] == 12.0, "目印の時刻で場面の上限を越えない")


# ドラッグ中の吸着先（目印に吸着していなければ空）。
func snap_of(timeline: Control) -> Dictionary:
	var snap: Variant = timeline.get("_band_snap")
	return snap if snap is Dictionary else {}

# 段の並べ替えで番号が変わっても、IDで帯を探す。
func band(board: Control, id: String) -> Dictionary:
	for item: Dictionary in board.shot.tracks:
		if item.id == id:
			return item
	return {}

# その帯が載っている段の行の、縦の中央。
func row_y(board: Control, id: String) -> float:
	var timeline: Control = board._timeline
	for i in timeline.rows.size():
		for index: int in timeline.rows.at(i).members:
			if board.shot.tracks[index].id == id:
				return timeline.HEADER + (i + 0.5) * timeline.ROW
	return -1.0

func button(timeline: Control, at: Vector2, pressed: bool, shift := false, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	event.shift_pressed = shift
	event.alt_pressed = alt
	timeline._gui_input(event)

func move(timeline: Control, to: Vector2, shift := false, alt := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.shift_pressed = shift
	motion.alt_pressed = alt
	timeline._gui_input(motion)

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
