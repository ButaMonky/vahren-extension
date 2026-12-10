# クリックを待つ演出で、粒が生まれたときの骨を確かめる。
extends "res://tests/check_cutscene_bone_emitter.gd"

const Clock := preload("res://scripts/strategy/cutscene_clock.gd")


func _initialize() -> void:
	_check_births(false, false)
	_check_births(false, true)
	_check_births(true, false)
	_check_births(true, true)
	_check_followups()
	_check_child_at_stop()
	print("クリック待ちと骨の発生点　成功 %d、失敗 %d" % [_pass, _fail])
	quit(int(_fail > 0))


# 台本1秒で2秒待つ。出生時刻0、1、2、3の粒を、二つの時計で見分ける。
func _fixture() -> Dictionary:
	var shot := _shot()
	shot.duration = 5.0
	var actor: Dictionary = shot.tracks[0]
	actor.end = 5.0
	actor.keys = {"x": [[0.0, 0.0], [5.0, 500.0]]}
	actor.properties = {"y": 100.0, "scale": 1.0}
	var particle: Dictionary = shot.tracks[1]
	particle.end = 5.0
	particle.bone_emitter.offset = [0.0, 0.0]
	particle.emitter.continuous = false
	particle.emitter.bursts = [[0, 1], [30, 1], [60, 1], [90, 1]]
	particle.emitter.speed = 0.0
	particle.emitter.lifetime = 4.0
	return shot


func _check_births(particle_runs: bool, portrait_runs: bool) -> void:
	var shot := _fixture()
	shot.tracks[0].run_during_wait = portrait_runs
	shot.tracks[1].run_during_wait = particle_runs
	var rig := _rig()
	var origins := Cuts.bone_origins(func(_path: String) -> Dictionary: return rig)
	var clock := {"e": 3.0, "stops": PackedFloat64Array([1.0]), "waits": PackedFloat64Array([2.0])}
	var paused: Dictionary = Cuts.sample(shot, 1.0, true, origins, clock).particles[0]
	var births := Cuts.particle_points(paused)
	var expected := [27, 127]
	if particle_runs:
		expected.append_array([227, 327] if portrait_runs else [127, 127])
	_check(_xs(births) == expected, "待ち中の出生、発生器 %s・立ち絵 %s" % [particle_runs, portrait_runs])
	clock.e = 3.25
	var resumed: Dictionary = Cuts.sample(shot, 1.25, true, origins, clock).particles[0]
	_check(is_same(paused.bone_origin, resumed.bone_origin)
		and _xs(Cuts.particle_points(resumed)) == expected, "再開後も既に出た四つの粒をずらさない")
	if not particle_runs:
		clock.e = 4.25
		var fresh: Dictionary = Cuts.sample(shot, 2.25, true, origins, clock).particles[0]
		var after := [27, 127, 427 if portrait_runs else 227]
		_check(_xs(Cuts.particle_points(fresh)) == after, "再開後の新しい粒は待ちを含んだ骨の動きに合う")
	clock.e = 1.0
	clock.waits = PackedFloat64Array([0.0])
	var rewind: Dictionary = Cuts.sample(shot, 1.0, true, origins, clock).particles[0]
	_check(_xs(Cuts.particle_points(rewind)) == [27, 127], "同じ台本位置へ戻すと到達時の二粒になる")


func _check_followups() -> void:
	var shot := _fixture()
	shot.tracks[0].run_during_wait = true
	shot.tracks[1].run_during_wait = true
	shot.tracks[1].emitter.lifetime = 1.0
	var child: Dictionary = shot.tracks[1].duplicate(true)
	child.id = "sparks"
	child.erase("bone_emitter")
	child.erase("run_during_wait")
	child.followup = {"parent": "mist", "on": "death", "count": 1}
	child.emitter.lifetime = 4.0
	child.keys = {"opacity": [[0.0, 0.0], [5.0, 1.0]]}
	shot.tracks.append(child)
	var rig := _rig()
	var origins := Cuts.bone_origins(func(_path: String) -> Dictionary: return rig)
	var clock := {"e": 3.1, "stops": PackedFloat64Array([1.0]), "waits": PackedFloat64Array([2.1])}
	var frames: Array = Cuts.sample(shot, 1.0, true, origins, clock).particles
	_check(_xs(Cuts.particle_points(frames[1])) == [27, 127, 227],
		"待ち中に親粒が消えた時点で子が出て、親の出生位置を引き継ぐ")
	_check(is_equal_approx(float(frames[1].pose.opacity), 0.62),
		"子の透明度のキーも、クリック待ち中に親と同じ時計で進む")
	var root: Dictionary = shot.tracks[1]
	root.end = 1.2
	root.emitter.rate = 120
	root.emitter.lifetime = 4.0
	root.emitter.continuous = true
	child.followup.count = 8
	_check(not Cuts.particle_followup_plan(shot).problem.is_empty(),
		"長い待ちで短い帯から出続ける粒も事前の上限検査に数える")


func _check_child_at_stop() -> void:
	var shot := _fixture()
	shot.tracks[0].run_during_wait = true
	var emitter: Dictionary = shot.tracks[1]
	emitter.start = 1.0
	emitter.run_during_wait = true
	var rig := _rig()
	var origins := Cuts.bone_origins(func(_path: String) -> Dictionary: return rig)
	var early := {"e": 1.0, "stops": PackedFloat64Array([1.0]), "waits": PackedFloat64Array([0.0])}
	var later := {"e": 2.0, "stops": PackedFloat64Array([1.0]), "waits": PackedFloat64Array([1.0])}
	var early_points := Cuts.particle_points(Cuts.sample(shot, 1.0, true, origins, early).particles[0])
	var later_points := Cuts.particle_points(Cuts.sample(shot, 1.0, true, origins, later).particles[0])
	_check(_xs(early_points) == [127] and _xs(later_points) == [127],
		"停止位置でちょうど始まる帯の最初の粒は到着時の骨を覚える")


func _xs(points: PackedVector3Array) -> Array:
	var result := []
	for point in points:
		result.append(roundi(point.x))
	return result
