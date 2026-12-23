# #1176：主下見の「クリックまで待つ」。オンはクリックまで止まり、オフは今までどおり秒数で進む。作品は変えない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const STOP := 2.0
const WAIT := 0.5

var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var fixture := {"duration": 8.0, "markers": [{"name": "待ち", "time": STOP, "kind": "stop", "preview_wait": WAIT}],
		"tracks": [{"id": "letter", "kind": "text", "start": 0.0, "end": 8.0, "properties": {"text": "水門の合図"}}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(fixture)
	await process_frame
	await process_frame
	var saved: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history().duplicate(true)
	var manual := board.find_child("TimelineManualPreviewWait", true, false) as CheckBox
	var skip := board.find_child("TimelineSkipWaits", true, false) as CheckBox
	var popup := board.find_child("StoryMarkerOptionsPopup", true, false) as PopupPanel
	if not check(manual != null and skip != null and popup != null, "切り替えが目印の設定にある"):
		_finish()
		return
	popup.popup()
	check(not manual.disabled and not manual.button_pressed, "初めはオフで、選べる")
	popup.hide()
	_arrive(board)
	check(board._preview_clock.waiting, "オフ：クリック待ちに入る")
	board._process(WAIT + 0.1)
	check(not board._preview_clock.waiting, "オフ：設定の秒数で進む")
	manual.button_pressed = true
	_arrive(board)
	board._process(WAIT * 10.0)
	check(board._preview_clock.waiting and is_equal_approx(board.time, STOP), "オン：秒数を過ぎても止まる")
	check(board._play.text == "続ける" and board._play.tooltip_text.contains("クリックするまで"), "オン：続けるの表示と説明")
	board._play.pressed.emit()
	board.set_process(false)
	board._process(0.25)
	check(not board._preview_clock.waiting and is_equal_approx(board.time, STOP + 0.25), "オン：クリックで進む")
	skip.button_pressed = true
	popup.popup()
	check(manual.disabled, "待ちを飛ばす間は選べない")
	popup.hide()
	_arrive(board)
	check(not board._preview_clock.waiting and board.time > STOP, "待ちを飛ばす設定が優先される")
	skip.button_pressed = false
	manual.button_pressed = false
	_arrive(board)
	board._process(WAIT + 0.1)
	check(not board._preview_clock.waiting, "オフに戻すと秒数で進む")
	check(board.shot == saved and board.get_edit_history() == history, "作品と編集履歴は変わらない")
	board._set_playing(false)
	board.queue_free()
	await process_frame
	_finish()


# 1秒から再生して2秒の目印を越えるところまで手で進める。
func _arrive(board: Board) -> void:
	board._set_playing(false)
	board.seek(1.0)
	board._set_playing(true)
	board.set_process(false)
	board._process(1.25)


func _finish() -> void:
	print("主下見のクリック待ち　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
