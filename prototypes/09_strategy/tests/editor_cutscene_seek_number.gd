# #1216：演出の再生位置を、秒・コマ番号・「秒:コマ」で入力して移る。読めない値や場面の外は理由を出して動かさない。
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
	board.edit_shot({"duration": 45.0, "tracks": [{"id": "a", "kind": "caption", "start": 0.0, "end": 45.0, "properties": {"text": "字幕"}}]})
	await process_frame
	var field := board.find_child("StorySeekField", true, false) as LineEdit
	check(field != null, "再生の操作欄に移動の入力欄がある")
	var before: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	field.text = "12:37"
	field.text_submitted.emit(field.text)
	check(is_equal_approx(board.time, 12.0 + 37.0 / 60.0) and field.text.is_empty(), "12:37 で12秒と37コマへ")
	field.text = "757f"
	field.text_submitted.emit(field.text)
	check(is_equal_approx(board.time, 757.0 / 60.0), "757f で先頭から757コマ目へ")
	field.text = "30.5"
	field.text_submitted.emit(field.text)
	check(is_equal_approx(board.time, 30.5), "30.5 で30.5秒へ")
	var timeline: Control = board._timeline
	for i in 4:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.ctrl_pressed = true
		wheel.pressed = true
		wheel.position = Vector2(timeline.pixel(1.0), timeline.HEADER + 10)
		timeline._gui_input(wheel)
	var zoom: float = timeline._zoom
	field.text = "40"
	field.text_submitted.emit(field.text)
	check(board.time >= timeline._view_start and board.time <= timeline._view_start + timeline._visible_duration() and is_equal_approx(timeline._zoom, zoom),
		"移動先を見える位置に出し、拡大率は変えない")
	for bad in ["abc", "50", "12:75", "-3"]:
		field.text = bad
		field.text_submitted.emit(field.text)
		check(is_equal_approx(board.time, 40.0) and board._track_status.visible and field.text == bad, "「%s」は理由を出して動かさない" % bad)
	board.seek(0.0)
	board._toggle()
	check(board._playing, "再生中")
	field.text = "5"
	field.text_submitted.emit(field.text)
	check(not board._playing and is_equal_approx(board.time, 5.0), "再生中に移ると一時停止する")
	check(board.shot == before and board.get_edit_history().labels.size() == history, "作品と履歴は変わらない")
	board.free()
	print("演出の再生位置を数字で移る　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
