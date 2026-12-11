# 選択画面の帯（choice）段階B：止まる時刻・目印へ飛ぶ・e が戻らない・保存・Lua の choice_result を確かめる。
extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Play := preload("res://scripts/strategy/cutscene_choice_play.gd")
const Event := preload("res://scripts/strategy/scenario_event.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_stops()
	_jump()
	_saving()
	_play_helpers()
	_lua()
	print("選択画面の止まって選ぶ動き　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _item(id: String, goto := "", index := 0, count := 2) -> Dictionary:
	var item := Choice.default_item(index, count, id, id + "ラベル")
	item.goto = goto
	return item


func _band(id := "c1", start := 2.0, end := 2.5, items: Variant = null, props := {}) -> Dictionary:
	var list: Array = items if items != null else [_item("north", "北ルート"), _item("south")]
	return {"id": id, "kind": "choice", "layer": 1, "start": start, "end": end,
		"properties": props, "keys": {}, "items": list}


func _shot(tracks: Array, markers := []) -> Dictionary:
	var all: Array = [{"name": "北ルート", "time": 1.0, "kind": "label"}]
	all.append_array(markers)
	return {"duration": 6.0, "tracks": tracks, "markers": all}


func _stops() -> void:
	var stops := Clock.effective_stops(_shot([_band()]))
	_check(stops.size() == 1 and stops[0].choice == "c1" and stops[0].kind == "stop", "choice 帯の終わりに止まる印ができる")
	_check(is_equal_approx(float(stops[0].time), 2.5 - 0.000001), "止まる時刻は終わりの少し手前：%s" % stops[0].time)
	var short := Clock.choice_stop_time(_band("s", 1.0, 1.0 + 1.0 / 60.0))
	_check(absf(short - (1.0 + 1.0 / 60.0 - 0.000001)) < 1e-9, "長さの半分より手前にはならない")
	var same := Clock.effective_stops(_shot([_band()], [{"name": "ここ", "time": 2.5, "kind": "stop"}]))
	_check(same.size() == 1 and same[0].choice == "c1" and same[0].name == "ここ", "目印と 1/120 秒未満なら1回だけ止め、選択も残る")
	var apart := Clock.effective_stops(_shot([_band()], [{"name": "ここ", "time": 2.4, "kind": "stop"}]))
	_check(apart.size() == 2, "離れた目印は別の止まり")


func _state_at_choice(stops: PackedFloat64Array) -> Clock.State:
	var state := Clock.State.new()
	Clock.advance(state, stops, 6.0, 3.0)
	return state


func _jump() -> void:
	var shot := _shot([_band()])
	var stops := Clock.stop_times(shot)
	var state := _state_at_choice(stops)
	_check(state.waiting and is_equal_approx(state.t, 2.5 - 0.000001), "選択画面で時計が止まる")
	Clock.advance(state, stops, 6.0, 0.7)
	_check(state.waiting and state.e > 3.0 and is_equal_approx(state.waits[0], 0.7 + 0.5 - 0.000001), "止まっている間も e は進む")
	# goto 空：続きから
	var cont := _state_at_choice(stops)
	Clock.release(cont)
	Clock.advance(cont, stops, 6.0, 1.0)
	_check(not cont.waiting and cont.t > 2.5, "goto 空は止まった所から続く")
	# 後ろの目印へ飛ぶ（t=1.0）
	var before := state.e
	Clock.jump(state, stops, Clock.label_time(shot, "北ルート"))
	_check(is_equal_approx(state.t, 1.0) and not state.waiting and state.next_stop == 0, "後ろへ飛んで t が目印、次の止まりは先頭")
	_check(state.waits[0] == 0.0 and is_equal_approx(state.e, before) and state.shift > 0.0, "飛んでも e は戻らず、差が shift に残る")
	Clock.advance(state, stops, 6.0, 0.5)
	_check(state.e > before and is_equal_approx(state.t, 1.5), "飛んだ後も e は進み続ける")
	Clock.advance(state, stops, 6.0, 2.0)
	_check(state.waiting and state.next_stop == 0, "後ろへ飛ぶと同じ選択画面にもう一度止まる")
	# 前へ飛ぶ（目印が選択より後）
	var forward := _shot([_band()])
	forward.markers.append({"name": "先", "time": 4.0, "kind": "label"})
	var ahead := _state_at_choice(stops)
	Clock.jump(ahead, stops, Clock.label_time(forward, "先"))
	_check(is_equal_approx(ahead.t, 4.0) and ahead.next_stop == 1 and ahead.e >= 3.0, "前の目印へも飛べる")


func _saving() -> void:
	var shot := _shot([_band()])
	var stops := Clock.stop_times(shot)
	var state := _state_at_choice(stops)
	state.choices["route"] = "north"
	Clock.jump(state, stops, 1.0)
	var data := state.to_dict()
	var back := Clock.State.from_dict(JSON.parse_string(JSON.stringify(data)), 6.0)
	_check(back.shift == state.shift and back.choices == {"route": "north"} and back.to_dict() == data, "to_dict→from_dict で shift と choices が戻る")
	_check(Clock.State.from_dict({"t": 1.0}).choices.is_empty(), "古い保存は choices が空")


func _play_helpers() -> void:
	var track := _band("c1", 2.0, 2.5, [_item("a", "", 0, 3), _item("b", "", 1, 3), _item("c", "", 2, 3)], {"result_name": "route", "default_index": 2})
	_check(Play.open(track).cursor == 2, "初めのカーソルは default_index")
	_check(Play.result_name(track) == "route" and Play.result_name(_band()) == "c1", "結果の名前の既定は帯の id")
	var points := Play.centers(track, {"x": 0.0, "y": 0.0})
	_check(points.size() == 3 and points[0].y < points[1].y, "項目の中心が並ぶ")
	_check(Play.neighbor(points, 0, Vector2.DOWN) == 1 and Play.neighbor(points, 1, Vector2.UP) == 0, "矢印で一番近い項目へ")
	_check(Play.neighbor(points, 2, Vector2.DOWN) == 2 and Play.neighbor(points, 0, Vector2.LEFT) == 0, "向きに項目が無ければそのまま")
	_check(Play.item_at(track, {}, points[1]) == 1 and Play.item_at(track, {}, Vector2(5, 5)) == -1, "点の当たり")
	_check(Play.selected_seconds(track, 0) == 0.25, "選んだ見た目の秒数")


func _lua() -> void:
	var event := {"start": "scene", "nodes": [
		{"id": "scene", "kind": "shot", "shot": {"duration": 3.0, "tracks": []}, "next": "pick"},
		{"id": "pick", "kind": "branch", "lua": "return choice_result('route') == 'north' and choice_result('none') == nil",
			"yes": "north_end", "no": "other_end"},
		{"id": "north_end", "kind": "end", "text": "北"},
		{"id": "other_end", "kind": "end", "text": "他"}]}
	var play := Event.new()
	_check(play.start(event, {"choice_results": {"route": "north"}}) and play.next() and play.current().id == "north_end", "Lua で choice_result を読める")
	_check(play.start(event, {}) and play.next() and play.current().id == "other_end", "結果が無ければ nil")
	event.nodes[1].lua = "return choice_value() == ''"
	_check(play.start(event, {"choice_results": {"route": "north"}}) and play.next() and play.current().id == "north_end", "choice_value は変わらない")


func _check(ok: bool, description: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
