# #1193：クリック待ちを、別のクリック待ちと同じ時刻へ動かせないとき、時刻の欄の近くとタイムラインの近くに
# 「2.000秒には『一つ目』のクリック待ちがあります」と理由を出す（ホバーなしで読める）。待ちは上書き・削除しない。
# 次の有効な操作で古い理由は消え、別の時刻へは動かせる。普通の目印は今までどおり待ちと同じ時刻に置ける。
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
	board.edit_shot({"duration": 10.0, "markers": [
		{"name": "一つ目", "time": 2.0, "kind": "stop"},
		{"name": "二つ目", "time": 4.0, "kind": "stop"},
		{"name": "通過", "time": 6.0}],
		"tracks": [{"id": "letter", "kind": "text", "source": "", "start": 1.0, "end": 8.0, "properties": {"text": "合図"}}]})
	await process_frame
	await process_frame
	var notice := board.find_child("TimelineMarkerNotice", true, false) as Label
	check(notice != null and not notice.visible, "目印の欄に理由の表示場所があり、最初は隠れている")
	if notice == null:
		notice = Label.new()  # 表示場所がない（直す前）ときも、残りの確認を続けるための代わり
		notice.hide()
		board.add_child(notice)
	var seconds := board.find_child("TimelineMarkerSeconds", true, false) as SpinBox
	var status: Label = board._track_status
	var saved: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	# 時刻の欄で二つ目を2秒へ。
	board._select_marker(1)
	seconds.value = 2.0
	check(is_equal_approx(float(board.shot.markers[1].time), 4.0) and is_equal_approx(float(board.shot.markers[0].time), 2.0),
		"二つ目は4秒のまま、一つ目も2秒のまま")
	check(is_equal_approx(seconds.value, 4.0), "時刻の欄は元の4秒に戻る")
	check(board.get_edit_history().labels.size() == history, "履歴は増えない")
	var reason := "2.000秒には『一つ目』のクリック待ちがあります"
	check(notice != null and notice.visible and notice.text.contains(reason), "時刻の欄の近くに理由：%s" % (notice.text if notice != null else ""))
	check(status.visible and status.text.contains(reason), "タイムラインの近くにも理由：%s" % status.text)
	# 次の有効な操作で理由は消え、3秒へは動かせる。
	seconds.value = 3.0
	check(is_equal_approx(float(board.shot.markers[1].time), 3.0), "3秒へは動かせる")
	check(notice != null and not notice.visible and not status.visible, "有効な移動で古い理由は消える")
	check(board.get_edit_history().labels.size() == history + 1, "有効な移動は履歴に1件")
	# タイムラインでのドラッグ（離したときに同じ移動の処理を通る）。
	var timeline: Control = board._timeline
	var y: float = (timeline.MARKER_TOP + timeline.HEADER) * 0.5
	button(timeline, Vector2(timeline.pixel(3.0), y), true)
	check(timeline.marker_drag == 1, "二つ目をつかんだ")
	var target := Vector2(timeline.pixel(2.0), y)
	move(timeline, target)
	var dropped: float = timeline._marker_drag_time(target.x)
	button(timeline, target, false)
	if dropped == 2.0:
		check(is_equal_approx(float(board.shot.markers[1].time), 3.0), "ドラッグでも2秒へは動かない")
		check(status.visible and status.text.contains(reason), "ドラッグで拒否された理由がタイムラインの近くに出る：%s" % status.text)
	else:
		# 画面の幅の都合で2秒ちょうどに落ちない場合は、離したときの処理を直接通す。
		board._move_marker(1, 2.0, board._edit_view())
		check(is_equal_approx(float(board.shot.markers[1].time), 3.0), "ドラッグを離した処理でも2秒へは動かない")
		check(status.visible and status.text.contains(reason), "ドラッグで拒否された理由がタイムラインの近くに出る：%s" % status.text)
	check(board.get_edit_history().labels.size() == history + 1, "拒否されたドラッグは履歴を増やさない")
	# 普通の目印は待ちと同じ時刻に置ける（今までどおり）。種類を待ちに変えるときは理由を出して止める。
	board._select_marker(2)
	seconds.value = 2.0
	check(is_equal_approx(float(board.shot.markers[2].time), 2.0) and not notice.visible, "普通の目印は待ちと同じ2秒に置ける")
	board._change_marker_kind(1)
	check(board.shot.markers[2].get("kind", "label") != "stop", "同じ時刻の目印を待ちに変えることはできない")
	check(notice.visible and notice.text.contains(reason), "種類の変更を止めた理由も欄の近くに出る：%s" % notice.text)
	# Undo で元の位置に戻り、待ちは消えていない。
	check(board.undo_edit() and board.undo_edit(), "2回の移動を取り消せる")
	check(board.shot == saved, "取り消すと最初の作品と同じ（待ちは上書き・削除されていない）")
	# 保存して開き直しても、待ちは2つのまま。
	var reopened := Board.new()
	root.add_child(reopened)
	reopened.edit_shot(JSON.parse_string(JSON.stringify(board.shot)))
	await process_frame
	var stops := 0
	for marker: Dictionary in reopened.shot.markers:
		if marker.get("kind") == "stop":
			stops += 1
	check(stops == 2, "開き直してもクリック待ちは2つ")
	reopened.free()
	board.free()
	print("クリック待ちを置けない理由を出す　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func button(timeline: Control, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	timeline._gui_input(event)

func move(timeline: Control, to: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(motion)

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
