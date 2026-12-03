# 舞台の一部の発光を、帯の位置とキーだけから求める。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const KIND := "region_glow"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var first := _track("near", 1.0, 4.0)
	var second := _track("distant", 2.0, 6.0)
	var ripple := {"id":"ripple", "kind":"region_distortion", "start":0.0, "end":6.0,
		"region":Cuts.DISTORTION_DEFAULT_RECT.duplicate()}
	var shot := _shot([first, second, ripple])
	if _check(Cuts.validate(shot).is_empty(), "発光の帯をゆがみの帯と同じ場面に保存できる"):
		_sample_phases(shot, first, second)
		_invalid()
	print("部分の発光の計算　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _sample_phases(shot: Dictionary, first: Dictionary, second: Dictionary) -> void:
	_check(Cuts.sample(shot, -5.0).glow_regions.is_empty() and Cuts.sample(shot, 0.999).glow_regions.is_empty(),
		"帯が始まる前には光らない")
	var start: Array = Cuts.sample(shot, 1.0).glow_regions
	_check(start.size() == 1 and start[0].offset == 0.0 and start[0].track == first and start[0].source == ""
		and start[0].pose == {"strength":100.0, "radius":24.0, "threshold":65.0, "feather":16.0},
		"開始時に既定値と保存した範囲を使う")
	first.keys = {"strength":[[0.0, 100.0, "in"], [2.0, 300.0]],
		"threshold":[[0.0, 80.0, "step"], [2.0, 40.0]]}
	second.properties = {"radius":45.0, "feather":4.0}
	second.region = {"x":199.0, "y":170.0, "width":7.0, "height":3.0}
	var sampled := Cuts.sample(shot, 2.0)
	var frames: Array = sampled.glow_regions
	_check(frames.size() == 2 and frames[0].id == "near" and frames[1].id == "distant"
		and frames[0].offset == 1.0 and frames[1].offset == 0.0,
		"重なる帯は保存順に、帯ごとの開始からの時間を持つ")
	_check(frames[0].pose.strength == 125.0 and frames[0].pose.threshold == 80.0
		and frames[1].pose.radius == 45.0 and frames[1].pose.feather == 4.0
		and frames[1].track.region == second.region and sampled.distortion_regions.size() == 1,
		"強さのイージングと各範囲を使い、既存のゆがみは別に残す")
	var later: Array = Cuts.sample(shot, 3.0).glow_regions
	_check(later[0].pose.strength == 300.0 and later[0].pose.threshold == 40.0,
		"キーの位置でしきい値を瞬時に切り替える")
	_check(Cuts.sample(shot, 2.0) == sampled, "巻き戻しても同じ時刻には同じ値を使う")
	var end: Array = Cuts.sample(shot, 4.0).glow_regions
	_check(end.size() == 1 and end[0].id == "distant" and Cuts.sample(shot, 6.0).glow_regions.size() == 1,
		"途中で終わる帯を外し、場面の終わりまで続く帯は最後の時刻にも出す")
	first.enabled = false
	var disabled: Array = Cuts.sample(shot, 2.0).glow_regions
	_check(Cuts.validate(shot).is_empty() and disabled.size() == 1 and disabled[0].id == "distant"
		and first.keys.strength.size() == 2, "無効にしても帯のキーを保つ")
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(shot))
	var reopened_frames: Array = Cuts.sample(reopened, 2.0).glow_regions
	_check(Cuts.validate(reopened).is_empty() and reopened_frames.size() == 1
		and reopened_frames[0].pose == disabled[0].pose and reopened_frames[0].track.region == disabled[0].track.region,
		"データを開き直しても発光の範囲と値を再現する")


func _invalid() -> void:
	var track := _track("light", 0.0, 6.0)
	var shot := _shot([track])
	track.enabled = 1
	_check(not Cuts.validate(shot).is_empty(), "表示設定は真偽値だけを受け付ける")
	track.erase("enabled")
	track.region.width = 0.0
	_check(not Cuts.validate(shot).is_empty(), "空の発光範囲を拒む")
	track.region = Cuts.DISTORTION_DEFAULT_RECT.duplicate()
	track.properties = {"strength":300.0, "radius":1.0, "threshold":100.0, "feather":256.0}
	_check(Cuts.validate(shot).is_empty(), "上限・下限の値と100%を超える強さを使える")
	var invalid: Dictionary = {"strength":301.0, "radius":0.0, "threshold":101.0, "feather":-0.1}
	for key: String in invalid:
		track.properties = {key: invalid[key]}
		var rejects_property := not Cuts.validate(shot).is_empty()
		track.properties.clear()
		track.keys = {key: [[0.0, invalid[key]]]}
		_check(rejects_property and not Cuts.validate(shot).is_empty(), "%s の設定とキーの両方で範囲外を拒む" % key)
	track.keys.clear()
	track.properties = {"strength":INF}
	_check(not Cuts.validate(shot).is_empty(), "無限大の値を拒む")
	track.properties = {"threshold": "65"}
	_check(not Cuts.validate(shot).is_empty(), "数値を表す文字を数値として扱わない")
	track.properties.clear()
	track.keys = {"strength":[[0.0, NAN]]}
	_check(not Cuts.validate(shot).is_empty(), "数でない値のキーを拒む")
	var tracks: Array = []
	for index in range(4):
		tracks.append(_track("light_%d" % index, 0.0, 6.0))
	_check(Cuts.validate(_shot(tracks)).is_empty(), "一つの場面で発光を4本使える")
	var nested := {"id":"nested", "kind":"composition", "start":0.0, "end":6.0,
		"shot":_shot(tracks.duplicate(true))}
	var grouped := _shot(tracks + [nested])
	var composition: Array = Cuts.sample(grouped, 3.0).compositions
	_check(Cuts.validate(grouped).is_empty() and composition.size() == 1
		and Cuts.sample(composition[0].shot, composition[0].time).glow_regions.size() == 4,
		"入れ子の場面ごとに発光の本数を調べ、同じ形で再生する")
	var fifth := _track("fifth", 4.0, 6.0)
	fifth.enabled = false
	tracks.append(fifth)
	_check(not Cuts.validate(_shot(tracks)).is_empty(), "無効な帯も含めて発光の5本目を拒む")
	var gray := {"id":"gray", "kind":"region_grayscale", "start":0.0, "end":6.0,
		"region":Cuts.GRAYSCALE_DEFAULT_RECT.duplicate(), "properties":{"strength":101.0}}
	_check(not Cuts.validate(_shot([gray])).is_empty(), "既存の白黒には従来どおり100%の上限がある")


func _track(id: String, start: float, end: float) -> Dictionary:
	return {"id":id, "kind":KIND, "start":start, "end":end, "region":Cuts.DISTORTION_DEFAULT_RECT.duplicate()}


func _shot(tracks: Array) -> Dictionary:
	return {"duration":6.0, "tracks":tracks}


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: ", label)
	return ok
