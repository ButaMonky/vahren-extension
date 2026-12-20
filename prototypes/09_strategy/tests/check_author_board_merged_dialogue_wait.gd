# Private unrun RED fixture. The real author Board, real Control signals; clocks driven explicitly.
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Preview := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const BOARD_MESSAGE := preload("res://scripts/strategy/cutscene_message.gd")
const MARK := 6.0 / 60.0
const RATE := 29.0
const BODY := "あいう<p>えお"
const PLAIN := "別の字幕"
const CHILD_MARK := "same_local_id_child"
const CHILD_TEXT := "かきくけこ<p>さ"
const CHILD_PLAIN := "かきくけこさ"
const ROOT_LINE := "text_1"

var _ok := 0
var _bad := 0

func _initialize() -> void:
	_run.call_deferred()

func _finish(board: Workbench) -> void:
	board.free()
	print("作者下見・先行する合流待ち　成功 %d、失敗 %d" % [_ok, _bad])
	quit(int(_bad != 0))

func _require(ok: bool, name: String) -> bool:
	if ok:
		_ok += 1
	else:
		_bad += 1
		print("NG: " + name)
	return ok

func _frame_text(board: Workbench, id: String) -> Dictionary:
	var texts: Array = board._canvas._pose.get("texts", [])
	for entry: Dictionary in texts:
		if entry.get("id") == id:
			return entry
	return {}

func _visible(board: Workbench, id: String) -> int:
	return int(_frame_text(board, id).get("visible_characters", -2))

func _plain_ok(board: Workbench) -> bool:
	var plain: Dictionary = _frame_text(board, "other_caption")
	var pose: Dictionary = plain.get("pose", {})
	return pose.get("text") == PLAIN and int(plain.get("visible_characters", -2)) == -1

func _same_id_child_in_own_time(board: Workbench, at: float) -> bool:
	var viewport := board._canvas._compositions.get(CHILD_MARK) as SubViewport
	if viewport == null or not viewport.is_inside_tree() or viewport.get_child_count() != 1:
		return false
	var child := viewport.get_child(0) as Preview
	if child == null or not child._inside_composition or not is_equal_approx(child.seconds, at):
		return false
	var found: Array = child._pose.get("texts", [])
	if found.size() != 1:
		return false
	var item: Dictionary = found[0]
	var pose: Dictionary = item.get("pose", {})
	var expect := int(floorf(at * RATE + 0.000001))
	return item.get("id") == ROOT_LINE and pose.get("text") == CHILD_PLAIN \
		and int(item.get("visible_characters", -2)) == expect

