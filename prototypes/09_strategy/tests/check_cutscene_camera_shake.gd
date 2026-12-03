# 揺れを時刻ごとに照合し、カメラ経路との独立性と帯の分割を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const KIND := "camera_shake"
var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := {"id": "path", "kind": "camera", "start": 0.0, "end": 4.0,
		"keys": {"x": [[0.0, 960.0], [4.0, 1120.0]], "zoom": [[0.0, 1.0], [4.0, 1.8]]}}
	var legacy := {"duration": 4.0, "tracks": [camera]}
	var old := Cuts.sample(legacy, 1.0)
	_check(old.camera == {"x": 1000.0, "y": 540.0, "zoom": 1.2} and not old.has(KIND),
		"従来のカメラの位置・拡大と保存結果")
	var impact_a := _track("rumble_a", 0.5, 2.5, 40.0, 5.0, 50.0)
	var impact_b := _track("rumble_b", 0.8, 2.9, 20.0, 3.0, 0.0)
	var both := {"duration": 4.0, "tracks": [camera, impact_a, impact_b]}
	if _check(Cuts.validate(both).is_empty(), "独立した揺れ帯をカメラ経路と複数使える"):
		_shakes(legacy, both, impact_a, impact_b)
		_split(both)
		_validate_settings(impact_a)
	print("check_cutscene_camera_shake: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


func _shakes(legacy: Dictionary, both: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var at := 1.26
	var single_a := {"duration": 4.0, "tracks": [a]}
	var single_b := {"duration": 4.0, "tracks": [b]}
	var first := _offset(single_a, at)
	var second := _offset(single_b, at)
	var now := Cuts.sample(both, at)
	_check(first.length() > 0.1 and second.length() > 0.1 and now[KIND].is_equal_approx(first + second),
		"同時の揺れを足し合わせる")
	_check(now.camera == Cuts.sample(legacy, at).camera, "元のカメラ経路の値は同じ")
	_check(_offset(single_a, 0.48) == Vector2.ZERO and _offset(single_a, 0.5) == Vector2.ZERO
		and _offset(single_a, 2.5) == Vector2.ZERO and Cuts.sample(both, 3.1) == Cuts.sample(legacy, 3.1),
		"区間の外では元の表示に戻り、開始と終了の境界も変位ゼロ")
	var saved := _offset(both, at)
	_offset(both, 2.31)
	_offset(both, 0.61)
	_check(saved == _offset(both, at) and saved == _offset(JSON.parse_string(JSON.stringify(both)), at),
		"逆シークとJSONの再読込後の変位が一致")
	var strong := single_a.duplicate(true)
	strong.tracks[0].shake.strength = 80.0
	_check(_offset(strong, at).is_equal_approx(first * 2.0) and _offset(strong, at).length() <= 80.0,
		"強さの変更は変位に比例し、指定の幅を超えない")
	var fast := single_a.duplicate(true)
	fast.tracks[0].shake.frequency = 8.0
	_check(not _offset(fast, at).is_equal_approx(first), "速さを変えると同じ時刻の位置も変わる")
	var decay := single_a.duplicate(true)
	var steady := single_a.duplicate(true)
	decay.tracks[0].shake.decay = 100.0
	steady.tracks[0].shake.decay = 0.0
	var t := 1.4
	var ratio := 1.0 - (t - float(a.start)) / (float(a.end) - float(a.start))
	_check(_offset(decay, t).is_equal_approx(_offset(steady, t) * ratio), "減衰は帯の経過に応じて振幅を下げる")
	var quiet := single_a.duplicate(true)
	quiet.tracks[0].shake.strength = 0.0
	_check(_offset(quiet, at) == Vector2.ZERO, "強さ0は全時刻で変位なし")


func _split(original: Dictionary) -> void:
	var at := 1.4
	var split := Cuts.split_track(original, 1, at, "right")
	if not _check(split.problem.is_empty(), "揺れ帯は既存の分割操作を使える"):
		return
	var matches_points := true
	for point: float in [0.51, 0.90, 1.29, 1.40, 1.401, 2.10, 2.499, 2.7, 3.0]:
		matches_points = matches_points and _offset(split.shot, point) == _offset(original, point)
	_check(matches_points, "分割の前後で位相と減衰が変わらず、境界の表示も一致")


func _validate_settings(track: Dictionary) -> void:
	for key: String in ["strength", "frequency", "decay"]:
		var unsafe := track.duplicate(true)
		unsafe.shake[key] = NAN
		_check(not Cuts.validate({"duration": 4.0, "tracks": [unsafe]}).is_empty(),
			"有限値以外を拒む " + key)
	for key: String in ["strength", "frequency", "decay"]:
		var unsafe := track.duplicate(true)
		unsafe.shake[key] = -4.0
		_check(not Cuts.validate({"duration": 4.0, "tracks": [unsafe]}).is_empty(),
			"範囲外を拒む " + key)


func _track(id: String, start: float, end: float, strength: float, rate: float, decay: float) -> Dictionary:
	return {"id": id, "kind": KIND, "start": start, "end": end,
		"shake": {"strength": strength, "frequency": rate, "decay": decay}}


func _offset(shot: Dictionary, at: float) -> Vector2:
	return Cuts.sample(shot, at).get(KIND, Vector2.ZERO)


func _check(ok: bool, label: String) -> bool:
	if ok:
		good += 1
	else:
		bad += 1
		printerr("NG " + label)
	return ok
