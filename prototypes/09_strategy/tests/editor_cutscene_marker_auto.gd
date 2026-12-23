# #1196：目印の自動を、本番の画面の進み方と編集画面の操作で確かめる。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const AUTO := "StoryDialogueAuto"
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
	var bridge := root.get_node("Bridge")
	var settings: Dictionary = bridge.settings.duplicate(true)
	bridge.settings["skip_unread"] = false
	bridge.settings["text_speed"] = 100
	await _playback(bridge)
	await _editor()
	bridge.settings = settings
	print("目印の自動（画面）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _playback(bridge: Node) -> void:
	var view := _open([{"time": 1.0, "name": "a", "kind": "stop"}])
	_toggle(view, true)
	view._process(1.0)
	view._process(10.0)
	_check(view._stop_state.waiting and view._stop_state.next_stop == 0, "auto の無い目印は10秒たっても進まない")
	await _close(view)

	var markers := [{"time": 1.0, "name": "a", "kind": "stop", "auto": true}]
	view = _open(markers)
	_check(view._conversation_bar.visible, "台詞が無くてもオートのボタンを出す")
	view._process(1.0)
	view._process(10.0)
	_check(view._stop_state.waiting, "オートが切なら進まない")
	_toggle(view, true)
	view._process(0.01)
	_check(not view._stop_state.waiting and view._stop_state.next_stop == 1, "途中でオートを入れると止まり始めから数える")
	await _close(view)

	view = _open(markers)
	_toggle(view, true)
	view._process(1.0)
	view._process(2.9)
	_check(view._stop_state.waiting, "2.9秒では止まったまま")
	view._process(0.1)
	_check(not view._stop_state.waiting and view._stop_state.next_stop == 1, "3.0秒で進む")
	var previous := float(view._clock)
	var forward := true
	for i in 10:
		view._process(0.1)
		forward = forward and float(view._clock) >= previous and not view._stop_state.waiting \
			and view._stop_state.next_stop == 1
		previous = float(view._clock)
	_check(forward and is_equal_approx(previous, 2.0), "進んだ後は同じ目印へ戻らず、待ち直さない")
	await _close(view)

	view = _open(markers, [{"id": "pick", "layer": 1, "kind": "choice", "start": 0.0, "end": 1.0,
		"items": [Choice.default_item(0, 2, "north", "北"), Choice.default_item(1, 2, "south", "南")]}])
	_toggle(view, true)
	view._process(1.0)
	view._process(10.0)
	_check(view._choice != null and view._stop_state.waiting and view._stop_state.next_stop == 0,
		"選択画面と同じ時刻なら進まない")
	await _close(view)

	# 台詞の待ちは 4.5 + 10文字×0.05 = 5秒。
	bridge.settings["auto_wait"] = 4.5
	var line := {"id": "line", "layer": 1, "kind": "text", "start": 0.0, "end": 1.0, "speaker": "門番",
		"properties": {"text": "一二三四五六七八九十<p>", "align": "left", "reveal_speed": 100.0}}
	for tracks_markers: Array in [markers, []]:
		view = _open(tracks_markers, [line])
		_toggle(view, true)
		view._process(1.0)
		var at: float = view._stop_state.waits[0] if view._stop_state.waiting else -1.0
		view._process(4.9 - at)
		var held: bool = view._stop_state.waiting and view._stop_state.next_stop == 0
		view._process(0.11)
		_check(at >= 0.0 and held and view._stop_state.next_stop == 1,
			"台詞5秒は5秒で進む（目印%s）" % ("3秒あり" if not tracks_markers.is_empty() else "なし"))
		await _close(view)


func _editor() -> void:
	var board := Workbench.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 4.0, "tracks": [], "markers": []}
	board.edit_shot(shot)
	board.seek(2.0)
	await process_frame
	(board.find_child("StoryMarkerOptions", true, false) as Button).pressed.emit()
	(board.find_child("TimelineMarkerAdd", true, false) as Button).pressed.emit()
	var row: Control = board.find_child("TimelineMarkerAutoRow", true, false)
	_check(not row.visible, "ラベルの目印には欄を出さない")
	var kinds: OptionButton = board.find_child("TimelineMarkerKind", true, false)
	kinds.select(1)
	kinds.item_selected.emit(1)
	var check: CheckBox = board.find_child("TimelineMarkerAuto", true, false)
	var wait: SpinBox = board.find_child("TimelineMarkerAutoWait", true, false)
	_check(row.visible and not check.button_pressed and wait.value == 3.0 and not wait.editable, "クリック待ちに欄を出す。初めは切・3秒")
	check.button_pressed = true
	_check(board.shot.markers[0].get("auto") == true and not board.shot.markers[0].has("auto_wait") and wait.editable,
		"チェックすると auto だけ書く")
	var list: OptionButton = board.find_child("TimelineMarkerList", true, false)
	_check(list.get_item_text(0).ends_with("自動 3秒"), "一覧に 自動 3秒")
	_check(board.undo_edit() and not board.shot.markers[0].has("auto") and board.shot.markers[0].kind == "stop",
		"元に戻す1回で消える")
	_check(board.redo_edit() and board.shot.markers[0].get("auto") == true, "やり直す")
	wait.value = 5.0
	_check(board.shot.markers[0].get("auto_wait") == 5.0 and list.get_item_text(0).ends_with("自動 5秒"), "待つ秒数を設定")
	if DisplayServer.get_name() != "headless":
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png("user://issue-1196-marker-auto.png")
		print("画像: " + ProjectSettings.globalize_path("user://issue-1196-marker-auto.png"))

	var path := "user://marker-auto-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = [{"id": "auto_test", "name": "自動", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "自動", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}]
	_check(doc.save(path) == OK and doc.open(path) == OK, "作品を保存し開き直す")
	var saved: Dictionary = doc.data.events[0].nodes[0].shot.markers[0]
	_check(saved.get("auto") == true and float(saved.get("auto_wait", 0.0)) == 5.0, "再読込で同じ値")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	kinds.select(0)
	kinds.item_selected.emit(0)
	_check(not board.shot.markers[0].has("auto") and not board.shot.markers[0].has("auto_wait") and not row.visible,
		"ラベルへ変えると auto を消して欄を隠す")
	board.queue_free()
	await process_frame


func _open(markers: Array, tracks: Array = []) -> Control:
	var view: Control = Player.new()
	view.preview = true
	view.dialogue_receipt_path = "user://marker-auto-read.cfg"
	root.add_child(view)
	var chapter := {"id": "auto", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "next": "end", "shot": {"duration": 2.0,
			"tracks": tracks.duplicate(true), "markers": markers.duplicate(true)}},
		{"id": "end", "kind": "end", "text": "おわり"}]}
	_check(view.begin(chapter, {}, {}), "再生画面を開く")
	view.set_process(false)
	return view


func _close(view: Control) -> void:
	view.queue_free()
	await process_frame


func _toggle(view: Control, on: bool) -> void:
	(view.find_child(AUTO, true, false) as BaseButton).button_pressed = on


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗: " + label)
