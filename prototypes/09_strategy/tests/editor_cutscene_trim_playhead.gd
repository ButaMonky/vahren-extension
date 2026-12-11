# #1221：選んだ字幕の帯を、再生位置で［開始をここに］／［終了をここに］で一度に切り詰める。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func shot() -> Dictionary:
	return {"duration": 10.0, "stops": [{"time": 4.25}], "tracks": [
		{"id": "line", "kind": "text", "start": 1.0, "end": 8.0, "properties": {"text": "長い字幕"},
			"keys": {"x": [[0.0, 100.0], [7.0, 800.0]]}},
		{"id": "bg", "kind": "background", "start": 0.0, "end": 10.0, "source": "res://data/strategy/art/watergate-night.png"}]}

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(shot())
	await process_frame
	var start_button := board.find_child("StoryTrimStart", true, false) as Button
	var end_button := board.find_child("StoryTrimEnd", true, false) as Button
	var li := idx(board, "line")
	var bi := idx(board, "bg")
	board.select_track(li)
	board.seek(4.25)
	await process_frame
	check(not end_button.disabled and not start_button.disabled, "帯の内側なら押せる")
	end_button.pressed.emit()
	var t: Dictionary = board.shot.tracks[idx(board, "line")]
	check(t.id == "line" and is_equal_approx(float(t.start), 1.0) and is_equal_approx(float(t.end), 4.25), "終了をここに：1〜4.25秒、IDはそのまま")
	check(board.shot.tracks.size() == 2 and is_equal_approx(float(board.shot.duration), 10.0) and board.shot.stops.size() == 1, "他の帯・待ち・尺は変えない")
	check(is_equal_approx(board.time, 4.25), "再生位置はそのまま")
	check(board.undo_edit() and is_equal_approx(float(board.shot.tracks[idx(board, "line")].end), 8.0), "取り消し1回で戻る")
	board.select_track(idx(board, "line"))
	board.seek(3.0)
	await process_frame
	start_button.pressed.emit()
	t = board.shot.tracks[idx(board, "line")]
	check(t.id == "line" and is_equal_approx(float(t.start), 3.0) and is_equal_approx(float(t.end), 8.0) and not t.has("split_group"), "開始をここに：3〜8秒、IDはそのまま")
	check(board.undo_edit() and is_equal_approx(float(board.shot.tracks[idx(board, "line")].start), 1.0), "これも取り消し1回で戻る")
	board.seek(0.5)
	board.select_track(idx(board, "line"))
	await process_frame
	check(end_button.disabled and end_button.tooltip_text.contains("帯の中"), "帯の外では理由を出して押せない")
	board.select_track(idx(board, "bg"))
	board.seek(5.0)
	await process_frame
	check(end_button.disabled and end_button.tooltip_text.contains("テキスト"), "テキスト以外の帯は今は対象外と示す")
	board.free()
	print("再生位置で帯を切り詰める　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func idx(board, id: String) -> int:
	for i in board.shot.tracks.size():
		if board.shot.tracks[i].id == id: return i
	return -1

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
