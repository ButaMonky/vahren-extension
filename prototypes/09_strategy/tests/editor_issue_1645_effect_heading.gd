# 一覧と見出しが同じ非表示・消音を参照し、もう一度押すと元に戻る。
extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for entry in [["音量調整", false], ["音量調整", true], ["色調補正", false], ["色調補正", true], ["audio", false], ["text", false]]:
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board._add_at_layer(entry[0], 1, 0.0, entry[1])
		await _settle()
		var initial := board.shot.duplicate(true)
		var label := "消音" if entry[0] in ["音量調整", "audio"] else "非表示"
		for step in 2:
			board._inspector._toggle_visibility()
			await _settle()
			var shown := step == 1
			_check(board._inspector.enabled.button_pressed == shown, "見出しのチェック " + str(entry))
			_check(board._preview_state(board._current()) == ("" if shown else label), "一覧と帯 " + str(entry))
			_check(board.shot == initial, "作品データの維持 " + str(entry))
		if entry[0] == "audio":
			board._set_track_preview_solo(true)
			for step in 2:
				board._inspector._toggle_visibility()
				await _settle()
				_check(board._inspector.enabled.button_pressed == (step == 1), "単独中の消音切替")
			board._set_track_preview_solo(false)
			_check(board._preview_state(board._current()).is_empty(), "単独解除後に消音が残らない")
	board.free()
	print("音声見出し 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))
