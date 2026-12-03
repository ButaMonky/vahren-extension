# 舞台の一部にかける波を、保存した帯と再生位置から毎回同じように求める。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const KIND := "region_distortion"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var first := _track("wave_z", 1.0, 4.0)
	var second := _track("wave_a", 2.0, 6.0)
	var old := {"id":"gray", "kind":"region_grayscale", "start":0.0, "end":6.0,
		"region":Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()}
	var shot := _shot([first, second, old])
	_check(Cuts.validate(shot).is_empty(), "波の帯を白黒の帯と同じ場面に保存できる")
	_check(Cuts.sample(shot, 0.9).get("distortion_regions", []).is_empty(),
		"帯が始まる前には画面を揺らさない")
	var start: Array = Cuts.sample(shot, 1.0).get("distortion_regions", [])
	_check(start.size() == 1 and start[0].offset == 0.0 and start[0].track == first and start[0].source == ""
		and start[0].pose == {"amount":12.0, "wavelength":80.0, "rate":0.7, "angle":0.0, "feather":24.0},
		"帯の開始時に既定値と舞台内の範囲を渡す")
	first.keys = {"amount":[[0.0, 12.0, "in"], [2.0, 44.0]],
		"rate":[[0.0, -1.0, "step"], [2.0, 1.0]]}
	second.properties = {"wavelength":45.0, "angle":-90.0, "feather":4.0}
	var sampled := Cuts.sample(shot, 2.0)
	var frame: Array = sampled.get("distortion_regions", [])
	_check(frame.size() == 2 and frame[0].id == "wave_z" and frame[1].id == "wave_a"
		and frame[0].offset == 1.0 and frame[1].offset == 0.0, "重なる帯は保存順と各帯の開始からの時間を保つ")
	_check(frame.size() == 2 and frame[0].pose.amount == 16.0 and frame[0].pose.rate == -1.0
		and frame[1].pose.wavelength == 45.0 and frame[1].pose.angle == -90.0 and frame[1].pose.feather == 4.0
		and sampled.grayscale_regions.size() == 1, "波の値にイージングを適用し、白黒も別に残す")
	var later: Array = Cuts.sample(shot, 3.0).get("distortion_regions", [])
	_check(later.size() == 2 and later[0].pose.amount == 44.0 and later[0].pose.rate == 1.0,
		"キーの時刻で波の速さを瞬時に切り替える")
	_check(frame.size() == 2 and Cuts.sample(shot, 2.0) == sampled, "巻き戻すと同じ波の値が返る")
	var end: Array = Cuts.sample(shot, 4.0).get("distortion_regions", [])
	_check(end.size() == 1 and end[0].id == "wave_a"
		and Cuts.sample(shot, 6.0).get("distortion_regions", []).size() == 1,
		"途中で終わる帯を外し、場面の最後まで続く帯を残す")
	first.enabled = false
	var disabled: Array = Cuts.sample(shot, 2.0).get("distortion_regions", [])
	_check(Cuts.validate(shot).is_empty() and disabled.size() == 1 and disabled[0].id == "wave_a",
		"無効にすると保存した帯とキーを保ち、波だけを外す")
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(shot))
	var reopened_frame: Array = Cuts.sample(reopened, 2.0).get("distortion_regions", [])
	_check(Cuts.validate(reopened).is_empty() and reopened_frame.size() == 1
		and reopened_frame[0].pose == disabled[0].pose and reopened_frame[0].track.region == disabled[0].track.region,
		"保存後も波の設定と範囲を再現する")
	_invalid()
	print("部分の波の計算　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _invalid() -> void:
	var track := _track("wave", 0.0, 6.0)
	var shot := _shot([track])
	track.enabled = 1
	_check(not Cuts.validate(shot).is_empty(), "表示設定に数値は使えない")
	track.erase("enabled")
	track.region.width = 0
	_check(not Cuts.validate(shot).is_empty(), "空の範囲は使えない")
	track.region = Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()
	track.properties = {"amount":96.0, "wavelength":8.0, "rate":-4.0, "angle":-360.0, "feather":256.0}
	_check(Cuts.validate(shot).is_empty(), "入力範囲の端の値をすべて使える")
	for key: String in ["amount", "wavelength", "rate", "angle", "feather"]:
		var rejected: Dictionary = {"amount":97.0, "wavelength":7.0, "rate":-4.1, "angle":361.0, "feather":257.0}
		track.properties = {key: rejected[key]}
		var rejects_property := not Cuts.validate(shot).is_empty()
		track.properties.clear()
		track.keys = {key: [[0.0, rejected[key]]]}
		_check(rejects_property and not Cuts.validate(shot).is_empty(), "%s の設定とキーの両方で範囲外を拒む" % key)
	track.keys.clear()
	track.properties = {"amount":INF}
	_check(not Cuts.validate(shot).is_empty(), "無限大の値を拒む")
	track.properties.clear()
	track.keys = {"amount":[[0.0, NAN]]}
	_check(not Cuts.validate(shot).is_empty(), "数でない値のキーを拒む")
	var tracks: Array = []
	for index in range(4):
		tracks.append(_track("wave_%d" % index, 0.0, 6.0))
	_check(Cuts.validate(_shot(tracks)).is_empty(), "一つの場面で波を4本まで使える")
	var nested := {"id":"nested", "kind":"composition", "start":0.0, "end":6.0,
		"shot":_shot(tracks.duplicate(true))}
	_check(Cuts.validate(_shot(tracks + [nested])).is_empty(), "入れ子の演出ごとに波の本数を調べる")
	var fifth := _track("fifth", 4.0, 6.0)
	fifth.enabled = false
	tracks.append(fifth)
	_check(not Cuts.validate(_shot(tracks)).is_empty(), "無効な帯も含めて波の5本目を拒む")


func _track(id: String, start: float, end: float) -> Dictionary:
	return {"id":id, "kind":KIND, "start":start, "end":end, "region":Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()}


func _shot(tracks: Array) -> Dictionary:
	return {"duration":6.0, "tracks":tracks}


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: ", label)
