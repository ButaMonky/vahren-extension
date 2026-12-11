# #1347：演出の選択画面で、決める前・決めた直後（目印へ移る前）・目印へ移った後に保存して読み戻したとき、
# 決定が正しく残るか（選び直しを求めない・結果と履歴を二重に記録しない）を確かめる。
# あわせて、決めた後の待ちの間も F5 などのキーが選択画面に吸われず戦略画面へ届くことを確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
var _passed := 0
var _failed := 0
var _latest := {}


# 戦略画面の代わり：選択画面が処理しなかったキーを受け取る。
class Catcher:
	extends Node
	var keys: Array[int] = []

	# 処理されずに残ったキーの押し下げを記録する。
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo:
			keys.append(event.keycode)


func _initialize() -> void:
	_run.call_deferred()


# 北（4秒の目印へ）と南（そのまま進む）。loop が真なら北の代わりに「戻る」（1秒の目印へ戻る）。
func _doc(loop := false) -> Dictionary:
	var north := Choice.default_item(0, 2, "north", "北の砦へ")
	north.goto = "北ルート"
	if loop:
		north = Choice.default_item(0, 2, "back", "もう一度")
		north.goto = "戻る"
	var south := Choice.default_item(1, 2, "south", "南へ")
	var band := {"id": "c1", "kind": "choice", "layer": 1, "start": 2.0, "end": 2.5,
		"properties": {"result_name": "route"}, "keys": {}, "items": [north, south]}
	return {"id": "choice_test", "name": "試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "分かれ道", "next": "pick",
			"shot": {"duration": 6.0, "tracks": [band], "markers": [
				{"name": "戻る", "time": 1.0, "kind": "label"},
				{"name": "北ルート", "time": 4.0, "kind": "label"}]}},
		{"id": "pick", "kind": "branch", "lua": "return choice_result('route') == 'north'", "yes": "north_end", "no": "south_end"},
		{"id": "north_end", "kind": "end", "text": "北"},
		{"id": "south_end", "kind": "end", "text": "南"}]}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var catcher := Catcher.new()
	root.add_child(catcher)
	_before_decide(catcher)
	_right_after_decide(catcher)
	_after_jump()
	_loop_back()
	print("選択画面の決定直後の保存と再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 1) 決める前の保存：未選択のまま待ち、選べる。F5 は従来どおり届く。
func _before_decide(catcher: Catcher) -> void:
	var player := _open(_doc(), {})
	player._process(3.0)
	_check(player._choice != null and not player._choice.is_decided(), "決める前：選択画面で止まる")
	catcher.keys.clear()
	_send_key(KEY_F5)
	_check(catcher.keys.has(KEY_F5), "決める前：F5 が戦略画面へ届く")
	var saved := _round_trip(_latest)
	_check(not saved.shot_clock.choices.has("route"), "決める前：保存に結果は入らない")
	player.free()
	var resumed := _open(_doc(), saved)
	_check(resumed._choice != null and not resumed._choice.is_decided() and resumed._stop_state.waiting, "決める前の保存：未選択で待つ")
	resumed._process(1.0)
	_check(resumed._stop_state.waiting and not resumed._choice.is_decided(), "決める前の保存：時間がたっても待ち続ける")
	_send_action("ui_accept")
	_check(resumed._choice.is_decided() and resumed._choice.selected == 0, "決める前の保存：読み戻した後に選べる")
	resumed._process(0.3)
	_check(is_equal_approx(resumed._clock, 4.0), "決める前の保存：選んだ後は北の目印へ")
	resumed._process(10.0)
	_check(resumed.flow.current_id == "north_end", "決める前の保存：北の結末へ")
	resumed.free()


# 2) 決めた直後（見た目の待ちの間、目印へ移る前）の保存：同じ決定のまま目印へ進む。
func _right_after_decide(catcher: Catcher) -> void:
	var player := _open(_doc(), {})
	player._process(3.0)
	_send_action("ui_accept")
	_check(player._choice.is_decided() and player._choice.selected == 0, "決めた直後：北に決まる")
	_check(_latest.shot_clock.choices.get("route") == "north", "決めた直後：すぐ知らせる状態に結果が入る")
	catcher.keys.clear()
	_send_key(KEY_F5)
	_check(catcher.keys.has(KEY_F5), "決めた直後：F5 が選択画面に吸われず戦略画面へ届く")
	_send_key(KEY_ENTER)
	_check(not catcher.keys.has(KEY_ENTER), "決めた直後：決定に使う Enter は選択画面で止める")
	_send_action("ui_down")
	_check(player._choice.selected == 0 and player._choice.cursor == 0, "決めた直後：矢印では動かない")
	player._process(0.1)
	_check(player._stop_state.waiting, "決めた直後：見た目の待ちの間は止まったまま")
	var saved := _round_trip(_latest)
	_check(saved.shot_clock.waiting and saved.shot_clock.choices.get("route") == "north"
		and saved.context.choice_results.get("route") == "north", "決めた直後の保存：待ちの中で北が入っている")
	player.free()

	var resumed := _open(_doc(), saved)
	_check(resumed._choice != null and resumed._choice.is_decided() and resumed._choice.selected == 0,
		"決めた直後の保存：決定済み（北）のまま戻る")
	_check(resumed._choice.cursor == 0, "決めた直後の保存：カーソルも決めた項目")
	_check(resumed._lines_read.filter(func(line: Dictionary) -> bool: return line.speaker == "選択").is_empty(),
		"決めた直後の保存：履歴に選んだ行を二重に足さない")
	_check(resumed.flow.context.choice_results.size() == 1 and resumed.flow.context.choice_results.route == "north",
		"決めた直後の保存：結果を記録し直さない")
	_send_action("ui_down")
	_send_action("ui_accept")
	_check(resumed._choice.selected == 0, "決めた直後の保存：選び直しは受けない")
	catcher.keys.clear()
	_send_key(KEY_F5)
	_check(catcher.keys.has(KEY_F5), "決めた直後の保存：読み戻した後も F5 が届く")
	resumed._process(0.5)
	_check(not resumed._stop_state.waiting and resumed._choice == null and resumed._clock >= 4.0,
		"決めた直後の保存：選び直さず北の目印へ進む")
	resumed._process(10.0)
	_check(resumed.flow.current_id == "north_end", "決めた直後の保存：北の結末へ")
	resumed.free()

	# 目印の名前を持たない古い形の保存（shot_stop_id なし）でも同じ決定で進む。
	var legacy := saved.duplicate(true)
	legacy.erase("shot_stop_id")
	legacy.erase("shot_stop_time")
	resumed = _open(_doc(), legacy)
	_check(resumed._choice != null and resumed._choice.is_decided(), "目印名のない保存：決定済みのまま戻る")
	resumed._process(0.5)
	resumed._process(10.0)
	_check(resumed.flow.current_id == "north_end", "目印名のない保存：北の結末へ")
	resumed.free()


# 3) 目印へ移った後の保存：従来どおり決定を保ち、選び直さない。
func _after_jump() -> void:
	var player := _open(_doc(), {})
	player._process(3.0)
	_send_action("ui_accept")
	player._process(0.5)
	_check(not player._stop_state.waiting and player._clock >= 4.0, "移った後：北の目印へ移った")
	var saved := _round_trip(_latest)
	player.free()
	var resumed := _open(_doc(), saved)
	_check(resumed._choice == null and not resumed._stop_state.waiting and resumed._clock >= 4.0, "移った後の保存：選択画面に戻らない")
	_check(resumed._stop_state.choices.get("route") == "north", "移った後の保存：決定を保つ")
	resumed._process(10.0)
	_check(resumed.flow.current_id == "north_end", "移った後の保存：北の結末へ")
	resumed.free()


# 4) 目印で戻って同じ選択画面にまた着いたとき（まだ選んでいない）の保存は、前の決定で進めない。
func _loop_back() -> void:
	var player := _open(_doc(true), {})
	player._process(3.0)
	_send_action("ui_accept")
	player._process(0.5)
	_check(not player._stop_state.waiting and is_equal_approx(player._clock, 1.0), "戻る：1秒の目印へ戻る")
	player._process(2.0)
	_check(player._choice != null and not player._choice.is_decided(), "戻る：同じ選択画面にまた止まり、選べる")
	_check(not player._stop_state.choices.has("route"), "戻る：待っている選択画面の結果は保存に残さない")
	_check(player.flow.context.choice_results.get("route") == "back", "戻る：物語が読む前の結果は残す")
	var saved := _round_trip(_latest)
	player.free()
	var resumed := _open(_doc(true), saved)
	_check(resumed._choice != null and not resumed._choice.is_decided() and resumed._stop_state.waiting,
		"戻って止まった所の保存：未選択で待つ（前の決定で勝手に進まない）")
	resumed._process(1.0)
	_check(resumed._stop_state.waiting, "戻って止まった所の保存：待ち続ける")
	resumed.free()


func _open(doc: Dictionary, previous: Dictionary) -> Control:
	var player := Player.new()
	root.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(doc, {}, previous), "試遊を開く")
	player.set_process(false)
	return player


# 保存ファイルと同じく JSON を通して戻す。
func _round_trip(state: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(state))
	return parsed if parsed is Dictionary else {}


func _send_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func _send_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	root.push_input(event)


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
