# #1206：拡大した演出タイムラインを「全体」で場面全体の表示に戻す。再生位置・選択・作品・履歴は変えない。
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
	for duration in [20.0, 180.0]:
		board.edit_shot({"duration": duration, "tracks": [
			{"id": "a", "kind": "caption", "start": 0.0, "end": duration, "properties": {"text": "冒頭"}},
			{"id": "b", "kind": "caption", "start": duration - 2.0, "end": duration, "properties": {"text": "末尾"}}]})
		await process_frame
		var timeline: Control = board._timeline
		board.select_track(1)
		board.seek(duration * 0.6)
		var before_shot: Dictionary = board.shot.duplicate(true)
		var history: int = board.get_edit_history().labels.size()
		for i in 5:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel.ctrl_pressed = true
			wheel.pressed = true
			wheel.position = Vector2(timeline.pixel(duration * 0.6), timeline.HEADER + 10)
			timeline._gui_input(wheel)
		check(timeline._visible_duration() < duration * 0.5, "%d秒：Ctrl+ホイールで拡大した" % duration)
		var fit := board.find_child("StoryTimelineFit", true, false) as Button
		check(fit != null, "「全体」がある")
		fit.pressed.emit()
		check(is_equal_approx(timeline._visible_duration(), duration) and is_zero_approx(timeline._view_start), "%d秒：0秒から最後まで見える" % duration)
		check(is_equal_approx(board.time, duration * 0.6) and board._current().id == "b", "再生位置と選んだ帯は変わらない")
		check(board.shot == before_shot and board.get_edit_history().labels.size() == history, "作品と履歴は変わらない")
	board.free()
	print("演出タイムラインの全体表示　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
