# #1244：演出タイムラインでクリック待ちの目印を動かす途中に Esc を押すと、離しても台本・履歴・再生位置を変えない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "markers": [{"name": "待ち", "time": 2.0, "kind": "stop"}],
		"tracks": [{"id": "letter", "kind": "text", "source": "", "start": 1.0, "end": 5.0, "properties": {"text": "合図"}}]})
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	var y: float = (timeline.MARKER_TOP + timeline.HEADER) * 0.5
	var history_before: int = board.get_edit_history().labels.size()
	board.seek(0.5)
	var grab := Vector2(timeline.pixel(2.0), y)
	button(timeline, grab, true)
	check(timeline.marker_drag == 0, "目印をつかんだ")
	move(timeline, Vector2(timeline.pixel(4.0), y))
	check(is_equal_approx(board.time, 4.0), "ドラッグ中は再生位置が目印に付いていく")
	key(timeline, KEY_ESCAPE)
	check(timeline.marker_drag < 0, "Esc でドラッグをやめる")
	button(timeline, Vector2(timeline.pixel(4.0), y), false)
	check(is_equal_approx(float(board.shot.markers[0].time), 2.0), "離しても目印は2秒のまま")
	check(board.get_edit_history().labels.size() == history_before, "履歴も増えない")
	check(is_equal_approx(board.time, 0.5), "再生位置をつかむ前に戻す")
	# Esc を押さなければ今までどおり動き、取り消せる。
	button(timeline, Vector2(timeline.pixel(2.0), y), true)
	move(timeline, Vector2(timeline.pixel(4.0), y))
	button(timeline, Vector2(timeline.pixel(4.0), y), false)
	check(absf(float(board.shot.markers[0].time) - 4.0) < 0.05, "Esc なしのドラッグは今までどおり確定する")
	check(board.undo_edit() and is_equal_approx(float(board.shot.markers[0].time), 2.0), "取り消しもできる")
	# 帯のドラッグの Esc（#1222）は変わらない。
	var band_y: float = timeline.HEADER + 0.5 * timeline.ROW
	button(timeline, Vector2(timeline.pixel(3.0), band_y), true)
	move(timeline, Vector2(timeline.pixel(4.0), band_y))
	key(timeline, KEY_ESCAPE)
	button(timeline, Vector2(timeline.pixel(4.0), band_y), false)
	check(is_equal_approx(float(board.shot.tracks[0].start), 1.0), "帯のドラッグも Esc でやめられる")
	board.free()
	print("演出の目印のドラッグを Esc でやめる　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func button(timeline: Control, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	timeline._gui_input(event)

func move(timeline: Control, to: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)

func key(timeline: Control, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	timeline._gui_input(event)

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
