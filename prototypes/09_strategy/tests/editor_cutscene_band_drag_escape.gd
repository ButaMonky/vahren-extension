# #1222：演出タイムラインで帯を動かす・伸ばす途中に Esc を押すと、離しても台本と履歴を変えない。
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
	board.edit_shot({"duration": 6.0, "tracks": [{"id": "letter", "kind": "caption", "source": "", "start": 1.0, "end": 3.0, "properties": {"text": "合図"}}]})
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	var y: float = timeline.HEADER + 0.5 * timeline.ROW
	var history_before: int = board.get_edit_history().labels.size()
	board.seek(0.5)
	var grab := Vector2(timeline.pixel(2.0), y)
	button(timeline, grab, true)
	move(timeline, Vector2(timeline.pixel(3.0), y))
	check(timeline._band_row >= 0, "帯をつかんで動かしている")
	key(timeline, KEY_ESCAPE)
	check(timeline._band_row < 0, "Esc で仮のガイドを消す")
	button(timeline, Vector2(timeline.pixel(3.0), y), false)
	var track: Dictionary = board.shot.tracks[0]
	check(is_equal_approx(float(track.start), 1.0) and is_equal_approx(float(track.end), 3.0), "離しても帯の時間は変わらない")
	check(board.get_edit_history().labels.size() == history_before, "履歴も増えない")
	check(is_equal_approx(board.time, 0.5), "再生位置も動かさない")
	# 端の伸縮でも同じ。
	button(timeline, Vector2(timeline.pixel(3.0) - 1.0, y), true)
	move(timeline, Vector2(timeline.pixel(4.5), y))
	key(timeline, KEY_ESCAPE)
	button(timeline, Vector2(timeline.pixel(4.5), y), false)
	check(is_equal_approx(float(board.shot.tracks[0].end), 3.0), "右端の伸縮も Esc でやめられる")
	# Esc を押さなければ今までどおり動く。
	button(timeline, grab, true)
	move(timeline, Vector2(timeline.pixel(3.0), y))
	button(timeline, Vector2(timeline.pixel(3.0), y), false)
	check(is_equal_approx(float(board.shot.tracks[0].start), 2.0), "Esc なしのドラッグは今までどおり確定する")
	check(board.undo_edit() and is_equal_approx(float(board.shot.tracks[0].start), 1.0), "取り消しもできる")
	board.free()
	print("演出の帯のドラッグを Esc でやめる　成功 %d、失敗 %d" % [passed, failed])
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
