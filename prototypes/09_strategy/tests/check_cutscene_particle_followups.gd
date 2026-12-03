# 連鎖する粒の時刻と座標を、順逆移動と同じJSONを使って確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var _good := 0
var _bad := 0


func _initialize() -> void:
	var shot := _shot()
	_check(Cuts.validate(shot).is_empty(), "親と二種類の発生を設定できる")
	_check(_points(shot, "smoke", 0.499).is_empty(), "火花の寿命より前には煙が出ない")
	var smoke := _points(shot, "smoke", 0.5)
	_check(smoke.size() == 2 and _all_at(smoke, Vector2(150.0, 300.0)),
		"寿命に達した火花の位置で同時に二粒の煙が生まれる")
	_check(_all_at(_points(shot, "birth_light", 0.25), Vector2(100.0, 300.0)),
		"発生時は動き出す前の火花から別の粒が出る")
	_check(_all_at(_points(shot, "smoke", 0.75), Vector2(150.0, 285.0)),
		"煙自身の速さと方向が効き、子の帯の独立したX/Yを重ねない")
	_check(_points(shot, "ash", 0.999).is_empty() and _all_at(_points(shot, "ash", 1.0), Vector2(150.0, 270.0)),
		"煙が消えると同じ場所で次の粒を出す")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_points(saved, "ash", 1.17)
	_check(Cuts.validate(saved).is_empty() and _points(saved, "smoke", 0.5) == smoke,
		"JSONで再読込してから巻き戻しても、順方向と粒の並びや座標が一致")
	_check(_points(shot, "ash", 1.6).is_empty(), "最後の粒も寿命を過ぎると消える")
	var samples: Array[float] = []
	var frame := _frame(shot, "smoke", 0.75)
	Cuts.particle_points(frame, null, samples)
	_check(samples == [0.5, 0.5], "子へ見た目用の寿命の比率を渡せる")
	var before := _points(shot, "smoke", 0.5)
	shot.tracks[0].properties.x = 260.0
	_check(before != _points(shot, "smoke", 0.5) and _all_at(_points(shot, "smoke", 0.5), Vector2(310.0, 300.0)),
		"時刻を止めたまま親を選び直しても発生位置を更新する")
	_collision()
	_timing()
	_validation()
	print("粒子の連鎖　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad > 0))


func _collision() -> void:
	var shot := _shot()
	shot.tracks[0].emitter.colliders = [
		{"shape":"segment", "a":[130, 280], "b":[130, 320], "response":"remove", "restitution":1.0},
	]
	_check(_points(shot, "smoke", 0.29).is_empty() and _all_at(_points(shot, "smoke", 0.31), Vector2(130.0, 299.4)),
		"途中で消す壁では寿命を待たず、接触時刻と位置から煙が生まれる")
	var cropped := _shot()
	cropped.tracks[0].end = 0.35
	_check(_points(cropped, "smoke", 0.5).is_empty() and _points(cropped, "smoke", 0.65).is_empty(),
		"帯の編集境界では消滅の煙を生まない")
	var spaced := _shot()
	spaced.tracks[0].space = "battle"
	spaced.tracks[0].anchor = {"point":"川岸"}
	var frame := _frame(spaced, "smoke", 0.5)
	_check(frame.get("space") == "battle" and frame.get("anchor", {}) == {"point":"川岸"},
		"子と孫は親と同じ戦場地点を使う")


# 繰り返しの端と、発生帯の並びや不透明度を独立に確認する。
func _timing() -> void:
	var shot := _shot()
	var root: Dictionary = shot.tracks[0]
	root.start = 0.25
	root.emitter.burst_period = 15
	root.properties.x = 100.0
	_check(_points(shot, "smoke", 0.749).is_empty() and _all_at(_points(shot, "smoke", 0.75), Vector2(150.0, 300.0)),
		"遅らせた帯の先頭を一斉発生の0秒として扱う")
	_check(_points(shot, "smoke", 1.25).size() == 2,
		"元粒の寿命と周期が等しいときに、同じ刻みの煙を二重に出さない")
	var track: Dictionary = shot.tracks.pop_at(1)
	track.properties = {"opacity": 0.5}
	shot.tracks.push_front(track)
	var frame := _frame(shot, "smoke", 0.75)
	var first := Cuts.particle_points(frame)
	_check(first == Cuts.particle_points(frame) and first.size() == 2 and first[0].z == 0.5,
		"子の帯を親より上に並べても計算が動き、同じ下見を重ねても徐々に薄くならない")

func _validation() -> void:
	var shot := _shot()
	_check(not Cuts.split_track(shot, 0, 0.25, "right").problem.is_empty()
		and not Cuts.split_track(shot, 1, 0.25, "right").problem.is_empty(),
		"連鎖に使う帯の分割は元の参照を壊さない")
	shot.tracks[0].followup = {"parent":"ash", "on":"birth", "count":1}
	_check("循環" in Cuts.validate(shot), "離れた三本の循環を検出")
	shot.tracks[0].erase("followup")
	shot.tracks[1].followup.parent = "missing"
	_check(not Cuts.validate(shot).is_empty(), "参照先が消えた設定を拒否")
	shot.tracks[1].followup = {"parent":"smoke", "on":"birth", "count":2}
	_check("循環" in Cuts.validate(shot), "自己参照を拒否")
	shot = _shot()
	shot.tracks[1].followup.count = 1.5
	_check(not Cuts.validate(shot).is_empty(), "発生数は整数だけ")
	shot = _shot()
	shot.tracks.append(_track("last", {"parent":"ash", "on":"death", "count":1}))
	_check(Cuts.validate(shot).is_empty(), "三段の連鎖を設定できる")
	shot.tracks.append(_track("too_deep", {"parent":"last", "on":"death", "count":1}))
	_check("段" in Cuts.validate(shot), "深さの上限を適用前に返す")
	shot = _shot()
	shot.tracks[0].emitter.bursts = [[0, 256]]
	shot.tracks[1].followup.count = 8
	shot.tracks[3].followup.count = 8
	_check("上限" in Cuts.validate(shot) and _points(shot, "ash", 1.0).is_empty(),
		"粒数の上限を検出して妥当でない連鎖を実行しない")


func _shot() -> Dictionary:
	var spark := _track("spark", {})
	spark.emitter.merge({"continuous":false, "bursts":[[0, 1]], "angle":90.0, "speed":100.0}, true)
	spark.properties = {"x":100.0, "y":300.0}
	var smoke := _track("smoke", {"parent":"spark", "on":"death", "count":2})
	smoke.emitter.speed = 60.0
	var light := _track("birth_light", {"parent":"spark", "on":"birth", "count":1})
	var ash := _track("ash", {"parent":"smoke", "on":"death", "count":1})
	return {"duration":2.0, "tracks":[spark, smoke, light, ash]}


func _track(id: String, link: Dictionary) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.merged({"lifetime":0.5, "speed":0.0, "spread":0.0, "gravity":0.0}, true)
	var track := {"kind":"particle", "id":id, "start":0.0, "end":2.0, "emitter":emitter}
	if not link.is_empty():
		track.followup = link
	return track


func _frame(shot: Dictionary, id: String, at: float) -> Dictionary:
	for frame: Dictionary in Cuts.sample(shot, at).particles:
		if frame.id == id:
			return frame
	return {}


func _points(shot: Dictionary, id: String, at: float) -> PackedVector3Array:
	var frame := _frame(shot, id, at)
	return PackedVector3Array() if frame.is_empty() else Cuts.particle_points(frame)


func _all_at(points: PackedVector3Array, position: Vector2) -> bool:
	if points.is_empty():
		return false
	for point in points:
		if Vector2(point.x, point.y).distance_to(position) > 0.002:
			return false
	return true


func _check(ok: bool, description: String) -> void:
	if ok:
		_good += 1
	else:
		_bad += 1
		print("NG " + description)
