# スクリプト制御の input（#2673 段階7d-3）：コントローラーで演出の話を進める。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
const COUNT := "obj.ox = input.presses('ok') * 200"

var passed := 0
var failed := 0
var folder := ""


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
	folder = ProjectSettings.globalize_path("user://script-key-pad-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	var actions := InputMap.get_actions()
	var events := _map_events()
	await _click_wait(false)
	await _click_wait(true)
	await _dialogue()
	await _choice_buttons()
	await _choice_stick()
	await _other_buttons()
	await _conversation_bar()
	await _unplug()
	_check(InputMap.get_actions() == actions and _map_events() == events, "InputMap は増えていない")
	print("コントローラーで進める　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _map_events() -> int:
	var total := 0
	for action: StringName in InputMap.get_actions():
		total += InputMap.action_get_events(action).size()
	return total


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _picture() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = COUNT
	return {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 60.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [item]}


func _shot_doc(extra_tracks: Array = []) -> Dictionary:
	var tracks: Array = [_picture()]
	tracks.append_array(extra_tracks)
	var shot := {"duration": 60.0, "layer_order": "free", "tracks": tracks,
		"markers": [{"name": "一", "time": 1.0, "kind": "stop"}, {"name": "二", "time": 30.0, "kind": "stop"}]}
	return {"id": "pad_test", "name": "入力", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "一", "next": "end", "shot": shot},
		{"id": "end", "kind": "end", "text": "終"}]}


func _choice_doc() -> Dictionary:
	var items := [Choice.default_item(0, 3, "a", "一"), Choice.default_item(1, 3, "b", "二"),
		Choice.default_item(2, 3, "c", "三")]
	return _shot_doc([{"id": "c1", "kind": "choice", "layer": 2, "start": 0.0, "end": 0.5,
		"properties": {"result_name": "route", "default_index": 0}, "keys": {}, "items": items}])


func _open(document: Dictionary, preview := false) -> Control:
	var player := Player.new()
	player.preview = preview
	root.add_child(player)
	_check(player.begin(document, {}), "台本を始める %s" % player.flow.problem)
	for i in 3:
		await process_frame
	if player.flow.current().get("kind") == "shot":
		player._process(2.0)
		_check(player._stop_state.waiting, "クリック待ちで止まる")
	return player


func _frame() -> void:
	await process_frame
	await process_frame


func _pad(button: JoyButton, down := true) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)


func _tap(button: JoyButton) -> void:
	_pad(button)
	_pad(button, false)


func _motion(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _of(player: Control, name: String) -> Dictionary:
	return player._canvas.input_snapshot["keys"].get(name, {"down": false, "pressed": false, "released": false, "count": 0})


func _presses(player: Control, name: String) -> int:
	return int(_of(player, name)["count"])


func _image() -> Image:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _red_at(player: Control, stage: Vector2) -> bool:
	var canvas: Control = player._canvas
	var at: Vector2 = canvas.get_global_transform_with_canvas() * canvas._stage_view() * stage
	var color := (await _image()).get_pixelv(Vector2i(at.round()))
	return absf(color.r - RED.r) < 0.03 and absf(color.g - RED.g) < 0.03


# 下のボタンでクリック待ちが解け、キーボードと同じく回数を数える。
func _click_wait(preview: bool) -> void:
	var label := "下見の再生" if preview else "遊び"
	var player: Control = await _open(_shot_doc(), preview)
	_check(await _red_at(player, Vector2(960, 540)), label + "：押す前は元の位置")
	_pad(JOY_BUTTON_A)
	_check(not player._stop_state.waiting, label + "：下ボタンで待ちが解ける")
	player._process(0.01)
	_check(_presses(player, "ok") == 1 and _of(player, "ok").down, label + "：ok は 1 %s" % _of(player, "ok"))
	_check(await _red_at(player, Vector2(1160, 540)), label + "：台本の回数が画素に出る")
	_pad(JOY_BUTTON_A, false)
	await _frame()
	_check(not _of(player, "ok").down, label + "：離す")
	player.free()


func _dialogue() -> void:
	var document := {"id": "pad_talk", "name": "会話", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "next": "end", "speaker": "人", "text": "一",
			"lines": [{"speaker": "人", "text": "一"}, {"speaker": "人", "text": "二"}, {"speaker": "人", "text": "三"}]},
		{"id": "end", "kind": "end", "text": "終"}]}
	var player: Control = await _open(document)
	_check(player._dialogue_index == 0, "会話の最初 %s" % player.flow.problem)
	_pad(JOY_BUTTON_A)
	_pad(JOY_BUTTON_A)  # 離す前の繰り返しは進めない
	_check(player._dialogue_index == 1, "下ボタンで次の台詞へ %d" % player._dialogue_index)
	_pad(JOY_BUTTON_A, false)
	_tap(JOY_BUTTON_A)
	_check(player._dialogue_index == 2, "もう一度で次の台詞へ %d" % player._dialogue_index)
	await _frame()
	_check(_presses(player, "ok") == 0, "場面が出し直された押下は次の台詞で数えない")
	player.free()


