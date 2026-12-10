extends SceneTree

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Motion := preload("res://scripts/strategy/cutscene_motion.gd")

const Player := preload("res://scripts/strategy/scenario_event_view.gd")

var latest := {}
var passed := 0
var failed := 0


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok


func done(title: String) -> void:
	print("%s　成功 %d、失敗 %d" % [title, passed, failed])
	quit(int(failed > 0))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stops := PackedFloat64Array([3.0])
	var wait := Clock.State.new()
	Clock.advance(wait, stops, 12.0, 8.0)
	var active := {"id": "active", "kind": "portrait", "start": 0.0, "end": 12.0,
		"run_during_wait": true, "keys": {"rotation": [[0.0, 0.0, "rate", {"rate": 90.0, "unit": "second"}]]}}
	var still := active.duplicate(true)
	still.id = "still"
	still.erase("run_during_wait")
	var shot := {"duration": 12.0, "tracks": [active, still]}
	var clock := {"e": wait.e, "stops": stops, "waits": wait.waits}
	var sample := Cuts.sample(shot, wait.t, false, null, clock)
	check(wait.t == 3.0 and wait.waiting and sample.portraits[0].pose.rotation == 720.0, "3秒で5秒待つ間、450度進む")
	check(sample.portraits[1].pose.rotation == 270.0, "チェックのない帯は停止")
	check(Cuts.sample(shot, wait.t).portraits[0].pose.rotation == 270.0, "clockを渡さない場合は本線の時刻")

	var resumed := Clock.State.from_dict(wait.to_dict(), 12.0)
	var resumed_clock := {"e": resumed.e, "stops": stops, "waits": resumed.waits}
	check(Cuts.sample(shot, resumed.t, false, null, resumed_clock) == sample, "途中の保存から同じ角度で再開")
	Clock.release(wait)
	Clock.advance(wait, stops, 12.0, 1.0)
	clock.e = wait.e
	check(Cuts.sample(shot, wait.t, false, null, clock).portraits[0].pose.rotation == 810.0, "解除後も5秒先で続ける")
	var late := active.duplicate(true)
	late.start = 4.0
	check(Motion.key_time(late, 4.0, clock) == 4.0, "帯が映るより前の待ちは持ち越さない")
	late.start = 3.0
	check(Motion.key_time(late, 3.0, resumed_clock) == 3.0, "待ちと同時に始まる帯はその待ちを持ち越さない")
	active.end = 5.0
	check(Cuts.sample(shot, 5.1, false, null, clock).portraits.size() == 1, "可視範囲は本線の時刻")
	active.end = 12.0

	var parent := {"duration": 12.0, "tracks": [{"id": "child", "kind": "composition", "start": 2.0,
		"end": 11.0, "source_in": 0.25, "shot": shot}]}
	var canvas := Canvas.new()
	var frame := canvas._sample_frame(parent, 3.0, [], [], false, true, true, false, resumed_clock)
	if check(frame.children.size() == 1, "親の時刻で入れ子のシーンが見える"):
		var child: Dictionary = frame.children[0]
		var drawing: Dictionary = child.get("frame", {})
		check(not drawing.is_empty() and is_equal_approx(drawing.pose.portraits[0].pose.rotation, 562.5),
			"素材を途中から使う入れ子の帯も待ち時間だけ進む")
	canvas.free()
	_play_and_resume(shot)
	done("クリック待ち中の演出")


func _play_and_resume(shot: Dictionary) -> void:
	shot.markers = [{"time": 3.0, "name": "始まりの合図", "kind": "stop"}]
	for portrait: Dictionary in shot.tracks:
		portrait.source = "fixture.png"
	var doc := {"id": "wait_motion", "name": "待ちの試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "おわり"}]}
	var player := Player.new()
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): latest = state)
	if check(player.begin(doc, {}), "試遊から演出を開始"):
		player.set_process(false)
		player._process(8.0)
		check(_player_rotation(player, 0) == 720.0 and _player_rotation(player, 1) == 270.0,
			"試遊で待ち中に指定した帯だけ動く")
	var saved := latest.duplicate(true)
	player.free()
	player = Player.new()
	root.add_child(player)
	if check(player.begin(doc, {}, saved), "試遊を保存した状態から再開"):
		player.set_process(false)
		check(_player_rotation(player, 0) == 720.0 and _player_rotation(player, 1) == 270.0,
			"読み直した試遊の角度が保存した時点と同じ")
		player._continue_shot()
		player._process(1.0)
		check(_player_rotation(player, 0) == 810.0 and _player_rotation(player, 1) == 360.0,
			"クリック待ちを解き、それぞれが進んだ位置から動く")
	player.free()


func _player_rotation(player: Control, index: int) -> float:
	var surfaces: Array = player._canvas._pose.get("portraits", [])
	return float(surfaces[index].pose.rotation) if index < surfaces.size() else -1.0
