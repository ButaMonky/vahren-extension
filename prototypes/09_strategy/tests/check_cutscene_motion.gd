extends SceneTree

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const Keys := preload("res://scripts/keyframes.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var passed := 0
var failed := 0


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok


func done(title: String) -> void:
	print("%s　成功 %d、失敗 %d" % [title, passed, failed])
	quit(int(failed > 0))


func _initialize() -> void:
	for method: String in Cuts.EASINGS:
		var numeric := [[0.0, -20.0, method], [1.0, 50.0], [2.0, 32.0]]
		var colors := [[0.0, "#102030", method], [1.0, "#f0e0d0"], [2.0, "#777777"]]
		if method == "curve":
			numeric[0].append([0.11, 0.76, 0.84, 0.32])
			colors[0].append(numeric[0][3])
		for i in range(201):
			var t := i * 0.01
			check(absf(Motion.sample(numeric, t) - Keys.sample(numeric, t)) < 1e-9, "既存の数値 %s %.2f" % [method, t])
			check(Motion.sample(colors, t) == Keys.sample(colors, t), "既存の色 %s %.2f" % [method, t])

	var spline := [[0.0, 1.0, "spline"], [1.0, 3.0, "spline"], [2.0, 2.0]]
	for point: Array in spline:
		check(Motion.sample(spline, point[0]) == point[1], "曲線は中間点を通る")
	var incoming: float = Motion.sample(spline, 1.0) - Motion.sample(spline, 0.999)
	var outgoing: float = Motion.sample(spline, 1.001) - Motion.sample(spline, 1.0)
	check(absf(incoming - outgoing) < 0.00001, "曲線は中間点でなめらか")
	var color := [[0.0, "#102030", "spline"], [1.0, "#f0e0d0"]]
	check(Motion.sample(color, 0.35) == Keys.sample(color, 0.35), "色の曲線移動は直線移動")

	var ignored := [[0.0, 0.0, "ignore_mid"], [1.0, 90.0, "ignore_mid"], [2.0, -50.0, "ignore_mid"], [3.0, 30.0]]
	for i in 31:
		check(is_equal_approx(Motion.sample(ignored, i * 0.1), float(i)), "無視する点をまたぐ直線")
	var rate := [[0.0, 0.0, "rate", {"rate": 90.0, "unit": "second"}]]
	check(Motion.sample(rate, 2.5) == 225.0 and Motion.sample(rate, 12.0) == 1080.0, "最後の点以降も秒あたり90")
	rate[0][3] = {"rate": 1.5, "unit": "frame"}
	check(Motion.sample(rate, 1.0) == 90.0, "フレームあたり1.5")
	rate.append([1.0, 15.0])
	check(Motion.sample(rate, 1.0) == 15.0, "次の点では次の値に切り替える")

	var random := [[0.0, 10.0, "random", {"interval": 0.25, "seed": 12}], [3.0, 30.0]]
	for i in range(300, -1, -1):
		var t := i * 0.01
		var v: float = Motion.sample(random, t, "fire")
		check(v >= 10.0 and v <= 30.0 and v == Motion.sample(random, t, "fire"), "前後に読んでも同じ乱数")
	var p: float = Motion.sample(random, 0.25, "fire")
	var q: float = Motion.sample(random, 0.5, "fire")
	check(is_equal_approx(Motion.sample(random, 0.375, "fire"), (p + q) * 0.5), "乱数の点の間を補間")
	random[0][3].seed = 15
	check(p != Motion.sample(random, 0.25, "fire") and p != Motion.sample(random, 0.25, "rain"), "乱数の種と帯を区別")
	random.pop_back()
	random[0][3].range = 3.0
	var final_random: float = Motion.sample(random, 5.0, "fire")
	check(final_random >= 7.0 and final_random <= 13.0, "最後の点は指定した幅で揺れる")

	var periodic := [[0.0, 10.0, "repeat", {"period": 2.0}], [7.0, 30.0]]
	check(is_equal_approx(Motion.sample(periodic, 1.0), 30.0), "半周期で反対の値")
	check(is_equal_approx(Motion.sample(periodic, 0.4), Motion.sample(periodic, 2.4)), "周期で同じ値")
	periodic.pop_back()
	periodic[0][3].range = 4.0
	check(is_equal_approx(Motion.sample(periodic, 5.5), 6.0), "最後の点は加減した幅で反復")
	var track := {"id": "pose", "kind": "portrait", "source": "portrait.png", "start": 0.0,
		"end": 7.0, "keys": {"x": periodic}}
	var shot := {"duration": 7.0, "tracks": [track]}
	check(Cuts.validate(shot).is_empty(), "反復の設定が有効")
	for invalid: Variant in [[], {"period": -1}, {"period": "2"}, {"period": 61.0}, {"period": 2.0, "range": -1}]:
		periodic[0][3] = invalid
		check(not Cuts.validate(shot).is_empty(), "反復の誤った設定を拒否")
	for invalid: Array in [["rate", {"rate": 100001, "unit": "frame"}], ["rate", {"rate": 90, "unit": "minute"}],
			["random", {"interval": 0, "seed": 1}], ["random", {"interval": 0.1, "seed": 1.5}], ["spline", null], ["ignore_mid", null]]:
		periodic[0] = [0.0, 10.0, invalid[0], invalid[1]]
		check(not Cuts.validate(shot).is_empty(), "設定や最後の点での不正な方法を拒否")
	periodic[0] = [0.0, 10.0, "linear"]
	check(Cuts.validate(shot).is_empty(), "既存の最後の点を受け入れる")
	track.run_during_wait = "true"
	check(not Cuts.validate(shot).is_empty(), "帯のチェックは真偽値のみ")
	done("演出の移動方法")
