# 選択画面の帯（choice）段階B：遊ぶ画面で止まって選ぶ。クリックで解けない・矢印とEnter・マウス・
# オートとスキップで止まる・履歴・目印へ飛ぶ・結果の記録を確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var _passed := 0
var _failed := 0
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _items() -> Array:
	var north := Choice.default_item(0, 2, "north", "北の砦へ")
	north.goto = "北ルート"
	var south := Choice.default_item(1, 2, "south", "南へ")
	return [north, south]


func _doc(props := {}) -> Dictionary:
	var band := {"id": "c1", "kind": "choice", "layer": 1, "start": 2.0, "end": 2.5,
		"properties": props, "keys": {}, "items": _items()}
	return {"id": "choice_test", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "分かれ道", "next": "pick",
			"shot": {"duration": 6.0, "tracks": [band], "markers": [{"name": "北ルート", "time": 4.0, "kind": "label"}]}},
		{"id": "pick", "kind": "branch", "lua": "return choice_result('route') == 'north'", "yes": "north_end", "no": "south_end"},
		{"id": "north_end", "kind": "end", "text": "北"},
		{"id": "south_end", "kind": "end", "text": "南"}]}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var player := _open(_doc({"result_name": "route"}))
	player._process(3.0)
	_check(player._choice != null and player._stop_state.waiting, "選択画面で止まる")
	_check(player._choice.cursor == 0 and not player._continue.visible, "初めのカーソルは既定、▼は出ない")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	player._gui_input(click)
	root.push_input(click)
	_check(player._stop_state.waiting and not player._choice.is_decided(), "画面のクリックでは解けない")
	player._auto.button_pressed = true
	player._skip.button_pressed = true
	player._process(30.0)
	_check(player._stop_state.waiting and player._shot_active, "オート・スキップでも止まる")
	_check(player._stop_state.e > 5.0, "止まっている間も e は進む")
	player._auto.button_pressed = false
	player._skip.button_pressed = false

	_send_action("ui_down")
	_check(player._choice.cursor == 1, "下キーでカーソルが下の項目へ")
	_send_action("ui_up")
	_check(player._choice.cursor == 0, "上キーで戻る")
	player._advance()
	_check(player._choice != null and not player._choice.is_decided() and player._stop_state.waiting, "「演出を飛ばす」でも選択画面は飛ばない")
	player.flow.context["choice_results"] = {"earlier": "a"}
	_send_action("ui_down")
	_send_action("ui_accept")
	_check(player._choice.is_decided() and player._choice.selected == 1, "Enter で決まる")
	_check(player.flow.context.choice_results.get("earlier") == "a", "前の演出の結果が消えない")
	_check(player._stop_state.choices.get("route") == "south" and player.flow.context.choice_results.route == "south", "結果を記録")
	_check(player._lines_read.size() == 1 and player._lines_read[0].text == "選んだ：南へ", "履歴に選んだ項目")
	_send_action("ui_up")
	_check(player._choice.selected == 1, "決めた後は動かせない")
	player._process(0.1)
	_check(player._stop_state.waiting, "選んだ見た目の秒数のあいだ止まったまま")
	player._process(0.3)
	_check(not player._stop_state.waiting and player._choice == null and player._clock < 2.6, "goto 空は止まった所から続く")
	player._process(10.0)
	_check(player.flow.current_id == "south_end", "Lua条件で南へ分かれる")
	player.free()

	player = _open(_doc({"result_name": "route", "default_index": 1}))
	player._process(3.0)
	_check(player._choice.cursor == 1, "default_index が初めのカーソル")
	var target := _screen_point(player, Vector2(960.0, 540.0 - 36.0))
	var motion := InputEventMouseMotion.new()
	motion.position = target
	motion.global_position = target
	player._input(motion)
	_check(player._choice.cursor == 0, "マウスを乗せるとカーソルが動く")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = target
	press.global_position = target
	player._input(press)
	_check(player._choice.selected == 0, "クリックで決まる")
	var e_before: float = player._stop_state.e
	player._process(0.3)
	_check(is_equal_approx(player._clock, 4.0) and not player._stop_state.waiting, "goto の目印へ飛ぶ")
	_check(player._stop_state.e >= e_before, "飛んでも e は戻らない")
	_check(player.flow.context.choice_results.route == "north", "結果が context に残る")
	var saved := _latest.duplicate(true)
	_check(saved.shot_clock.choices.route == "north" and saved.context.choice_results.route == "north", "保存に結果が入る")
	player._process(10.0)
	_check(player.flow.current_id == "north_end", "Lua条件で北へ分かれる")
	player.free()

	await _preview()
	print("演出の選択画面の遊び方　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 演出エディターの下見：触らなければ preview_wait 秒後に preview_pick を選び、行き先へ飛ぶ。
func _preview() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot: Dictionary = _doc({"preview_pick": 0, "preview_wait": 0.5}).nodes[0].shot
	board.edit_shot(shot)
	await process_frame
	board.seek(0.0)
	board._preview_clock.t = 0.0
	board._set_playing(false)
	var stops: PackedFloat64Array = board._preview_stops
	_check(stops.size() == 1 and board._preview_waits[0] == 0.5, "下見の待ちは帯の preview_wait")
	board._process(2.6)
	_check(board._preview_clock.waiting, "下見も選択画面で止まる")
	board._process(0.5)
	_check(board._preview_clock.waiting and not board._preview_hold.is_empty(), "待ちが終わると選んだ見た目のあいだ止まったまま（段階C）")
	board._process(0.3)
	_check(not board._preview_clock.waiting and is_equal_approx(board._preview_clock.t, 4.0), "触らなければ preview_pick の行き先へ（selected.duration 後に）飛ぶ")
	board._set_playing(false)
	board.queue_free()


func _screen_point(player: Control, stage: Vector2) -> Vector2:
	var canvas: Control = player._canvas
	return canvas.get_global_transform_with_canvas() * (canvas._stage_view() * stage)


func _open(doc: Dictionary) -> Control:
	var player := Player.new()
	root.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, {}), "試遊を開く")
	player.set_process(false)
	return player


func _send_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
