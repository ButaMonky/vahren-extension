extends "res://tests/editor_issue_1645_align_bands.gd"

# #1219 切り取りして詰めるとき、クリック待ち・目印・場面の長さも一緒に移ることを確かめる。
const RangeCut := preload("res://scripts/strategy/cutscene_range_cut.gd")
const RIPPLE := "選択範囲を切り取りして詰める"


func _scene(markers: Array) -> Dictionary:
	return {"duration":12.0,"layer_order":"free","markers":markers,"tracks":[
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":2.0,"properties":{"text":"a"}},
		{"id":"b","kind":"text","layer":1,"start":5.0,"end":8.0,"properties":{"text":"b"},"keys":{"x":[[2.5,10.0]]}}]}


# 2〜5秒を選んで詰める。
func _cut(board: Control, shot: Dictionary, first := 120, last := 299) -> void:
	board.edit_shot(shot.duplicate(true))
	var selection: RefCounted = board._timeline.frame_range
	selection.anchor = first
	selection.current = last
	RangeCut.apply(board, RIPPLE)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var markers := [{"name":"前","time":1.0},{"name":"次へ","time":7.0,"kind":"stop","preview_wait":2.0},
		{"name":"末尾","time":12.0},{"name":"外のメモ","time":20.0,"kind":"memo"}]
	var shot := _scene(markers)
	_cut(board, shot)
	var times: Array = board.shot.markers.map(func(m: Dictionary): return m.time)
	_check(times == [1.0,4.0,9.0,17.0], "目印とクリック待ちを移す %s" % [times])
	_check(board.shot.markers[1].kind == "stop" and board.shot.markers[1].preview_wait == 2.0, "待ちの種類を保つ")
	_check(board.shot.duration == 9.0, "場面の長さ %s" % board.shot.duration)
	_check(board.shot.tracks[1].start == 2.0 and board.shot.tracks[1].keys.x[0][0] == 2.5, "帯とキー")
	_check(board.Cuts.validate(board.shot).is_empty(), "保存できる内容")
	_check(board.undo_edit() and board.shot == shot, "取消1回で全部戻る")
	_check(board.redo_edit() and board.shot.duration == 9.0 and board.shot.markers[1].time == 4.0, "やり直し")

	# 後ろに帯がない空白でも、目印と長さは詰める。
	_cut(board, shot, 540, 599)
	_check(board.shot.duration == 11.0 and board.shot.markers[2].time == 11.0 and board.shot.tracks == shot.tracks, "帯が動かない範囲")
	_check(board.undo_edit() and board.shot == shot, "帯が動かない範囲の取消")
	# 末尾まで切る。
	_cut(board, _scene([]), 480, 719)
	_check(board.shot.duration == 8.0, "末尾を切る")

	for blocked: Dictionary in [{"name":"中","time":3.0,"kind":"stop"}, {"name":"始点","time":2.0},
			{"name":"固定","time":7.0,"locked":true}]:
		var held := _scene([blocked])
		_cut(board, held)
		_check(board.shot == held and not board.can_undo_edit(), "%sは何も変えない" % blocked.name)
		_check(board._track_status.visible and blocked.name in board._track_status.text, "理由 %s" % board._track_status.text)
	var before_lock := _scene([{"name":"固定","time":1.0,"locked":true}])
	_cut(board, before_lock)
	_check(board.shot.duration == 9.0, "手前のロックは妨げない")

	var locked := _scene([{"name":"次へ","time":7.0,"kind":"stop"}])
	locked.tracks.append({"id":"c","kind":"text","layer":2,"start":0.0,"end":11.0,"locked":true,"properties":{"text":"c"}})
	_cut(board, locked)
	_check(board.shot.duration == 11.0 and board.shot.markers[0].time == 4.0 and board.shot.tracks[-1] == locked.tracks[2], "ロック段は残して長さを保つ")
	_check(board._track_status.text == RangeCut.LOCKED_LAYER + RangeCut.LOCKED_LAYER_LENGTH, "ロックの理由 %s" % board._track_status.text)
	_check(board.undo_edit() and board.shot == locked, "ロックありの取消")
	var bare := _scene([])
	bare.erase("markers")
	_cut(board, bare)
	_check(not board.shot.has("markers") and board.shot.duration == 9.0, "目印の項目を増やさない")
	# 場面の終端の目印は、小数の誤差があっても拒否しない。
	for length: float in [10.0, 12.0]:
		var edge := _scene([{"name":"終端","time":length,"kind":"stop"}])
		edge.duration = length
		_cut(board, edge, 0, 105)
		_check(board.shot.duration < length and board.shot.markers[0].time <= board.shot.duration, "終端の待ち %s" % length)
		var reopened: Dictionary = JSON.parse_string(JSON.stringify(board.shot))
		_check(board.Cuts.validate(reopened).is_empty(), "保存して読み直せる %s" % length)
	board.free()
	print("切り取りして詰める(#1219) 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
