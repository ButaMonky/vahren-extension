# スクリプト制御の input（#2673 段階7a）：ゲームの演出画面に入力の出来事を流して、位置・クリック・届けない押下を確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "local mx, my = input.mouse()\nobj.ox = mx - obj.x\nobj.oy = my - obj.y"
const STATE_KEYS := ["event", "node", "context", "shot_clock", "shot_stop_id", "shot_stop_time"]

var passed := 0
var failed := 0
var folder := ""
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	folder = ProjectSettings.globalize_path("user://script-input-game-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	await _move_and_click(false)
	await _move_and_click(true)
	await _not_delivered()
	await _choice_clicks()
	await _history_open()
	await _outside()
	await _leaving()
	await _scene_change()
	print("ゲームの演出画面の入力　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _picture() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = FOLLOW
	return {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 60.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [item]}


# 1秒と30秒で止まる演出が2つ続く台本。
func _doc(extra := {}, extra_tracks: Array = []) -> Dictionary:
	var tracks: Array = [_picture()]
	tracks.append_array(extra_tracks)
	var shot := {"duration": 60.0, "layer_order": "free", "tracks": tracks,
		"markers": [{"name": "一", "time": 1.0, "kind": "stop"}, {"name": "二", "time": 30.0, "kind": "stop"}]}
	shot.merge(extra, true)
	tracks[0]["end"] = shot.duration
	return {"id": "input_test", "name": "入力", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "一", "next": "after", "shot": shot},
		{"id": "after", "kind": "shot", "title": "二", "next": "end", "shot": shot.duplicate(true)},
		{"id": "end", "kind": "end", "text": "終"}]}


func _open(document: Dictionary, preview := false) -> Control:
	var player := Player.new()
	player.preview = preview
	root.add_child(player)
	player.changed.connect(func(state: Dictionary) -> void: _latest = state)
	_check(player.begin(document, {}), "台本を始める %s" % player.flow.problem)
	for i in 3:
		await process_frame
	player._process(2.0)
	_check(player._stop_state.waiting, "クリック待ちで止まる")
	return player


func _to_view(player: Control, stage: Vector2) -> Vector2:
	var canvas: Control = player._canvas
	return canvas.get_global_transform_with_canvas() * canvas._stage_view() * stage


