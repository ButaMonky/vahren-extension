# #1220：「選んだ帯へ」で、縦のスクロールの外にある選択中の帯の行を見せる。見えていれば動かさない。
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
	var tracks: Array = []
	for i in 26:
		tracks.append({"id": "c%02d" % i, "kind": "text", "start": 0.0, "end": 5.0, "properties": {"text": "字幕%d" % i}})
	tracks[25].properties.text = "字幕3"  # 同じ文字の帯もIDで見分ける
	board.edit_shot({"duration": 5.0, "tracks": tracks})
	await process_frame
	await process_frame
	var button := board.find_child("StoryRevealSelected", true, false) as Button
	var scroll: ScrollContainer = board._timeline_scroll
	board.selected = -1
	board._sync_split_button()
	check(button != null and button.disabled, "選択なしでは押せない")
	var last := -1
	for i in board.shot.tracks.size():
		if board.shot.tracks[i].id == "c25": last = i
	board.select_track(last)
	scroll.scroll_vertical = 0
	await process_frame
	board.seek(2.0)
	var zoom: float = board._timeline._zoom
	var history: int = board.get_edit_history().labels.size()
	check(not button.disabled, "選ぶと押せる")
	button.pressed.emit()
	await process_frame
	var row := -1
	for i in board._timeline.rows.size():
		if int(board._timeline.rows.at(i).track) == last and String(board._timeline.rows.at(i).prop).is_empty(): row = i
	var top: float = board._timeline.HEADER + row * board._timeline.ROW
	var v := float(scroll.scroll_vertical)
	check(top >= v and top + board._timeline.ROW <= v + scroll.size.y, "選んだ帯（c25）の行が見える（スクロール %d）" % scroll.scroll_vertical)
	check(board._current().id == "c25" and is_equal_approx(board.time, 2.0) and is_equal_approx(board._timeline._zoom, zoom), "選択・再生位置・拡大率は変えない")
	check(board.get_edit_history().labels.size() == history, "履歴も変えない")
	var kept := scroll.scroll_vertical
	button.pressed.emit()
	await process_frame
	check(scroll.scroll_vertical == kept, "見えていれば余計に動かさない")
	board.free()
	print("選んだ帯の行を見せる　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
