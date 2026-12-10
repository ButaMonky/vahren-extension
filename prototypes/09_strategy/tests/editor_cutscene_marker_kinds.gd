# #1203：目印の一覧で、止まるクリック待ちと通過する目印を文字で見分ける。同じ時刻・同じ名前でも取り違えない。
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
	board.edit_shot({"duration": 5.0, "markers": [
		{"id": "m1", "time": 1.0, "name": "扉"},
		{"id": "m2", "time": 1.0, "name": "扉", "kind": "stop"}],
		"tracks": [{"id": "c", "kind": "caption", "start": 0.0, "end": 5.0, "properties": {"text": "字幕"}}]})
	await process_frame
	var list := board.find_child("TimelineMarkerList", true, false) as OptionButton
	board._refresh_markers()
	check(list.item_count == 2, "2つの目印が並ぶ")
	var texts := [list.get_item_text(0), list.get_item_text(1)]
	check(texts[0] != texts[1], "同じ時刻・同じ名前でも文字がちがう：%s" % str(texts))
	var stop_row := -1
	var pass_row := -1
	for i in 2:
		if list.get_item_text(i).contains("止まる"): stop_row = i
		if list.get_item_text(i).contains("通過"): pass_row = i
	check(stop_row >= 0 and pass_row >= 0, "「止まる・クリック待ち」と「通過」を文字で出す")
	check(board._markers()[list.get_item_metadata(stop_row)].get("kind") == "stop" and not board._markers()[list.get_item_metadata(pass_row)].has("kind"),
		"文字と中身が合っている（選んだ項目を取り違えない）")
	check(board.shot.markers.size() == 2 and board.shot.markers[0].name == "扉", "保存の形と名前は変えない")
	board.free()
	print("目印の種類の見分け　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