func _choice_buttons() -> void:
	var player: Control = await _open(_choice_doc())
	_check(player._choice != null and player._choice.cursor == 0, "選択画面で止まる")
	var before := await _image()
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(player._choice.cursor == 1, "十字の下で1つ下 %d" % player._choice.cursor)
	var after := await _image()
	_check(before.get_data() != after.get_data(), "カーソルの移動が画素に出る")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(player._choice.cursor == 2, "もう1つ下")
	_tap(JOY_BUTTON_DPAD_UP)
	_check(player._choice.cursor == 1, "十字の上で1つ上")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(player._choice.cursor == 1, "縦に並ぶ項目は左右で動かない")
	_pad(JOY_BUTTON_A)
	_check(player._choice.is_decided() and player._choice.selected == 1, "下ボタンで決まる")
	_pad(JOY_BUTTON_A, false)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_DOWN)
	await _frame()
	_check(_presses(player, "ok") == 0 and _presses(player, "down") == 0 and _presses(player, "up") == 0
		and not _of(player, "ok").down, "選択画面の操作と決めた後の待ちは数えない %s" % player._canvas.input_snapshot.keys)
	_check(player.flow.context.get("choice_results", {}).get("route") == "b", "結果が残る")
	player.free()


func _choice_stick() -> void:
	var player: Control = await _open(_choice_doc())
	for value: float in [0.6, 0.9, 1.0, 0.7]:
		_motion(JOY_AXIS_LEFT_Y, value)
		await process_frame
	_check(player._choice.cursor == 1, "倒し続けても1回だけ %d" % player._choice.cursor)
	_motion(JOY_AXIS_LEFT_X, 0.1)
	_check(player._choice.cursor == 1, "もう一方の軸の揺れでも動かない")
	_motion(JOY_AXIS_LEFT_Y, 0.0)
	_motion(JOY_AXIS_LEFT_Y, 0.9)
	_check(player._choice.cursor == 2, "戻して倒すと次へ")
	_motion(JOY_AXIS_LEFT_Y, -0.9)
	_check(player._choice.cursor == 1, "反対へ倒すと1つ戻る")
	_motion(JOY_AXIS_LEFT_Y, 0.0)
	_motion(JOY_AXIS_RIGHT_Y, 0.9)
	_check(player._choice.cursor == 1, "右スティックでは動かない")
	_motion(JOY_AXIS_RIGHT_Y, 0.0)
	await _frame()
	_check(_presses(player, "down") == 0 and _presses(player, "up") == 0, "スティックの操作は数えない")
	player.free()


func _other_buttons() -> void:
	var player: Control = await _open(_shot_doc())
	var time: float = player._stop_state.t
	for button: JoyButton in [JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START, JOY_BUTTON_BACK,
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_DOWN]:
		_tap(button)
	_motion(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frame()
	_check(player._stop_state.waiting and is_equal_approx(player._stop_state.t, time), "決定のほかでは進まない")
	_check(_presses(player, "cancel") == 1 and _presses(player, "pad_x") == 1 and _presses(player, "down") == 1,
		"台本には届く %s" % player._canvas.input_snapshot.keys)
	player.free()


# 会話の操作のボタンに、パッドで枠は移らない・押せない。
func _conversation_bar() -> void:
	var player: Control = await _open(_shot_doc())
	player._show_conversation_bar()
	for focused: bool in [false, true]:
		if focused:
			player._auto.grab_focus()
		else:
			root.gui_release_focus()
		var owner := root.gui_get_focus_owner()
		for button: JoyButton in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
			_tap(button)
			_check(root.gui_get_focus_owner() == owner, "十字で枠が動かない %d" % button)
		for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			for value: float in [-0.9, 0.0, 0.9, 0.0]:
				_motion(axis, value)
				_check(root.gui_get_focus_owner() == owner, "スティックで枠が動かない %d %f" % [axis, value])
	root.gui_release_focus()
	_key(KEY_DELETE)
	_check(player._curtain, "Delete で隠す")
	# 窓を隠すボタンに枠があっても、下ボタンで窓が戻る（ボタンは押さない）。
	player._hide_window.grab_focus()
	_tap(JOY_BUTTON_A)
	await _frame()
	_check(not player._curtain and player._stop_state.waiting, "枠があっても下ボタンで窓が戻り、話は進まない")
	# 枠のあるボタンは押さず、話を進める。
	player._auto.grab_focus()
	_tap(JOY_BUTTON_A)
	await _frame()
	_check(not player._stop_state.waiting and not player._auto.button_pressed, "枠のあるボタンは押さず、話を進める")
	player.free()


func _unplug() -> void:
	var player: Control = await _open(_shot_doc())
	_pad(JOY_BUTTON_X)
	_motion(JOY_AXIS_LEFT_X, 0.9)
	await _frame()
	_check(_of(player, "pad_x").down and _of(player, "right").down, "抜く前は押している")
	Input.joy_connection_changed.emit(0, true)
	await _frame()
	_check(_of(player, "pad_x").down, "つないだ合図では離さない")
	Input.joy_connection_changed.emit(0, false)
	await _frame()
	_check(not _of(player, "pad_x").down and not _of(player, "right").down
		and player._canvas.input_snapshot["sticks"]["left"]["x"] == 0.0, "抜くと全部離す %s" % player._canvas.input_snapshot)
	player.free()
	_check(Input.joy_connection_changed.get_connections().all(func(c: Dictionary) -> bool:
		return c.callable.is_valid() and c.callable.get_object() != null), "消した画面の接続が残らない")
