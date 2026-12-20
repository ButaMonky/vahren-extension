extends SceneTree

const Looks = preload("res://scripts/classic_shot_looks.gd")
const Preview = preload("res://scripts/strategy/classic_skill_playback.gd")
const PREVIEW_VIEW = preload("res://scripts/strategy/classic_skill_playback_view.gd")
const BASE = {"image": "synthetic.png", "func": "missile", "movetype": "drop",
	"height": 100, "speed": 10, "anime": 10, "anime_interval": 4,
	"time": 52, "w": 120, "h": 120, "damage": -3, "range": 240,
	"vt_native_anime_clock": true, "vt_drop_ground_anime_phase": true}

var failures: Array[String] = []
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)

func slot(look: Dictionary, age: float, activity: int, z: float) -> int:
	var rect := Looks.frame_rect(look, Vector2(1200, 120), age, activity, z)
	return floori(rect.position.x / 120.0)

func expected(n: int, z: float) -> int:
	return 0 if n <= 10 or z > 0 else 1 + floori(float(n - 11) / 4.0) % 9

func playback(id: String):
	return Preview.new({"kind": "classic", "entry": "leaf", "parts": {"leaf": BASE}}, id, {})

func preview_samples(p) -> Array:
	var samples := []
	for f in p.frames.size():
		if p.frames[f].is_empty() or p.looks[f].is_empty() or f >= p.anime_activity.size() or p.anime_activity[f].is_empty():
			continue
		var n: int = p.anime_activity[f][0]
		var z: float = p.looks[f][0]
		var v := slot(p.style_of(int(p.frames[f][0])), p.ages[f][0], n, z)
		check(v == expected(n, z), "preview activity %d" % n)
		samples.append([n, z, v])
	return samples

func _initialize() -> void:
	Looks.set_original_fps({"frames_per_sec":25})
	var mark := Looks.style(BASE)
	for n in range(52):
		var z := maxf(0, 100 - 10 * n)
		check(slot(mark, n / 25.0, n, z) == expected(n, z), "active %d" % n)
	for extra in [{"speed":-10}, {"movetype":"straight"}, {"speed":9}, {"height":99},
		{"vt_drop_ground_anime_phase":false}, {"vt_drop_ground_anime_phase":1},
		{"vt_native_anime_clock":false}, {"anime":3}, {"anime_interval":2}]:
		var marked := Looks.style(BASE.merged(extra, true))
		var unmarked := Looks.style(BASE.merged(extra, true).merged({"vt_drop_ground_anime_phase": false}, true))
		for n in [0, 8, 10, 11, 32, 40, 46]:
			check(slot(marked, n / 25.0, n, 0.0) == slot(unmarked, n / 25.0, n, 0.0), "out of scope %s" % str(extra))
	var unmarked := Looks.style(BASE.merged({"vt_drop_ground_anime_phase": false}, true))
	check(slot(mark, 1.6, -1, 0.0) == slot(unmarked, 1.6, -1, 0.0), "missing activity")
	check(slot(mark, 1.6, 40, -1.0) == slot(unmarked, 1.6, 40, -1.0), "missing native height")
	# Preview can jump/seek; state comes from the native packet, not previous renders.
	for n in [39, 45, 11, 50, 0, 32, 10, 47, 8, 43, 39]:
		var z := maxf(0.0, 100.0 - 10.0 * n)
		check(slot(mark, 99.0, n, z) == expected(n, z), "jump %d" % n)
	var a = playback("synthetic_a")
	var b = playback("synthetic_b")
	var first := preview_samples(a)
	var switched := preview_samples(b)
	check(a.problem.is_empty() and b.problem.is_empty() and first.size() > 39, "preview captures complete animation")
	check(first == switched, "new preview scene starts with independent activity")
	print("DROP_GROUND_2261 checks=", checks, " preview_rows=", first.size(), " failures=", failures)
	quit(1 if not failures.is_empty() else 0)
