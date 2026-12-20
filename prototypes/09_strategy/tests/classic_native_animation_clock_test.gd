extends SceneTree
const Looks := preload("res://scripts/classic_shot_looks.gd")

func _initialize() -> void:
	var failures := 0
	Looks.original_fps = 25.0
	var observed := [0, 1, 2, 3, 3]
	for tick: int in range(observed.size()):
		var age := float(tick) / 30.0
		for value: Variant in [true, false, "true", 1, null]:
			var style := Looks.style({"image":"synthetic", "anime":8, "anime_interval":1, "vt_native_anime_clock":value})
			var ordinary := Looks.frame_rect(style, Vector2(80,30), age)
			var expected := Rect2(10.0 * observed[tick], 0, 10, 30) if is_same(value, true) else ordinary
			if Looks.frame_rect(style, Vector2(80,30), age, observed[tick]) != expected:
				failures += 1
			if Looks.frame_rect(style, Vector2(80,30), age, -1) != ordinary:
				failures += 1
	var wrapped := Looks.style({"image":"synthetic", "anime":3, "anime_interval":2, "vt_native_anime_clock":true})
	if Looks.frame_rect(wrapped, Vector2(30,10), 0.0, 7) != Rect2(0,0,10,10):
		failures += 1
	print("classic drawing activity: ",failures," failures")
	quit(int(failures>0))
