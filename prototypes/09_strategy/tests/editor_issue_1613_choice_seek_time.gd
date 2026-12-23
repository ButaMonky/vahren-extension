extends "res://tests/editor_issue_1646_preview_context.gd"

# #1613：選択画面を通ったあとの経過時間が、通し再生と途中下見で同じになる。

const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const ChoicePlay := preload("res://scripts/strategy/cutscene_choice_play.gd")


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var band := {"id": "c1", "kind": "choice", "start": 1.0, "end": 2.0, "properties": {"preview_wait": 0.25}, "keys": {},
		"items": [Choice.default_item(0, 2, "a", "A"), Choice.default_item(1, 2, "b", "B")]}
	board.edit_shot({"duration": 6.0, "tracks": [band]})
	await _settle()
	var hold := ChoicePlay.selected_seconds(board.shot.tracks[0], 0)
	board.seek(0.0)
	board._toggle()
	board.set_process(false)
	for i in 300:
		if board.time >= 3.0:
			break
		board._process(0.05)
	var played_t: float = board.time
	var played_e: float = board._preview_clock.e
	board.pause()
	board.seek(played_t)
	_check(hold > 0.0, "選んだ見た目の時間がある %f" % hold)
	_check(absf(board._preview_clock.e - played_e) < 0.11, "通し %f と途中下見 %f の経過時間" % [played_e, board._preview_clock.e])
	_check(absf(board._preview_clock.e - (played_t + 0.25 + hold)) < 0.001, "待ちと決定表示を足した時間")
	board.free()
	print("選択の経過時間 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
