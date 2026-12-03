# 粒ごとの初速と寿命を数値で、順逆の再評価とキャッシュの両方で確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
var _good := 0
var _bad := 0


func _initialize() -> void:
	var emitter: Dictionary = Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 12]], "rate": 6, "lifetime": 1.0,
		"angle": 90.0, "spread": 0.0, "speed": 100.0, "gravity": 0.0, "seed": 171}, true)
	var shot := {"duration": 4.0, "tracks": [{"id": "spark", "kind": "particle", "start": 0.0, "end": 4.0,
		"emitter": emitter, "properties": {"x": 250.0, "y": 300.0, "size": 36.0}}]}
	var original := _points(shot, 0.25)
	emitter.variation = {"speed": [0.0, 0.0], "lifetime": [0.0, 0.0], "size": [0.0, 0.0]}
	_check(Cuts.validate(shot).is_empty() and _points(shot, 0.25) == original,
		"ゼロの三項目は既存の粒と完全に一致")
	emitter.variation = {"speed": [-50, 60], "lifetime": [-50, 80], "size": [-30, 50]}
	var restored: Dictionary = JSON.parse_string(JSON.stringify(shot))
	var ages: Array[float] = []
	var sizes: Array[float] = []
	var points := _points(restored, 0.25, null, ages, sizes)
	_check(Cuts.validate(restored).is_empty() and points.size() == 12 and ages.size() == 12,
		"三つの範囲がある台本を再読込し、同じコマに12粒出す")
	var unique_speeds := {}
	var unique_lives := {}
	var kept := 0
	var valid := true
	for i in points.size():
		var speed := (points[i].x - 250.0) * 4.0
		var life := 0.25 / ages[i]
		unique_speeds[speed] = true
		unique_lives[life] = true
		if life > 1.1:
			kept += 1
		valid = valid and speed >= 49.999 and speed <= 160.001 and absf(points[i].y - 300.0) < 0.001 \
			and life >= 0.499 and life <= 1.801
	_check(valid and unique_speeds.size() > 1 and unique_lives.size() > 1, "粒ごとに初速と寿命が範囲内で異なる")
	_check(sizes.size() == points.size() and sizes.max() <= 1.50 and sizes.min() >= 0.70
		and sizes.max() - sizes.min() > 0.1, "初期サイズの倍率を粒ごとに返す")
	_check(kept > 0 and kept < points.size() and _points(restored, 1.1).size() == kept,
		"基準の寿命を過ぎても、個別の寿命まで生きる粒だけを残す")
	_check(_points(restored, 1.81).is_empty(), "最大寿命の直後は一斉発生の粒が消える")
	var cache := Cuts.ParticleBirths.new()
	_check(_points(restored, 0.25, cache) == points and _points(restored, 0.25, cache) == points,
		"キャッシュ有無で同一種と時刻の粒が一致")
	_points(restored, 1.1, cache)
	var rewound_sizes: Array[float] = []
	_check(_points(restored, 0.25, cache, null, rewound_sizes) == points and sizes == rewound_sizes,
		"巻き戻すと同じ粒と初期サイズが戻る")
	var mixed := restored.duplicate(true)
	mixed.tracks[0].emitter.continuous = true
	mixed.tracks[0].emitter.burst_period = 15
	mixed.tracks[0].emitter.rate = 60
	var first := _points(mixed, 2.1)
	var mixed_cache := Cuts.ParticleBirths.new()
	_points(mixed, 0.5, mixed_cache)
	_points(mixed, 2.8, mixed_cache)
	_check(first.size() > 60 and _points(mixed, 2.1, mixed_cache) == first,
		"連続発生と繰り返す一斉発生を、最長の寿命とキャッシュの範囲で再現")
	var preset := Presets.capture("火花のばらつき", restored.tracks[0])
	var rebuilt := Presets.build_track(preset.preset, shot.tracks[0])
	_check(preset.problem.is_empty() and rebuilt.problem.is_empty() and rebuilt.track.emitter.variation == restored.tracks[0].emitter.variation,
		"技でも使うプリセットに三項目の範囲を持ち運ぶ")
	emitter.seed = 172
	_check(_points(shot, 0.25) != points, "表示用の種を変えると粒の値が変わる")
	for invalid: Variant in [{"speed": [-101, 0]}, {"lifetime": [20, 19]}, {"size": [0, INF]},
			{"size": ["0", 10]}, {"color": [0, 0]}, ["not a dictionary"]]:
		emitter.variation = invalid
		_check(not Cuts.validate(shot).is_empty(), "不正なばらつきを拒否")
	print("粒ごとのばらつき　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad > 0))


func _points(shot: Dictionary, at: float, cache: Cuts.ParticleBirths = null,
		ages: Variant = null, sizes: Variant = null) -> PackedVector3Array:
	return Cuts.particle_points(Cuts.sample(shot, at).particles[0], cache, ages, sizes)


func _check(ok: bool, label: String) -> void:
	if ok:
		_good += 1
	else:
		_bad += 1
		print("NG " + label)
