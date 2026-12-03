# 定位の既定値・キー・イージング・分割後の時刻を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var audio := {"id": "fx", "kind": "audio", "start": 0.0, "end": 4.0,
		"source": "fx.wav", "properties": {"volume": 0.7}}
	var shot := {"duration": 4.0, "tracks": [audio]}
	var old: Dictionary = Cuts.sample(shot, 0.5).audio[0].pose
	_check(Cuts.validate(shot).is_empty() and old.get("pan") == 0.0 and old.volume == 0.7,
		"定位のない旧音声の音量と中央定位")
	audio.properties.pan = -100.0
	_check(Cuts.validate(shot).is_empty() and _pan(shot, 1.0) == -100.0, "左端の基本値を使える")
	audio.properties.pan = 100.0
	_check(Cuts.validate(shot).is_empty() and _pan(shot, 1.0) == 100.0, "右端の基本値を使える")
	for invalid: Variant in [-100.01, 100.01, NAN, INF, "25", true]:
		audio.properties.pan = invalid
		_check(not Cuts.validate(shot).is_empty(), "不正な基本値を拒む " + str(invalid))
		audio.properties.pan = 0.0
		audio.keys = {"pan": [[0.0, invalid]]}
		_check(not Cuts.validate(shot).is_empty(), "不正なキー値を拒む " + str(invalid))
	audio.keys = {"pan": [[0.0, -100.0, "in"], [2.0, 100.0, "step"], [3.0, 0.0]]}
	if _check(Cuts.validate(shot).is_empty(), "定位のキーを保存できる"):
		_check(_pan(shot, 0.0) == -100.0 and _pan(shot, 1.0) == -75.0 and _pan(shot, 2.0) == 100.0,
			"加速曲線に従って左右の位置を求める")
		_check(_pan(shot, 2.5) == 100.0 and _pan(shot, 3.0) == 0.0 and _pan(shot, 1.0) == -75.0,
			"段差のキーと逆シークで以前と同じ定位になる")
		var divided := Cuts.split_track(shot, 0, 1.25, "fx_right")
		if _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(),
				"定位のキーを持つ音声帯を分割できる"):
			for t: float in [0.7, 1.25, 1.75, 2.0, 2.5, 3.0]:
				var original: Dictionary = Cuts.sample(shot, t).audio[0]
				var split: Dictionary = Cuts.sample(divided.shot, t).audio[0]
				_check(original.pose == split.pose and original.offset == split.offset,
					"分割前後で時刻 %s の定位・音量・素材時刻が同じ" % t)
	print("check_cutscene_audio_pan: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


# 音声が一つだけ見える試験時刻で現在の定位を取る。
func _pan(shot: Dictionary, at: float) -> float:
	return Cuts.sample(shot, at).audio[0].pose.get("pan", NAN)


func _check(ok: bool, label: String) -> bool:
	if ok:
		good += 1
	else:
		bad += 1
		printerr("NG ", label)
	return ok
