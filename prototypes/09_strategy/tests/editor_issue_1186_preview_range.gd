extends "res://tests/editor_issue_1646_preview_context.gd"

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")

# #1186：下見の再生範囲と繰り返し。終了の時刻は描かず、待ちは周ごとに数え直し、作品は変えない。


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	board.edit_shot({"duration": 8.0, "tracks": [], "markers": [{"id": "m1", "kind": "stop", "name": "a", "time": 3.0, "preview_wait": 1.0}]})
	await _settle()
	var original := board.shot.duplicate(true)
	var line: Control = board._timeline
	# 2.0～4.0秒（終了は含まない）
	line.frame_range.anchor = 120
	line.frame_range.current = 239
	_check(board._preview_span().is_equal_approx(Vector2(2.0, 4.0)), "範囲 %s" % board._preview_span())
	board.seek(0.0)
	_play(board)
	_check(is_equal_approx(board.time, 2.0), "範囲の外なら開始位置から %f" % board.time)
	board._process(1.0)
	_check(board._preview_clock.waiting and is_equal_approx(board.time, 3.0), "範囲内の待ちで止まる")
	board._process(1.1)
	board._process(2.0)
	_check(not board._playing and is_equal_approx(board.time, 239.0 / 60.0), "1回は最後のコマで止まる %f" % board.time)
	_play(board)
	_check(is_equal_approx(board.time, 2.0), "もう一度押すと開始位置から")
	board.pause()
	board.preview_repeat = true
	board.seek(2.0)
	_play(board)
	board._process(1.0)
	board._process(1.1)
	board._process(2.0)
	_check(board._playing and is_equal_approx(board.time, 2.0), "繰り返しは開始へ戻る %f" % board.time)
	board._process(1.0)
	_check(board._preview_clock.waiting and board._preview_clock.waits[0] < 0.5, "次の周は待ちを数え直す")
	board.pause()
	line.frame_range.clear()
	_check(board._preview_span().is_equal_approx(Vector2(0.0, 8.0)), "範囲なしの繰り返しは全体")
	board.seek(7.5)
	_play(board)
	board._process(1.0)
	_check(board._playing and is_equal_approx(board.time, 0.0), "全体の繰り返し %f" % board.time)
	board.pause()
	board.preview_repeat = false
	_check(board._preview_span().y < 0.0, "指定なしは今までどおり")
	line.frame_range.anchor = 120
	line.frame_range.current = 239
	board.preview_in_range = false
	_check(board._preview_span().y < 0.0, "範囲を使わない設定")
	_check(board.shot == original, "作品は変わらない")
	# 範囲の終わりちょうどの帯の待ちは飛ばさない。
	board.preview_in_range = true
	board.edit_shot({"duration": 8.0, "tracks": [], "markers": [
		{"id": "m1", "kind": "stop", "name": "a", "time": 4.0 - 0.000001, "preview_wait": 1.0},
		{"id": "m2", "kind": "stop", "name": "b", "time": 8.0 - 0.000001, "preview_wait": 1.0}]})
	await _settle()
	line.frame_range.anchor = 120
	line.frame_range.current = 239
	for repeat: bool in [false, true]:
		board.preview_repeat = repeat
		board.seek(2.0)
		_play(board)
		board._process(2.5)
		_check(board._playing and board._preview_clock.waiting, "範囲の終わりの待ちで止まる %s" % repeat)
		board._process(1.1)
		board._process(0.1)
		_check(board._playing == repeat and is_equal_approx(board.time, 2.0 if repeat else 239.0 / 60.0),
			"待ちのあとに止まるか折り返す %f" % board.time)
		board.pause()
	line.frame_range.clear()
	board.seek(7.5)
	_play(board)
	board._process(1.0)
	_check(board._preview_clock.waiting, "全体の繰り返しでも最後の待ちで止まる")
	board.pause()
	# 行き先などで範囲の外へ出たら、外を流さない。
	line.frame_range.anchor = 120
	line.frame_range.current = 239
	for target: float in [6.0, 0.5]:
		board.seek(2.5)
		_play(board)
		Clock.jump(board._preview_clock, board._preview_stops, target)
		board._process(0.0)
		_check(board._playing and is_equal_approx(board.time, 2.0), "範囲の外への移動は開始へ戻る %f" % board.time)
		board.pause()
	board.free()
	print("下見の範囲 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _play(board: Board) -> void:
	board._toggle()
	board.set_process(false)
