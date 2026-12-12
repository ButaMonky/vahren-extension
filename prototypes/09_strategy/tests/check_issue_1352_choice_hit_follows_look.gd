# #1352：選択画面でカーソルの見た目が項目を動かしたとき、見えている場所をクリックすれば選べ、
# 何も描かれていない元の場所をクリックしても選ばれないか。本編と同じ遊ぶ画面に画面座標を渡して確かめる。
# あわせて、移り変わりの途中は途中の位置で選べること、カーソルの項目が動いて別の項目に重なっても
# ポインターを少し動かしただけでカーソルが入れ替わらないこと、座標が変わらない項目・上下キー・Enter・
# 結果の記録と行き先・選択待ちでスキップしても止まることが変わらないことを確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 2項目。1番目は「ふつう」が x=960、「カーソル」が hover_x（0.15秒で移る）。2番目は動かない。既定のカーソルは2番目。
func _doc(hover_x: float, hover_y := 504.0) -> Dictionary:
	var first := Choice.default_item(0, 2, "north", "北の砦へ")
	first.goto = "北ルート"
	first.looks.normal.x = 960.0
	first.looks.hover.x = hover_x
	first.looks.hover.y = hover_y
	first.looks.hover.duration = 0.15
	var second := Choice.default_item(1, 2, "south", "南へ")
	var band := {"id": "c1", "kind": "choice", "layer": 1, "start": 2.0, "end": 2.5,
		"properties": {"result_name": "route", "default_index": 1}, "keys": {}, "items": [first, second]}
	return {"id": "choice_test", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "分かれ道", "next": "pick",
			"shot": {"duration": 6.0, "tracks": [band], "markers": [{"name": "北ルート", "time": 4.0, "kind": "label"}]}},
		{"id": "pick", "kind": "branch", "lua": "return choice_result('route') == 'north'", "yes": "north_end", "no": "south_end"},
		{"id": "north_end", "kind": "end", "text": "北"},
		{"id": "south_end", "kind": "end", "text": "南"}]}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_click_where_shown()
	_click_empty_origin()
	_click_mid_motion()
	_stable_when_overlapping()
	_controls_unchanged()
	print("選択画面の当たりが見た目に追従（#1352）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 選択画面で止まり、1番目に乗って見た目が移り終わるまで進めた遊ぶ画面。
func _hovered(hover_x: float, seconds := 0.3) -> Control:
	var player := _open(_doc(hover_x))
	player._process(3.0)
	_check(player._choice != null and player._choice.cursor == 1 and player._stop_state.waiting, "選択画面で止まり、カーソルは2番目")
	_move(player, Vector2(960.0, 504.0))
	_check(player._choice.cursor == 0, "元の位置の1番目に乗るとカーソルが1番目へ")
	player._canvas.advance_choice(seconds)
	return player


# 1) 移った先（見えている項目の中央）をクリックすると1番目が決まる。
func _click_where_shown() -> void:
	var player := _hovered(540.0)
	var look: Dictionary = player._canvas.choice_look(player._choice_tracks["c1"], 0)
	_check(is_equal_approx(float(look.x), 540.0), "1番目は x=540 に描かれている")
	_click(player, Vector2(540.0, 504.0))
	_check(player._choice.is_decided() and player._choice.selected == 0, "見えている項目の中央のクリックで1番目が決まる")
	player._process(0.3)
	_check(is_equal_approx(player._clock, 4.0), "決めた後は1番目の行き先（北ルート）へ")
	player._process(10.0)
	_check(player.flow.current_id == "north_end" and player.flow.context.choice_results.route == "north", "結果は north")
	player.free()


# 2) 何も描かれていない元の位置をクリックしても何も決まらず、待ちも解けない。カーソルも外れない。
func _click_empty_origin() -> void:
	var player := _hovered(540.0)
	_move(player, Vector2(960.0, 504.0))
	_check(player._choice.cursor == 0, "空いた元の位置に動かしてもカーソルは1番目のまま（点滅しない）")
	_click(player, Vector2(960.0, 504.0))
	_check(not player._choice.is_decided() and player._stop_state.waiting, "空いた元の位置のクリックでは何も決まらない")
	_check(not player.flow.context.get("choice_results", {}).has("route"), "結果は記録されない")
	player._process(5.0)
	_check(player._stop_state.waiting, "時間がたっても待ち続ける")
	player.free()


# 3) 移り変わりの途中（半分の時間）は途中の位置で選べる。ポインターをその上で動かしても入れ替わらない。
func _click_mid_motion() -> void:
	var player := _hovered(540.0, 0.075)
	var look: Dictionary = player._canvas.choice_look(player._choice_tracks["c1"], 0)
	var middle := Vector2(float(look.x), 504.0)
	_check(float(look.x) < 940.0 and float(look.x) > 560.0, "途中の位置（x=%.0f）" % float(look.x))
	for dx: float in [-20.0, 0.0, 20.0]:
		_move(player, middle + Vector2(dx, 0.0))
	_check(player._choice.cursor == 0, "途中の位置の上でポインターを動かしてもカーソルは1番目のまま")
	_click(player, middle)
	_check(player._choice.is_decided() and player._choice.selected == 0, "途中の位置のクリックで1番目が決まる")
	player.free()


# 4) 1番目の「カーソル」が2番目と同じ場所へ動いて重なっても、重なりの中でポインターを少し動かしただけでは
# 2番目へ入れ替わらない。クリックもカーソルの1番目を選ぶ。重ならない所の2番目へ動かせば移る。
func _stable_when_overlapping() -> void:
	var player := _open(_doc(960.0, 576.0))
	player._process(3.0)
	_move(player, Vector2(960.0, 504.0))
	_check(player._choice.cursor == 0, "重なり：1番目に乗る")
	player._canvas.advance_choice(0.3)
	for point: Vector2 in [Vector2(962.0, 570.0), Vector2(955.0, 580.0), Vector2(965.0, 575.0)]:
		_move(player, point)
	_check(player._choice.cursor == 0, "重なり：重なりの中で動かしてもカーソルは入れ替わらない")
	_click(player, Vector2(960.0, 576.0))
	_check(player._choice.is_decided() and player._choice.selected == 0, "重なり：クリックはカーソルの1番目を選ぶ")
	player.free()


# 5) 座標が変わらない項目・上下キー・Enter・選択待ちのスキップ抑止は今までどおり。
func _controls_unchanged() -> void:
	var player := _open(_doc(540.0))
	player._process(3.0)
	_click(player, Vector2(960.0, 576.0))
	_check(player._choice.is_decided() and player._choice.selected == 1, "動かない2番目は中央のクリックで決まる")
	player._process(0.4)
	player._process(10.0)
	_check(player.flow.current_id == "south_end", "2番目は南へ")
	player.free()

	player = _open(_doc(540.0))
	player._process(3.0)
	player._skip.button_pressed = true
	player._process(30.0)
	_check(player._stop_state.waiting and not player._choice.is_decided(), "スキップでも選択待ちで止まる")
	player._skip.button_pressed = false
	_send_action("ui_up")
	_check(player._choice.cursor == 0, "上キーで1番目へ")
	_send_action("ui_down")
	_check(player._choice.cursor == 1, "下キーで2番目へ")
	_send_action("ui_up")
	_send_action("ui_accept")
	_check(player._choice.is_decided() and player._choice.selected == 0, "Enter で1番目が決まる")
	_check(player._stop_state.choices.get("route") == "north", "結果を記録")
	player.free()


func _open(doc: Dictionary) -> Control:
	var player := Player.new()
	root.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_check(player.begin(doc, {}, {}), "試遊を開く")
	player.set_process(false)
	return player


func _screen_point(player: Control, stage: Vector2) -> Vector2:
	var canvas: Control = player._canvas
	return canvas.get_global_transform_with_canvas() * (canvas._stage_view() * stage)


func _move(player: Control, stage: Vector2) -> void:
	var target := _screen_point(player, stage)
	var motion := InputEventMouseMotion.new()
	motion.position = target
	motion.global_position = target
	player._input(motion)


func _click(player: Control, stage: Vector2) -> void:
	var target := _screen_point(player, stage)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = target
	press.global_position = target
	player._input(press)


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
