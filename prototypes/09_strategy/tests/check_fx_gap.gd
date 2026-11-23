extends SceneTree
func _initialize() -> void:
	await process_frame
	var au = root.get_node("Audio")
	au.play_music("battle", {"sync": "now"})
	var chain := func(semi: float, cut: float, wet: float):
		au.set_bus_effects("BGM", [{"type": "pitch", "semitones": semi}, {"type": "lpf", "cutoff": cut, "order": 2}, {"type": "reverb", "room": 0.85, "wet": wet}])
	chain.call(0.0, 20000.0, 0.0)
	au.render(3.0)
	var minr := 9.0
	for k in 40:
		chain.call(k * 0.13, 20000.0 - k * 300.0, k * 0.01)
		var buf: PackedFloat32Array = au.render(0.05)
		for w in 5:
			var s := 0.0
			for i in range(w * 960, (w + 1) * 960):
				s += buf[i] * buf[i]
			minr = minf(minr, sqrt(s / 960.0))
	print("値だけ変えたとき、10ms ごとの音量の最小 %.4f（0 に近いと途切れ）" % minr)
	au.set_bus_effects("BGM", [])
	au.render(0.5)
	au.set_bus_effects("BGM", [{"type": "pitch", "semitones": 3.0}])
	var b2: PackedFloat32Array = au.render(0.3)
	var s2 := 0.0
	for i in range(0, 4800):
		s2 += b2[i] * b2[i]
	print("部品を足して作り直したときの最初の 50ms の音量 %.4f（参考）" % sqrt(s2 / 4800.0))
	quit()
