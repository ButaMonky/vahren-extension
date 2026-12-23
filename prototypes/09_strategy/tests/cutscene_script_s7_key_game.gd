# スクリプト制御の input（#2673 段階7d-1）：ゲームの演出画面にキー・コントローラーの出来事を流して確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const FOLLOW := "if input.key('right') then obj.ox = 200 end"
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
	folder = ProjectSettings.globalize_path("user://script-key-game-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	await _click_wait(false)
	await _click_wait(true)
	await _choice_keys()
	await _not_delivered()
	await _scene_change()
	await _leaving()
	await _pad_advances()
	print("ゲームの演出画面のキー　成功 %d 失敗 %d" % [passed, failed])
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


func _frame() -> void:
	await process_frame
	await process_frame


func _snapshot(player: Control) -> Dictionary:
	return player._canvas.input_snapshot


func _key(code: Key, down := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)


func _tap(code: Key) -> void:
	_key(code)
	_key(code, false)


func _pad(button: JoyButton, down := true) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)


func _motion(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)


func _of(player: Control, name: String) -> Dictionary:
	return _snapshot(player)["keys"].get(name, {"down": false, "pressed": false, "released": false, "count": 0})


func _presses(player: Control, name: String) -> int:
	return int(_of(player, name)["count"])


func _red_at(player: Control, stage: Vector2) -> bool:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var color := root.get_texture().get_image().get_pixelv(Vector2i(_to_view(player, stage).round()))
	return absf(color.r - RED.r) < 0.03 and absf(color.g - RED.g) < 0.03


func _click_wait(preview: bool) -> void:
	var label := "下見の再生" if preview else "遊び"
	var player: Control = await _open(_doc(), preview)
	var time: float = player._stop_state.t
	_key(KEY_Z)
	await process_frame
	await process_frame
	_check(player._stop_state.waiting and is_equal_approx(player._stop_state.t, time), label + "：Z では時刻が変わらない")
	_check(_presses(player, "z") == 1 and _of(player, "z").down, label + "：z は 1 %s" % _of(player, "z"))
	_key(KEY_Z, true, true)
	await _frame()
	_check(_presses(player, "z") == 1, label + "：echo は数えない")
	_key(KEY_Z, false)
	await _frame()
	_check(not _of(player, "z").down, label + "：離す")
	_key(KEY_RIGHT)
	_check(await _red_at(player, Vector2(1160, 540)), label + "：右を押している間、画素がずれる")
	_key(KEY_RIGHT, false)
	_check(await _red_at(player, Vector2(960, 540)), label + "：離すと戻る")
	_key(KEY_SPACE)
	_check(not player._stop_state.waiting, label + "：Space で今までどおり待ちが解ける")
	player._process(0.01)
	var ok := _of(player, "ok")
	_check(ok.count == 1 and ok.pressed and ok.down, label + "：次のコマで ok は 1・pressed %s" % ok)
	_key(KEY_SPACE, false)
	_check(_latest.keys().all(func(key: String) -> bool: return key in STATE_KEYS), label + "：保存用の鍵は増えない %s" % [_latest.keys()])
	_check(not _latest.shot_clock.has("keys") and not _latest.shot_clock.has("sticks"), label + "：時計にも入らない")
	player.free()


func _choice_keys() -> void:
	var items := [Choice.default_item(0, 2, "north", "北"), Choice.default_item(1, 2, "south", "南")]
	var band := {"id": "c1", "kind": "choice", "layer": 2, "start": 0.0, "end": 0.5,
		"properties": {"result_name": "route"}, "keys": {}, "items": items}
	var player: Control = await _open(_doc({}, [band]))
	_check(player._choice != null, "選択画面で止まる")
	var cursor: int = player._choice.cursor
	for code: Key in [KEY_DOWN, KEY_RIGHT]:
		_tap(code)
	await _frame()
	_check(player._choice.cursor != cursor, "矢印でカーソルは今までどおり動く")
	_check(_presses(player, "down") == 0 and _presses(player, "right") == 0, "選択画面の矢印は数えない %s" % _snapshot(player).keys)
	_tap(KEY_Z)
	_key(KEY_ENTER)
	await _frame()
	_check(player._choice != null and player._choice.is_decided(), "Enter で決まる")
	_key(KEY_ENTER, false)
	_tap(KEY_SPACE)
	await _frame()
	_check(_presses(player, "ok") == 0 and _presses(player, "enter") == 0 and not _of(player, "ok").down,
		"決定と決めた後の待ちの決定は数えない %s" % _snapshot(player).keys)
	_check(_presses(player, "z") == 1, "使われないキーは数える")
	player.free()


