extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var failures := 0
var passes := 0


func _initialize() -> void:
	var stop := PackedFloat64Array([0.0, 3.5, 5.0])
	var state := Clock.State.new()
	Clock.advance(state, stop, 5.0, 0.75)
	check(state.waiting and state.t == 0.0 and state.e == 0.75, "先頭の区切りで余りを待つ")
	Clock.release(state)
	Clock.advance(state, stop, 5.0, 10.0)
	check(state.waiting and state.t == 3.5 and is_equal_approx(state.waits[1], 6.5), "大きいdeltaは次の区切りを飛ばさない")
	Clock.advance(state, stop, 5.0, 1.0)
	check(is_equal_approx(state.e, Clock.elapsed_at(stop, state.waits, state.t)), "止まっても経過時間は進む")
	Clock.release(state)
	Clock.advance(state, stop, 5.0, 2.0)
	check(state.waiting and not state.finished and state.t == 5.0, "最後にも区切りを置ける")
	var resumed := Clock.State.from_dict(state.to_dict(), 5.0)
	check(resumed.to_dict() == state.to_dict(), "保存と再開で状態を保つ")
	Clock.release(resumed)
	check(resumed.finished and not resumed.waiting, "最後のクリックで終了する")
	Clock.advance(resumed, stop, 5.0, 2.0)
	check(resumed.e == state.e, "終了後に経過時間を増やさない")
	var linear := Clock.State.new()
	for i in 12:
		Clock.advance(linear, PackedFloat64Array(), 3.0, 0.4)
	check(linear.finished and linear.t == 3.0 and linear.e == linear.t, "区切りのない従来の再生")
	var shot := {"duration": 5.0, "tracks": [], "markers": [
		{"time": 5.0, "name": "終わり", "kind": "stop"},
		{"time": 1.0, "name": "見出し"},
		{"time": 1.0, "name": "待ち", "kind": "stop", "preview_wait": 0.0}]}
	check(Cuts.validate(shot).is_empty() and Clock.stop_times(shot) == PackedFloat64Array([1.0, 5.0])
		and Clock.label_time(shot, "見出し") == 1.0 and Clock.label_time(shot, "待ち") == -1.0,
		"古い目印、同時刻のラベル、区切りの順")
	var preview := Clock.preview_at(Clock.stop_times(shot), PackedFloat64Array([2.0, 1.0]), 5.0, 4.0)
	check(preview.e == 6.0 and preview.next_stop == 1 and not preview.waiting, "下見で巻き戻すと通った区切りの待ちを再計算する")
	shot.markers[2].preview_wait = "bad"
	check(not Cuts.validate(shot).is_empty(), "待ち秒数の誤りを案内する")
	shot.markers[2].preview_wait = 2.0
	shot.markers[2].kind = "bad"
	check(not Cuts.validate(shot).is_empty(), "目印の種類の誤りを案内する")
	shot.markers[2].kind = "stop"
	shot.markers[0].time = 1.0
	check(not Cuts.validate(shot).is_empty(), "同時刻の停止は一つ")
	print("演出の時計　成功 %d、失敗 %d" % [passes, failures])
	quit(int(failures > 0))


func check(ok: bool, description: String) -> void:
	if ok:
		passes += 1
	else:
		failures += 1
		print("NG: " + description)
