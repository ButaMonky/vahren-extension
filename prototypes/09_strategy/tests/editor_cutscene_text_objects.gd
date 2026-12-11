# 演出エディターのテキスト・窓：追加・編集・元に戻す・保存して開き直す（段階①）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": []})
	await process_frame
	# 1) テキストを足して、本文・話し手を右のパネルで編集する
	board.add_track("text")
	await process_frame
	var text_track: Dictionary = board.shot.tracks.back()
	check(text_track.kind == "text" and Cuts.validate(board.shot).is_empty(), "テキストの物を足せる：%s" % Cuts.validate(board.shot))
	var body := board._fields.find_child("TextBody", true, false) as TextEdit
	check(body != null, "右のパネルに本文の欄がある")
	if body != null:
		body.text = "おはよう。いい天気だね。"
		body.text_changed.emit()
	await process_frame
	check(text_track.properties.get("text", "") == "おはよう。いい天気だね。", "本文を編集できる")
	var speaker := board._fields.find_child("TextSpeaker", true, false) as LineEdit
	if speaker != null:
		speaker.text = "アリス"
		speaker.text_changed.emit("アリス")
	await process_frame
	check(text_track.get("speaker", "") == "アリス", "話し手を編集できる")
	# 2) 元に戻す
	board.undo_edit()
	await process_frame
	check(board.shot.tracks.back().get("speaker", "") == "", "話し手の編集を元に戻せる")
	board.redo_edit()
	await process_frame
	# 3) 窓を別の物として足す
	board.add_track("message_window")
	await process_frame
	var kinds: Array = board.shot.tracks.map(func(t: Dictionary) -> String: return t.kind)
	check("message_window" in kinds and Cuts.validate(board.shot).is_empty(), "窓を別の物として足せる：%s" % str(kinds))
	# 4) 保存して開き直す
	var loaded: Variant = JSON.parse_string(JSON.stringify(board.shot))
	board.edit_shot(loaded)
	await process_frame
	var again: Array = board.shot.tracks.map(func(t: Dictionary) -> String: return t.kind)
	check(Cuts.validate(board.shot).is_empty() and again == kinds, "保存して開き直しても、テキストと窓が残る")
	var reopened: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "text")
	check(reopened.size() == 1 and reopened[0].properties.get("text", "") == "おはよう。いい天気だね。", "本文が残る")
	print("演出のテキスト・窓の編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
