# 描画の重さを測る（画面ありで起動する）。前半は計算を止めて描くだけ、後半は計算も動かす。
# 使い方: godot --path . --script res://tests/bench_render.gd -- stage=flat
extends SceneTree

var main
var frames: Array[float] = []
var phase := 0
var t := 0.0

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func _process(delta: float) -> bool:
	if main == null or main.sim == null:
		return false
	t += delta
	if phase == 0:
		main.paused = true
		main.camera.position = main.view.map_center()
		main.zoom_i = 1
		main._apply_zoom()
		if t > 1.0:
			phase = 1; t = 0.0; frames.clear()
	elif phase == 1:
		frames.append(delta)
		if t > 5.0:
			_report("描くだけ（計算は止める）")
			phase = 2; t = 0.0; frames.clear()
			main.paused = false
	elif phase == 2:
		frames.append(delta)
		if t > 5.0:
			_report("計算も動かす")
			return true
	return false

func _report(label: String) -> void:
	var s := frames.duplicate()
	s.sort()
	var avg := 0.0
	for f in s:
		avg += f
	avg /= maxf(1.0, s.size())
	var p99: float = s[int(s.size() * 0.99)] if s.size() > 0 else 0.0
	print("  計算 %.1f ms / 描く準備 %.1f ms" % [main._step_ms, main.view.sprite_ms])
	print("%s：平均 %.1f FPS（1フレーム %.1f ms）、遅い1%% %.1f ms、フレーム数 %d" % [label, 1.0 / avg, avg * 1000.0, p99 * 1000.0, s.size()])
