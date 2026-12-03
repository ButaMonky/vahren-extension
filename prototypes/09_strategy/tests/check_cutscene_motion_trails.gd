# 過去の姿勢と親の帯の時刻を直接評価し、保存と再シークで同じ結果を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var _pass := 0
var _fail := 0


func _initialize() -> void:
	var track := _portrait()
	var shot := {"duration":2.0, "tracks":[track]}
	_check(Cuts.validate(shot).is_empty(), "立ち絵に残像を設定できる")
	var before := _portrait_at(shot, 0.3)
	_check(before.get("trails", []).is_empty(), "帯より前の姿勢を出さない")
	var now := _portrait_at(shot, 0.85)
	var traces: Array = now.get("trails", [])
	_check(traces.size() == 3, "0.15秒間隔で3本の過去の姿勢を取る")
	if traces.size() == 3:
		_check(is_equal_approx(traces[0].offset, 0.15) and is_equal_approx(traces[2].offset, 0.45)
			and is_equal_approx(traces[0].pose.x, 230.0) and is_equal_approx(traces[2].pose.x, 290.0),
			"古い順で各時刻の位置を評価")
		_check(is_equal_approx(traces[0].trail_fade, 0.2) and is_equal_approx(traces[2].trail_fade, 0.6),
			"新しい姿勢ほど濃く、近い本に設定した透明度を使う")
		_check(traces[0].mask.x < traces[2].mask.x and traces[0].pose.opacity < traces[2].pose.opacity,
			"マスクと元の不透明度も各時刻のキーで評価")
		_check(traces[0].pose.clip == "idle" and traces[2].pose.clip == "thrust"
			and is_equal_approx(traces[2].pose.clip_offset, 0.05), "動き切り替えより後は動きの先頭から姿勢を求める")
	var clone: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_portrait_at(clone, 1.6)
	var back := _portrait_at(clone, 0.85)
	_check(Cuts.validate(clone).is_empty() and _picture_values(now) == _picture_values(back),
		"保存して開き直した作品を先から戻しても、順番と描画値が一致")
	_check(_portrait_at(shot, 0.85).has("trails") and _portrait_at(shot, 1.85).is_empty(),
		"途中だけに残像を表示し、帯を終えると消える")
	var split := Cuts.split_track(shot, 0, 0.8, "right")
	var split_now := _portrait_at(split.shot, 0.85) if split.problem.is_empty() else {}
	_check(not split_now.is_empty() and _picture_values(now) == _picture_values(split_now),
		"分割を挟んでも元の帯と同じ過去の姿勢になる")
	_composition()
	_validation()
	print("演出の残像　成功 %d、失敗 %d" % [_pass, _fail])
	quit(int(_fail > 0))


func _composition() -> void:
	var child := {"duration":3.0, "tracks":[_portrait()]}
	var track := {"id":"scene", "kind":"composition", "start":0.25, "end":2.0, "source_in":0.3, "shot":child,
		"trail":{"count":2, "interval":0.2, "opacity":0.5}, "keys":{"x":[[0.0, 960.0], [1.0, 1260.0]]}}
	var shot := {"duration":2.5, "tracks":[track]}
	var frame: Dictionary = Cuts.sample(shot, 0.85).compositions[0]
	var ghosts: Array = frame.get("trails", [])
	_check(Cuts.validate(shot).is_empty() and ghosts.size() == 2, "入れ子にも残像を設定できる")
	if ghosts.size() == 2:
		_check(is_equal_approx(ghosts[0].time, 0.5) and is_equal_approx(ghosts[1].time, 0.7)
			and is_equal_approx(frame.time, 0.9), "それぞれの過去に素材の開始位置も足す")
		_check(is_equal_approx(ghosts[0].opacity, 0.25) and is_equal_approx(ghosts[1].opacity, 0.5)
			and ghosts[0].placement.origin.x < ghosts[1].placement.origin.x,
			"元の帯の拡縮・位置と透明度をそれぞれの時刻で使う")


func _validation() -> void:
	var base := _portrait()
	var shot := {"duration":2.0, "tracks":[base]}
	for bad: Variant in [{"count":1.5, "interval":0.1, "opacity":0.5}, {"count":5, "interval":0.1, "opacity":0.5},
			{"count":2, "interval":0.0, "opacity":0.5}, {"count":2, "interval":NAN, "opacity":0.5},
			{"count":2, "interval":0.1, "opacity":1.01}, 2]:
		base.trail = bad
		_check(not Cuts.validate(shot).is_empty(), "型や範囲の不正な指定を拒否")
	base.trail = {"count":0, "interval":0.15, "opacity":0.45}
	var off := Cuts.sample(shot, 0.85)
	base.erase("trail")
	_check(off == Cuts.sample(shot, 0.85), "残像0の作品と旧作品の描画データが同じ")
	base.trail = {"count":4, "interval":0.1, "opacity":0.8}
	for i in 3:
		var another := base.duplicate(true)
		another.id = "dancer%d" % i
		shot.tracks.append(another)
	_check("上限" in Cuts.validate(shot), "1場面の残像の合計上限を確認する")


func _portrait() -> Dictionary:
	return {"id":"actor", "kind":"portrait", "start":0.25, "end":1.75, "source":"trial.json",
		"trail":{"count":3, "interval":0.15, "opacity":0.6}, "mask":{"kind":"rectangle"},
		"keys":{"x":[[0.0, 200.0], [1.0, 400.0]], "opacity":[[0.0, 0.25], [1.0, 0.75]],
			"clip":[[0.0, "idle"], [0.4, "thrust"]], "mask_x":[[0.0, 320.0], [1.0, 620.0]]}}


func _portrait_at(shot: Dictionary, seconds: float) -> Dictionary:
	var portraits: Array = Cuts.sample(shot, seconds).portraits
	return {} if portraits.is_empty() else portraits[0]


func _picture_values(frame: Dictionary) -> Array:
	var result := [frame.get("pose"), frame.get("mask")]
	for ghost: Dictionary in frame.get("trails", []):
		result.append([ghost.pose, ghost.mask, ghost.offset, ghost.trail_fade])
	return result


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("NG " + label)
