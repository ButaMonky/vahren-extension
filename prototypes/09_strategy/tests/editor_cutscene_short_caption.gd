# #1213：再生位置から短い字幕の帯を足す。最後を越える分は短くし、最後ちょうどでは理由を出す。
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
	board.edit_shot({"duration": 20.0, "tracks": [{"id": "bg", "kind": "background", "start": 0.0, "end": 20.0, "source": "res://data/strategy/art/watergate-night.png"}]})
	await process_frame
	var add := board.find_child("StoryShortCaptionAdd", true, false) as Button
	check(add != null, "「＋ ここから字幕」がある")
	board.seek(17.0)
	add.pressed.emit()
	var t: Dictionary = board._current()
	check(t.kind == "caption" and is_equal_approx(float(t.start), 17.0) and is_equal_approx(float(t.end), 19.0), "17秒から2秒の字幕")
	check(is_equal_approx(board.time, 17.0), "再生位置は動かさない")
	check(board.shot.tracks.size() == 2 and is_equal_approx(float(board.shot.tracks[0].end), 20.0), "ほかの帯は変えない")
	check(board.undo_edit() and board.shot.tracks.size() == 1, "取り消し1回で消える")
	check(board.redo_edit() and board.shot.tracks.size() == 2, "やり直し1回で戻る")
	board.seek(19.0)
	add.pressed.emit()
	t = board._current()
	check(is_equal_approx(float(t.start), 19.0) and is_equal_approx(float(t.end), 20.0), "19秒なら最後の20秒まで")
	board.seek(20.0)
	var count: int = board.shot.tracks.size()
	add.pressed.emit()
	check(board.shot.tracks.size() == count and board._track_status.visible, "最後ちょうどでは理由を出して作らない")
	board.free()
	print("再生位置から短い字幕を足す　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
