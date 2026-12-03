# 橋の崩落と鐘の合図を直接シークし、発生・寿命・繰り返しの境目を照合する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate()
	emitter.merge({"rate": 2, "lifetime": 0.25, "continuous": false,
		"bursts": [[0, 2], [10, 4], [11, 3]], "burst_period": 30}, true)
	var track := {"id": "bridge", "kind": "particle", "start": 1.0, "end": 4.0, "emitter": emitter,
		"keys": {"x": [[0.0, 10.0], [3.0, 310.0]]}}
	var shot := {"duration": 4.0, "tracks": [track]}
	_check(Cuts.validate(shot).is_empty(), "崩落の2コマと周期先頭の鐘を保存できる")
	var cache := Cuts.ParticleBirths.new()
	for pair in [[0, 2], [8, 0], [9.99, 0], [10, 4], [11, 7], [18, 3], [19, 0], [29.99, 0], [30, 2], [40, 4], [41, 7]]:
		var frame: Dictionary = Cuts.sample(shot, 1.0 + float(pair[0]) / 30.0).particles[0]
		_check(Cuts.particle_points(frame, cache).size() == pair[1], "帯の%.2fコマで%d個" % pair)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(shot))
	for at in [2.4, 1.4, 1.0, 2.4]:
		var sample: Dictionary = Cuts.sample(shot, at).particles[0]
		_check(Cuts.particle_points(sample, cache) == Cuts.particle_points(Cuts.sample(saved, at).particles[0]),
			"保存を読み戻した直接移動と前後シークが一致")
	var split := Cuts.split_track(shot, 0, 1.0 + 11.0 / 30.0, "second")
	if _check(split.problem.is_empty(), "一斉発生のコマで帯を分割できる"):
		for at in [1.32, 1.0 + 11.0 / 30.0, 1.42, 2.0]:
			var original: Dictionary = Cuts.sample(shot, at).particles[0]
			var divided: Dictionary = Cuts.sample(split.shot, at).particles[0]
			_check(Cuts.particle_points(original) == Cuts.particle_points(divided), "分割をまたいでも出生時刻と散り方が一致")
	var bell := Cuts.particle_points(Cuts.sample(shot, 2.0).particles[0])
	_check(bell.size() == 2 and is_equal_approx(bell[0].x, 110.0), "次の周期の鐘は移動した発生器の現在位置から出る")
	emitter.continuous = true
	_check(Cuts.particle_points(Cuts.sample(shot, 1.0).particles[0]).size() == 3, "連続発生と鐘を重ねる")
	emitter.continuous = false
	emitter.bursts = [[0, 256]]
	emitter.burst_period = 1
	_check(Cuts.particle_points(Cuts.sample(shot, 1.2).particles[0]).size() == 256, "複数周期が重なっても同時発生に上限")
	for bad in [[[0, 257]], [[0, 200], [1, 100]], [[0, -1]], [[0.5, 1]], [[1, 1]], [[0, 1], [0, 1]]]:
		emitter.bursts = bad
		_check(not Cuts.validate(shot).is_empty(), "個数・コマ・周期を外れた指定を拒否")
	emitter.erase("bursts")
	emitter.erase("burst_period")
	emitter.erase("continuous")
	_check(Cuts.particle_points(Cuts.sample(shot, 1.0).particles[0]).size() == 1, "従来の帯は毎秒の発生だけ")
	print("粒子の一斉発生　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
