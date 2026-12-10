# 親の停止・逆シークと、入れ子の再生範囲を一つの時計で確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	var child := {"duration": 4.0, "tracks": [{"id": "label", "kind": "caption", "start": 0.0,
		"end": 4.0, "run_during_wait": true, "keys": {"x": [[0.0, 0.0], [4.0, 400.0]]}}]}
	var track := {"id": "part", "kind": "composition", "start": 1.0, "end": 9.0,
		"shot": child, "source_in": 1.0, "loop": true, "loop_end": 3.0}
	var shot := {"duration": 10.0, "tracks": [track]}
	check(Cuts.validate(shot).is_empty(), "読み始めと折り返し点を指定できる")
	check(sample_time(shot, 1.0) == 1.0, "帯の頭は子の1秒目")
	check(sample_time(shot, 2.75) == 2.75 and sample_time(shot, 3.0) == 1.0, "周期の境界で折り返す")
	check(sample_time(shot, 7.5) == 1.5 and sample_time(shot, 2.5) == 2.5, "逆シークでも同じ時刻")
	check(sample_time(shot, 9.0) == -1.0, "親の帯が終われば消える")

	var clock := {"e": 6.75, "stops": PackedFloat64Array([2.0]), "waits": PackedFloat64Array([4.75])}
	check(sample_time(shot, 2.0, clock) == 2.0, "初期状態は親の停止に従う")
	track.run_during_wait = true
	check(sample_time(shot, 2.0, clock) == 2.75, "親が止まっても任意の区間を繰り返す")
	var canvas := Canvas.new()
	var rendered := canvas._sample_frame(shot, 2.0, [], [], false, true, false, true, clock)
	if check(rendered.children.size() == 1, "独立ループの帯を描画"):
		check(is_equal_approx(rendered.children[0].frame.pose.captions[0].pose.x, 275.0),
			"入れ子で待ち時間を重複して加えない")
	child.tracks.append({"id": "tone", "kind": "audio", "start": 0.0, "end": 4.0, "source": "tone.wav"})
	shot.tracks.append({"id": "root_tone", "kind": "audio", "start": 0.0, "end": 10.0, "source": "root.wav"})
	var sounds: Array = []
	clock.play_loops = true
	canvas._sample_frame(shot, 2.0, [], sounds, false, true, false, true, clock)
	check(sounds.size() == 1 and sounds[0].id == ["part", "tone"] and sounds[0].offset == 2.75,
		"待っている間は独立する子の音だけが進む")
	if not sounds.is_empty():
		check(sounds[0].offset - sounds[0].audio_clock == -4.0, "音声の基準時刻は本線ではなく経過時間")
	sounds.clear()
	clock.e = 6.85
	canvas._sample_frame(shot, 2.0, [], sounds, false, true, false, true, clock)
	check(sounds.size() == 1 and is_equal_approx(sounds[0].offset - sounds[0].audio_clock, -4.0),
		"待ち中の各フレームで音を頭出しし直さない")
	sounds.clear()
	clock.play_loops = false
	canvas._sample_frame(shot, 2.0, [], sounds, false, true, false, true, clock)
	check(sounds.is_empty(), "手動停止やスクラブでは独立ループも無音")
	shot.tracks.pop_back()
	child.tracks.pop_back()
	canvas.free()
	var split := Cuts.split_track(shot, 0, 5.5, "right")
	check(split.problem.is_empty() and sample_time(split.shot, 6.0) == sample_time(shot, 6.0),
		"分割してもループの区間と位相を引き継ぐ")
	track.loop_end = 1.0
	check(not Cuts.validate(shot).is_empty(), "逆転・長さ0のループを拒否する")
	track.loop_end = 5.0
	check(not Cuts.validate(shot).is_empty(), "元の演出を越える終了点を拒否する")
	track.loop = false
	track.erase("loop_end")
	check(sample_time(shot, 2.0, clock) == 2.0 and sample_time(shot, 4.0) == -1.0, "従来の一回再生を維持")
	print("入れ子の独立ループ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func sample_time(shot: Dictionary, at: float, clock := {}) -> float:
	var frames: Array = Cuts.sample(shot, at, false, null, clock).compositions
	return float(frames[0].time) if not frames.is_empty() else -1.0


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
