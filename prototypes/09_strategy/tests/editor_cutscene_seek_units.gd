# #1252：再生位置の入力で、途中の「秒」や全角空白を消して数字をつなげない。
# 「1秒2」「1　2」は別の秒（12秒）へ移らず、欄に残して理由を出す。「1.2秒」「1:02」「62f」は従来どおり移る。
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
	board.edit_shot({"duration": 40.0, "tracks": [{"id": "a", "kind": "text", "start": 0.0, "end": 40.0, "properties": {"text": "字幕"}}]})
	await process_frame
	var field := board.find_child("StorySeekField", true, false) as LineEdit
	check(field != null, "再生の操作欄に移動の入力欄がある")
	var before: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	board.seek(3.0)
	# 数字の途中に単位や空白がある形は、つなげて読まない。
	for bad: String in ["1秒2", "1　2", "1 2", "1秒2コマ", "1　2秒", "1f2", "1:0　2"]:
		board.seek(3.0)
		board._show_track_status("")
		field.text = bad
		field.text_submitted.emit(field.text)
		check(is_equal_approx(board.time, 3.0) and field.text == bad and board._track_status.visible,
			"「%s」は動かさず、欄に残して理由を出す（いま %.3f 秒）" % [bad, board.time])
	field.text = "1秒2"
	field.text_submitted.emit(field.text)
	check(board._track_status.visible and String(board._track_status.text).contains("途中"),
		"理由に、数字の途中の単位・空白を読めないことを書く：%s" % board._track_status.text)
	# 正しい形は従来どおり。
	var good := [["1.2秒", 1.2], ["1:02", 1.0 + 2.0 / 60.0], ["62f", 62.0 / 60.0], ["62コマ", 62.0 / 60.0],
		["12", 12.0], ["　12.5秒　", 12.5], [" 7 秒", 7.0]]
	for pair: Array in good:
		field.text = String(pair[0])
		field.text_submitted.emit(field.text)
		check(is_equal_approx(board.time, float(pair[1])) and field.text.is_empty() and not board._track_status.visible,
			"「%s」で %.3f 秒へ移る（いま %.3f 秒）" % [pair[0], pair[1], board.time])
	check(board.shot == before and board.get_edit_history().labels.size() == history, "作品と履歴は変わらない")
	board.free()
	print("演出の再生位置の入力で数字をつなげない　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
