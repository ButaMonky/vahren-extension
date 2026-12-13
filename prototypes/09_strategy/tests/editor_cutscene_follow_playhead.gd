# #1209：拡大したまま再生すると、再生線が表示の外へ出たら横に送って追う。切れる・作者の横移動を奪わない・止まっている間は動かない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func zoom_in(timeline: Control) -> void:
	# 実機の倍率表で3秒未満になるまで送る。上限で止まれば下の判定で検出する。
	for i in timeline.ScaleBar.SCALE.size():
		if timeline._visible_duration() < 3.0:
			break
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.ctrl_pressed = true
		wheel.pressed = true
		wheel.position = Vector2(timeline.pixel(0.0) + 2, timeline.HEADER + 10)
		timeline._gui_input(wheel)

func visible_at(timeline: Control, t: float) -> bool:
	return t >= timeline._view_start and t <= timeline._view_start + timeline._visible_duration()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 20.0, "tracks": [{"id": "c", "kind": "text", "start": 0.0, "end": 20.0, "properties": {"text": "字幕"}}]})
	await process_frame
	var timeline: Control = board._timeline
	var follow := board.find_child("StoryFollowPlayhead", true, false) as CheckBox
	check(follow != null and follow.button_pressed, "「追従」があり、最初はオン")
	board.seek(0.0)
	zoom_in(timeline)
	var zoom: float = timeline._zoom
	check(timeline._visible_duration() < 3.0, "冒頭3秒未満に拡大")
	board._toggle()
	for i in 300: board._process(1.0 / 60.0)
	check(board._playing and is_equal_approx(board.time, 5.0) and visible_at(timeline, board.time), "5秒まで再生しても再生線が見える")
	check(is_equal_approx(timeline._zoom, zoom), "拡大率は変えない")
	# 作者が再生中に横へ動かしたら、その再生のあいだは追わない。
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(timeline.pixel(board.time), timeline.HEADER + 10)
	timeline._gui_input(wheel)
	for i in 10: timeline._gui_input(wheel)
	var start: float = timeline._view_start
	for i in 120: board._process(1.0 / 60.0)
	check(is_equal_approx(timeline._view_start, start), "再生中に横へ動かすと、その再生のあいだは追わない")
	board._toggle()
	check(not board._playing, "一時停止")
	var paused_start: float = timeline._view_start
	for i in 30: board._process(1.0 / 60.0) if board._playing else null
	check(is_equal_approx(timeline._view_start, paused_start), "一時停止中は動かない")
	board._toggle()
	for i in 60: board._process(1.0 / 60.0)
	check(visible_at(timeline, board.time), "次に再生を始めるとまた追う")
	board._toggle()
	follow.button_pressed = false
	timeline._view_start = 0.0
	board.seek(1.0)
	board._toggle()
	for i in 300: board._process(1.0 / 60.0)
	check(is_zero_approx(timeline._view_start), "切ると今までどおり表示を固定する")
	board.free()
	print("再生位置を追う　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