func _move(player: Control, stage: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _to_view(player, stage)
	event.global_position = event.position
	root.push_input(event, true)


func _button(at: Vector2, index: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = index
	event.pressed = down
	root.push_input(event, true)


func _click(player: Control, stage: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	var at := _to_view(player, stage)
	_button(at, index, true)
	_button(at, index, false)


func _frame() -> void:
	await process_frame
	await process_frame


func _snapshot(player: Control) -> Dictionary:
	return player._canvas.input_snapshot


func _count(player: Control, name := "left") -> int:
	return int(_snapshot(player)["buttons"][name]["count"])


func _red_at(player: Control, stage: Vector2) -> bool:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var color := root.get_texture().get_image().get_pixelv(Vector2i(_to_view(player, stage).round()))
	return absf(color.r - RED.r) < 0.03 and absf(color.g - RED.g) < 0.03


func _move_and_click(preview: bool) -> void:
	var label := "下見の再生" if preview else "遊び"
	var player: Control = await _open(_doc(), preview)
	var time: float = player._stop_state.t
	_move(player, Vector2(400, 300))
	_check(await _red_at(player, Vector2(400, 300)), label + "：待ちの間に動かすと、その画素が赤")
	_check(player._stop_state.waiting and is_equal_approx(player._stop_state.t, time), label + "：時刻は変わらない")
	_check(_snapshot(player)["inside"], label + "：枠の中")
	_click(player, Vector2(500, 250))
	await _frame()
	var left: Dictionary = _snapshot(player)["buttons"]["left"]
	_check(left["count"] == 1 and is_equal_approx(left["x"], 500.0 - 960.0) and is_equal_approx(left["y"], 250.0 - 540.0),
		label + "：左クリックの回数と場所 %s" % left)
	_check(not player._stop_state.waiting, label + "：今までどおり待ちが解ける")
	_check(_latest.keys().all(func(key: String) -> bool: return key in STATE_KEYS), label + "：保存用の鍵は増えない %s" % [_latest.keys()])
	_check(not _latest.shot_clock.has("input") and not _latest.shot_clock.has("mouse"), label + "：時計にも入らない")
	player.free()


func _not_delivered() -> void:
	var player: Control = await _open(_doc())
	_move(player, Vector2(400, 300))
	await _frame()
	var next: Button = player._continue
	var at: Vector2 = next.get_global_rect().get_center()
	_button(at, MOUSE_BUTTON_LEFT, true)
	_button(at, MOUSE_BUTTON_LEFT, false)
	await _frame()
	_check(not player._stop_state.waiting and _count(player) == 0, "▼ のクリックは数えず、話は進む %d" % _count(player))
	# 押した合図のない離した合図。
	_button(_to_view(player, Vector2(400, 300)), MOUSE_BUTTON_LEFT, false)
	await _frame()
	var left: Dictionary = _snapshot(player)["buttons"]["left"]
	_check(not left["released"] and not left["down"] and left["count"] == 0, "押していない release は何もしない %s" % left)
	# 会話の操作が出ている時の右クリックは窓を隠すだけ。隠している間・解くクリックは数えない。
	player._show_conversation_bar()
	_click(player, Vector2(400, 300), MOUSE_BUTTON_RIGHT)
	await _frame()
	_check(player._curtain and _count(player, "right") == 0, "右クリックで隠す。数えない")
	_click(player, Vector2(400, 300), MOUSE_BUTTON_MIDDLE)
	_click(player, Vector2(400, 300))
	await _frame()
	_check(not player._curtain and _count(player) == 0 and _count(player, "middle") == 0, "隠している間と解くクリックは数えない")
	# 押したまま隠して戻しても、古い pressed が残らない。
	_button(_to_view(player, Vector2(400, 300)), MOUSE_BUTTON_MIDDLE, true)
	player._hide_window.button_pressed = true
	player._hide_window.button_pressed = false
	await _frame()
	var middle: Dictionary = _snapshot(player)["buttons"]["middle"]
	_check(not middle["pressed"] and not middle["down"] and not middle["released"], "古い pressed が残らない %s" % middle)
	player.free()


func _choice_clicks() -> void:
	var items := [Choice.default_item(0, 2, "north", "北"), Choice.default_item(1, 2, "south", "南")]
	var band := {"id": "c1", "kind": "choice", "layer": 2, "start": 0.0, "end": 0.5,
		"properties": {"result_name": "route"}, "keys": {}, "items": items}
	var player: Control = await _open(_doc({}, [band]))
	_check(player._choice != null, "選択画面で止まる")
	var look: Dictionary = Choice.filled_item(items[1]).looks.normal
	_click(player, Vector2(float(look.x), float(look.y)))
	await _frame()
	_check(player._choice != null and player._choice.is_decided() and _count(player) == 0, "選択画面のクリックは数えない %d" % _count(player))
	player.free()


func _history_open() -> void:
	var player: Control = await _open(_doc())
	_move(player, Vector2(400, 300))
	await _frame()
	player._lines_read.append({"track": "x", "id": "1", "speaker": "人", "text": "台詞", "voice": ""})
	player._open_dialogue_history()
	await _frame()
	var before := _snapshot(player).duplicate(true)
	var motion := InputEventMouseMotion.new()
	motion.position = _to_view(player, Vector2(800, 800))
	motion.global_position = motion.position
	player._input(motion)
	_move(player, Vector2(900, 900))
	await _frame()
	_check(_snapshot(player) == before, "履歴を開いている間は変わらない %s" % _snapshot(player))
	player.free()


func _outside() -> void:
	# 枠が 1000×1080：左右に余白ができる。
	var player: Control = await _open(_doc({"scene_settings": {"width": "1000", "height": "1080"}}))
	_move(player, Vector2(100, 500))
	await _frame()
	var out := _snapshot(player)
	_check(not out["inside"] and is_equal_approx(out["x"], -860.0) and is_equal_approx(out["y"], -40.0),
		"余白は外で、値は超えたまま %s" % out)
	_move(player, Vector2(500, 500))
	await _frame()
	_check(_snapshot(player)["inside"] and is_equal_approx(_snapshot(player)["x"], -460.0), "枠の中 %s" % _snapshot(player))
	_move(player, Vector2(1500, 500))
	await _frame()
	_check(not _snapshot(player)["inside"], "右の余白も外")
	player.free()


func _leaving() -> void:
	var notes := {"窓の外": Node.NOTIFICATION_WM_MOUSE_EXIT, "窓が後ろ": Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,
		"アプリが後ろ": Node.NOTIFICATION_APPLICATION_FOCUS_OUT, "非表示": -1}
	var player: Control = await _open(_doc())
	for label: String in notes:
		player.show()
		_move(player, Vector2(400, 300))
		_button(_to_view(player, Vector2(400, 300)), MOUSE_BUTTON_MIDDLE, true)
		await _frame()
		_check(_snapshot(player)["inside"] and _snapshot(player)["buttons"]["middle"]["down"], label + "：前は中で押している")
		if notes[label] < 0:
			player.hide()
		else:
			player.notification(notes[label])
		await _frame()
		var after := _snapshot(player)
		_check(not after["inside"] and not after["buttons"]["middle"]["down"] and is_equal_approx(after["x"], -560.0),
			label + "：外・離した扱い・位置は最後の値 %s" % after)
	player.free()


func _scene_change() -> void:
	var player: Control = await _open(_doc())
	_click(player, Vector2(400, 300))
	await _frame()
	_check(_count(player) == 1, "場面が変わる前は 1")
	player._advance()
	_check(player.flow.current_id == "after" and _count(player) == 0, "次の場面の最初のコマは回数 0 %d" % _count(player))
	await _frame()
	_check(_count(player) == 0 and is_equal_approx(_snapshot(player)["x"], -560.0), "位置は残る %s" % _snapshot(player))
	player.free()
	# クリックで待ちを解いた後に場面が終わる時も、次の場面には届かない。
	player = await _open(_doc({"duration": 1.2, "markers": [{"name": "一", "time": 1.0, "kind": "stop"}]}))
	_click(player, Vector2(400, 300))
	player._process(1.0)
	_check(player.flow.current_id == "after" and _count(player) == 0, "クリックで終わった次の場面は回数 0 %s %d"
		% [player.flow.current_id, _count(player)])
	player.free()
