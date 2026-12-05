extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
var _passed := 0
var _failed := 0
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc := {"id": "click_test", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "灯り", "next": "end",
			"shot": {"duration": 3.0, "tracks": [
				{"id": "part", "kind": "composition", "start": 0.0, "end": 3.0, "source_in": 0.2,
					"shot": {"duration": 4.0, "tracks": []}}], "markers": [
				{"time": 0.0, "name": "始まり", "kind": "stop"},
				{"time": 1.0, "name": "あいだ", "kind": "stop"},
				{"time": 3.0, "name": "終わり", "kind": "stop"}]}},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var player := _open(doc)
	_check(player._stop_state.waiting and player._clock == 0.0, "開始位置のクリック待ちがすぐ現れる")
	player._process(0.5)
	_check(player._clock == 0.0 and player._stop_state.e == 0.5 and player._continue.visible,
		"待っても演出時刻が進まない")
	var child_surface: SubViewport = player._canvas._compositions.get("part")
	_check(child_surface != null and is_equal_approx(child_surface.get_child(0).seconds, 0.2),
		"クリック待ちの間も入れ子は指定した開始位置に止まる")
	var saved := _latest.duplicate(true)
	player.free()
	player = _open(doc, saved)
	_check(player._stop_state.to_dict() == saved.shot_clock and player._canvas.seconds == 0.0,
		"保存したクリック待ちから再開して時刻と絵が戻る")
	_send_accept()
	_check(not player._stop_state.waiting, "決定キーで進む")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	player._gui_input(click)
	_check(player._clock == 0.0 and player._shot_active, "待ち以外のクリックでは場面を飛ばさない")
	player._process(10.0)
	_check(player._clock == 1.0 and player._stop_state.waiting, "次のクリック待ちで止まる")
	player._gui_input(click)
	player._process(10.0)
	_check(player._clock == 3.0 and player._stop_state.waiting and player._shot_active, "終点でもクリックを待つ")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter)
	_check(player.flow.current_id == "end", "最後にEnterを押すと次の場面へ進む")
	player.free()

	player = _open(doc)
	for child: Node in player._footer.get_children():
		if child is Button and child.text == "演出を飛ばす":
			child.pressed.emit()
			break
	_check(player.flow.current_id == "end", "演出を飛ばす操作は残る")
	player.free()

	doc.nodes[0].shot.erase("markers")
	player = _open(doc)
	_check(not _latest.has("shot_clock"), "待ちのない旧作の保存状態を維持する")
	player._process(2.0)
	_check(player._shot_active and player._clock == 2.0, "旧作の再生位置")
	player._process(1.0)
	_check(player.flow.current_id == "end", "旧作は時間で終わる")
	player.free()
	print("演出のクリック待ち　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _open(doc: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, previous), "試遊を開く")
	player.set_process(false)
	return player


func _send_accept() -> void:
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	root.push_input(accept)


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
