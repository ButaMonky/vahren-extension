extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
	var board := Workbench.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 4.0, "tracks": [
		{"id": "caption", "kind": "caption", "start": 0.0, "end": 4.0,
			"properties": {"text": "夜の合図を待つ"}}],
		"markers": [{"time": 2.6, "name": "灯りの演出"}]}
	board.edit_shot(shot)
	board.seek(1.1)
	var add: Button = board.find_child("TimelineMarkerAdd", true, false)
	add.pressed.emit()
	var name_field: LineEdit = board.find_child("TimelineMarkerName", true, false)
	name_field.text_submitted.emit("続きの合図")
	var kinds: OptionButton = board.find_child("TimelineMarkerKind", true, false)
	kinds.select(1)
	kinds.item_selected.emit(1)
	var wait: SpinBox = board.find_child("TimelineMarkerPreviewWait", true, false)
	wait.value = 1.5
	_check(shot.markers[1].kind == "stop" and shot.markers[1].preview_wait == 1.5, "編集画面からクリック待ちと秒数を設定")
	_check(board.undo_edit() and not board.shot.markers[1].has("preview_wait"), "待ち秒数を元に戻す")
	_check(board.redo_edit() and board.shot.markers[1].preview_wait == 1.5, "待ち秒数をやり直す")

	var path := "user://stop-markers-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = [{"id": "stop_test", "name": "灯りの試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "灯り", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}]
	if _check(doc.save(path) == OK and doc.open(path) == OK, "作品を保存し開き直す"):
		board.edit_shot(doc.data.events[0].nodes[0].shot)
		_check(board.shot.markers[1].preview_wait == 1.5, "待ちの設定を再読込")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	board.seek(0.0)
	board._toggle()
	board.set_process(false)
	board._process(1.25)
	_check(is_equal_approx(board.time, 1.1) and board._preview_clock.waiting and "続ける" in board._play.text,
		"下見を進めると待ちの位置で止まる")
	board._process(1.4)
	_check(not board._preview_clock.waiting and is_equal_approx(board.time, 1.1), "指定秒数が経つと待ちを解く")
	board._process(0.25)
	_check(board.time > 1.1, "待ちが終わると再生位置が進む")
	board.seek(0.8)
	board._process(0.4)
	_check(board._preview_clock.waiting, "巻き戻すと次の待ちを通り直す")
	board._toggle()
	_check(not board._preview_clock.waiting and board._playing, "続けるボタンの操作で待ちを解く")

	var skip: CheckBox = board.find_child("TimelineSkipWaits", true, false)
	skip.button_pressed = true
	board.seek(0.0)
	board._process(2.0)
	_check(board.time == 2.0 and not board._preview_clock.waiting, "クリック待ちを飛ばして再生できる")
	board.pause()
	board.seek(1.1)
	var capture := OS.get_environment("VAHREN_STOP_MARKERS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		skip.button_pressed = false
		board.seek(0.8)
		board._toggle()
		board.set_process(false)
		board._process(0.31)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "目印の種類の違いを画面に記録する")
	board.free()
	print("演出のクリック待ち編集　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _check(ok: bool, description: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
	return ok
