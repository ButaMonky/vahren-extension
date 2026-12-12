# #1259：［＋テキスト］で足した帯が縦の表示範囲の外なら、その行が見える所まで縦だけ動かす。
# 見えていれば動かさない。再生位置・横の拡大率・履歴の回数・ほかの帯の並びは変えない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


# 帯の行が縦の表示範囲に入っているか。
func row_visible(board: Variant, index: int) -> bool:
	var scroll: ScrollContainer = board._timeline_scroll
	var row := -1
	for i in board._timeline.rows.size():
		if int(board._timeline.rows[i].track) == index and String(board._timeline.rows[i].prop).is_empty():
			row = i
	if row < 0:
		return false
	var top: float = board._timeline.HEADER + row * board._timeline.ROW
	var v := float(scroll.scroll_vertical)
	return top >= v and top + board._timeline.ROW <= v + scroll.size.y


func shot_with(count: int) -> Dictionary:
	var tracks: Array = []
	for i in count:
		tracks.append({"id": "c%02d" % i, "kind": "text", "start": 0.0, "end": 5.0, "properties": {"text": "字幕%d" % i}})
	return {"duration": 5.0, "tracks": tracks}


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var button := board.find_child("StoryShortTextAdd", true, false) as Button
	var scroll: ScrollContainer = board._timeline_scroll
	# 1) 38本の帯。上端を見ている状態で、1秒から足すと最下段の外に置かれる
	board.edit_shot(shot_with(38))
	await process_frame
	await process_frame
	scroll.scroll_vertical = 0
	board.seek(1.0)
	await process_frame
	var zoom: float = board._timeline._zoom
	var view_start: float = board._timeline._view_start
	var history: int = board.get_edit_history().labels.size()
	var ids: Array = board.shot.tracks.map(func(t: Dictionary) -> String: return t.id)
	check(button != null, "［＋テキスト］のボタンがある")
	button.pressed.emit()
	await process_frame
	await process_frame
	var added: int = board.selected
	check(added >= 0 and board.shot.tracks.size() == 39 and not ids.has(board.shot.tracks[added].id), "足した帯が選ばれる")
	check(scroll.scroll_vertical > 0 and row_visible(board, added), "足した帯の行が見える（スクロール %d）" % scroll.scroll_vertical)
	check(is_equal_approx(board.time, 1.0) and is_equal_approx(board._timeline._zoom, zoom) and is_equal_approx(board._timeline._view_start, view_start),
		"再生位置・横の拡大率・横の位置は変えない")
	check(board.get_edit_history().labels.size() == history + 1, "履歴は追加の1回だけ増える")
	var others: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return ids.has(t.id)).map(func(t: Dictionary) -> String: return t.id)
	check(others == ids, "ほかの帯の並びは変えない")
	# 2) 帯が少なく、足した帯の行がもう見えているときは、縦の位置を動かさない
	board.edit_shot(shot_with(3))
	await process_frame
	await process_frame
	scroll.scroll_vertical = 0
	await process_frame
	button.pressed.emit()
	await process_frame
	await process_frame
	check(scroll.scroll_vertical == 0 and row_visible(board, board.selected), "見えていれば縦の位置を動かさない")
	board.free()
	print("［＋テキスト］で足した帯の行を見せる　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
