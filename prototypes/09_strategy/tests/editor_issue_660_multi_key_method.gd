extends "res://tests/editor_issue_1646_preview_context.gd"

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")

# #660：複数キーを選んで移動方法を変えると全部に入り、使えないキーは飛ばし、Undo 一回で戻る。


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	board.edit_shot({"duration": 8.0, "tracks": [{"id": "t1", "kind": "text", "text": "あ", "start": 0.0, "end": 8.0,
		"keys": {"x": [[0.0, 0.0, "linear"], [2.0, 100.0, "linear"], [4.0, 200.0, "in"], [6.0, 300.0, "linear"]]}}]})
	await _settle()
	_check(board.shot.tracks.size() == 1, "帯がある")
	var original := board.shot.duplicate(true)
	board._key_selection.clear()
	board._key_selection[["t1", "x", 2.0]] = true
	board._key_selection[["t1", "x", 6.0]] = true
	board._select_key_ref(["t1", "x", 0.0], true)
	await _settle()
	var picker := board.find_child("StoryMotionMethod", true, false) as OptionButton
	_check(picker != null, "移動方法の欄")
	if picker != null:
		var step := Motion.METHODS.find("step")
		picker.select(step)
		picker.item_selected.emit(step)
		await _settle()
		var lane: Array = board.shot.tracks[0].keys.x
		_check(lane[0][2] == "step" and lane[1][2] == "step", "選んだキーに適用")
		_check(lane[2][2] == "in", "選んでいないキーは不変")
		_check(lane[3][2] == "linear", "最後のキーは飛ばす")
		_check(board._key_selection.size() == 3, "選択は残る")
		board.undo_edit()
		await _settle()
		_check(board.shot == original, "Undo 一回で戻る")
	# 1件だけ選んで欄を作り、その後の範囲選択でも写る。範囲から外れれば写らない。
	board._select_key_ref(["t1", "x", 0.0], false)
	await _settle()
	board._select_key_range(0.0, 4.0, false)
	await _settle()
	var note := board.find_child("StoryMotionMultiNote", true, false) as Label
	_check(note != null and note.visible and note.text.contains("3 件"), "範囲選択で件数を更新")
	picker = board.find_child("StoryMotionMethod", true, false) as OptionButton
	var fixed := Motion.METHODS.find("step")
	picker.item_selected.emit(fixed)
	await _settle()
	var after: Array = board.shot.tracks[0].keys.x
	_check(after[1][2] == "step" and after[2][2] == "step", "範囲選択でも適用")
	board.undo_edit()
	await _settle()
	board._select_key_ref(["t1", "x", 0.0], false)
	await _settle()
	board._select_key_range(2.0, 4.0, false)
	await _settle()
	picker = board.find_child("StoryMotionMethod", true, false) as OptionButton
	picker.item_selected.emit(fixed)
	await _settle()
	after = board.shot.tracks[0].keys.x
	_check(after[1][2] == "linear" and after[2][2] == "in", "選択から外れたキーの欄は、ほかに写さない")
	board.free()
	print("複数キーの移動方法 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