func _run() -> void:
	var board := Workbench.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 2.5, "tracks": [
		{"id": "other_caption", "kind": "text", "start": 0.0, "end": 2.5,
		"properties": {"text": PLAIN, "x": 960.0, "y": 500.0}},
		{"id": CHILD_MARK, "kind": "composition", "start": 0.0, "end": 2.0, "source_in": 0.0,
		"shot": {"duration": 2.0, "tracks": [{"id": ROOT_LINE, "kind": "text", "start": 0.0, "end": 2.0,
		"properties": {"text": CHILD_TEXT, "reveal_speed": RATE, "x": 960.0, "y": 300.0}}]}}]})
	await process_frame
	var short := board.find_child("StoryShortTextAdd", true, false) as BaseButton
	if not _require(short != null and not short.disabled, "再生位置からのテキスト追加ボタン"):
		_finish(board)
		return
	short.pressed.emit()
	await process_frame
	var made: Dictionary = board._current()
	var line_id: String = String(made.get("id", ""))
	if not _require(line_id == ROOT_LINE and made.get("kind") == "text"
			and is_equal_approx(float(made.get("start", -1.0)), 0.0)
			and is_equal_approx(float(made.get("end", -1.0)), 2.0), "新しいテキストが0–2秒の別帯になる"):
		_finish(board)
		return
	var body := board.find_child("TextBody", true, false) as TextEdit
	var speed := board.find_child("StoryPropertyValue_reveal_speed", true, false) as SpinBox
	var marker_add := board.find_child("TimelineMarkerAdd", true, false) as BaseButton
	var kind := board.find_child("TimelineMarkerKind", true, false) as OptionButton
	var seconds := board.find_child("TimelineMarkerPreviewWait", true, false) as SpinBox
	var skip := board.find_child("TimelineSkipWaits", true, false) as CheckBox
	if not _require(body != null and speed != null and marker_add != null and kind != null and seconds != null
			and skip != null and board._play != null and not skip.button_pressed, "実作者コントロールと待ちを飛ばさない初期状態"):
		_finish(board)
		return
	body.text = BODY
	body.text_changed.emit()
	await process_frame
	speed = board.find_child("StoryPropertyValue_reveal_speed", true, false) as SpinBox
	if not _require(speed != null, "本文反映後も実速度欄がある"):
		_finish(board)
		return
	speed.value = RATE
	board.seek(MARK)
	marker_add.pressed.emit()
	kind.select(1)
	kind.item_selected.emit(1)
	seconds.value = 1.5
	var line := {}
	for track: Dictionary in board.shot.tracks:
		if track.get("id") == line_id:
			line = track
			break
	if not _require(not line.is_empty() and line.get("properties", {}).get("text") == BODY
			and float(line.get("properties", {}).get("reveal_speed", 0.0)) == RATE, "本文と実速度を別帯に反映"):
		_finish(board)
		return
	var authored: Array = BOARD_MESSAGE.text_stops(line)
	var markers: Array = board.shot.get("markers", [])
	if not _require(authored.size() == 1 and markers.size() == 1
			and is_equal_approx(float(authored[0].time), 3.0 / RATE)
			and String(markers[0].get("kind", "")) == "stop"
			and is_equal_approx(float(markers[0].get("time", -1.0)), MARK)
			and is_equal_approx(float(markers[0].get("preview_wait", -1.0)), 1.5),
			"保存前モデルに手動待ち1件、本文由来は別の1件"):
		_finish(board)
		return
	var snapshot: Dictionary = board.shot.duplicate(true)
	board.seek(0.0)
	board._play.pressed.emit()
	board.set_process(false)
	board._process(0.09)
	_require(_visible(board, line_id) == 2 and _plain_ok(board), "待ち直前は2文字、別字幕は全文")
	if not _require(_same_id_child_in_own_time(board, 0.09), "同IDの埋込子は実描画木にあり、別本文の時刻で2文字"):
		_finish(board)
		return
	board._process(0.02)
	var reached: bool = board._preview_clock.waiting and is_equal_approx(board.time, MARK) and is_equal_approx(board._canvas.seconds, MARK)
	if not _require(reached and board._preview_stops.size() == 1 and board._play.text == "続ける",
			"手動と本文が1停止へ合流し、正規の続けるが出る"):
		_finish(board)
		return
	print("AUTHOR_WAIT_CAPTURE reach t=%.9f next=%d text=%d" % [board.time, board._preview_clock.next_stop, _visible(board, line_id)])
	_require(_visible(board, line_id) == 3 and _plain_ok(board), "待機到着時は合図の3文字を示す")
	_require(_same_id_child_in_own_time(board, MARK), "親のクリック待ちの表示を同ID子へ移さない")
	board._process(0.2)
	_require(board._preview_clock.waiting and is_equal_approx(board.time, MARK), "待機時間が経過しても時計位置は保持")
	board._play.pressed.emit()
	print("AUTHOR_WAIT_CAPTURE release t=%.9f next=%d text=%d" % [board.time, board._preview_clock.next_stop, _visible(board, line_id)])
	_require(not board._preview_clock.waiting and board._preview_clock.next_stop == 1
			and is_equal_approx(board.time, MARK), "続けるの既存ボタンで同じ位置から1回だけ解除")
	_require(_visible(board, line_id) == 3 and _plain_ok(board), "解除の同一時刻で文字が巻き戻らない")
	_require(_same_id_child_in_own_time(board, MARK), "親の解除直後も同ID子へ到着を移さない")
	board._process(0.001)
	_require(_visible(board, line_id) == 3 and _plain_ok(board), "自然到達前の1msでも文字が巻き戻らない")
	_require(_same_id_child_in_own_time(board, MARK + 0.001), "親の表示保持中も同ID子は自然な文字数")
	board._process(0.1)
	_require(_visible(board, line_id) == -1 and _plain_ok(board), "普通の進行では全文に追いつく")
	_require(_same_id_child_in_own_time(board, MARK + 0.101), "解除後は同ID子も自然に5文字へ進む")
	skip.button_pressed = true
	board.seek(0.0)
	board._process(MARK)
	_require(not board._preview_clock.waiting and _visible(board, line_id) == 2 and _plain_ok(board),
			"待ちを飛ばす通常プレビューに以前の表示が残らない")
	_require(board.shot == snapshot, "下見と解除は作品の帯・待ち・本文を変更しない")
	_finish(board)