func _not_delivered() -> void:
	# 会話の操作の枠がある時の決定。
	var player: Control = await _open(_doc())
	player._show_conversation_bar()
	player._auto.grab_focus()
	_tap(KEY_SPACE)
	await _frame()
	_check(_presses(player, "ok") == 0 and _presses(player, "space") == 0, "操作の枠の決定は数えない %s" % _snapshot(player).keys)
	_check(player._stop_state.waiting, "話は進まない")
	player._auto.set_pressed_no_signal(false)
	player._auto.release_focus()
	# 窓を隠すと、押したままのキーは離れ、隠している間の押下と解く決定は数えない。
	_key(KEY_X)
	_tap(KEY_DELETE)
	_check(player._curtain, "Delete で隠す")
	_key(KEY_Z)
	_key(KEY_SPACE)
	_check(not player._curtain, "決定で窓が戻る")
	await _frame()
	_check(_presses(player, "z") == 0 and _presses(player, "ok") == 0, "隠している間と解く決定は数えない %s" % _snapshot(player).keys)
	_check(not _of(player, "x").down and not _of(player, "z").down and not _of(player, "ok").down, "古い down が残らない")
	_key(KEY_X, false)
	_key(KEY_Z, false)
	_key(KEY_SPACE, false)
	await _frame()
	_check(not _of(player, "z").released and not _of(player, "ok").released, "離しても released は立たない")
	# 履歴を開いている間。
	_key(KEY_Z)
	await _frame()
	player._lines_read.append({"track": "x", "id": "1", "speaker": "人", "text": "台詞", "voice": ""})
	player._open_dialogue_history()
	_key(KEY_C)
	await _frame()
	player._close_dialogue_history()
	await _frame()
	_check(_presses(player, "c") == 0 and not _of(player, "z").down, "履歴の間は数えず、前の down も残らない %s" % _snapshot(player).keys)
	player.free()


func _scene_change() -> void:
	var player: Control = await _open(_doc())
	_tap(KEY_Z)
	_motion(JOY_AXIS_LEFT_X, 0.9)
	_key(KEY_X)
	await _frame()
	_check(_presses(player, "z") == 1 and _presses(player, "right") == 1, "場面が変わる前")
	player._advance()
	_check(player.flow.current_id == "after" and _presses(player, "z") == 0 and _presses(player, "x") == 0,
		"次の場面の最初のコマは回数 0 %s" % _snapshot(player).keys)
	await _frame()
	_check(not _of(player, "x").down and not _of(player, "right").down, "押したままは押していない扱い")
	_check(is_equal_approx(_snapshot(player)["sticks"]["left"]["x"], 0.9), "スティックの値は残る %s" % _snapshot(player).sticks)
	_key(KEY_X, false)
	_tap(KEY_X)
	await _frame()
	_check(_presses(player, "x") == 1, "一度離せば数える")
	player.free()
	# 決定でクリック待ちが解けて場面が終わる時も、次の場面には届かない。
	player = await _open(_doc({"duration": 1.2, "markers": [{"name": "一", "time": 1.0, "kind": "stop"}]}))
	_key(KEY_SPACE)
	player._process(1.0)
	_check(player.flow.current_id == "after" and _presses(player, "ok") == 0 and not _of(player, "ok").down,
		"決定で終わった次の場面は回数 0 %s %s" % [player.flow.current_id, _snapshot(player).keys])
	_key(KEY_SPACE, false)
	player.free()


func _leaving() -> void:
	var player: Control = await _open(_doc())
	_key(KEY_Z)
	player.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	await _frame()
	_check(_of(player, "z").down, "マウスが外へ出ただけでは離さない")
	_key(KEY_Z, false)
	for pair: Array in [[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN],
			[Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN], [-1, -1]]:
		player.show()
		_key(KEY_Z)
		_motion(JOY_AXIS_LEFT_X, 0.9)
		await _frame()
		_check(_of(player, "z").down and _snapshot(player)["sticks"]["left"]["x"] > 0.5, "前は押している %d" % pair[0])
		if pair[0] < 0:
			player.hide()
			player.show()
		else:
			player.notification(pair[0])
			_motion(JOY_AXIS_LEFT_X, 0.9)
			_pad(JOY_BUTTON_X)
		await _frame()
		_check(not _of(player, "z").down and not _of(player, "right").down and not _of(player, "pad_x").down
			and _snapshot(player)["sticks"]["left"]["x"] == 0.0, "後ろ・非表示は全部離す %d %s" % [pair[0], _snapshot(player)])
		if pair[1] >= 0:
			player.notification(pair[1])
			_pad(JOY_BUTTON_Y)
			await _frame()
			_check(_of(player, "pad_y").down, "戻るとパッドを読む %d" % pair[0])
			_pad(JOY_BUTTON_Y, false)
		_key(KEY_Z, false)
		_pad(JOY_BUTTON_X, false)
	player.free()


func _pad_advances() -> void:
	var player: Control = await _open(_doc())
	_pad(JOY_BUTTON_A)
	await _frame()
	# 7d-3 からパッドの下ボタンで話が進む（仕様 7章の項目9）。同じ場面の続きなら Space と同じく1と数える。
	_check(not player._stop_state.waiting, "パッドの下ボタンで進む")
	_check(_presses(player, "ok") == 1, "ok は数える")
	_pad(JOY_BUTTON_A, false)
	player.free()
