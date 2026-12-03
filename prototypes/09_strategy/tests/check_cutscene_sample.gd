extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	var cuts: Script = load("res://scripts/strategy/cutscene_sample.gd")
	if cuts == null:
		print("NG: cutscene sampler unavailable")
		quit(1)
		return
	var shot := {"duration": 4.0, "tracks": [
		{"id": "hill", "kind": "background", "source": "hill.png", "start": 0.0, "end": 4.0},
		{"id": "captain", "kind": "portrait", "source": "captain.json", "start": 0.0, "end": 4.0,
			"properties": {"y": 550.0, "clip": "idle"},
			"keys": {"x": [[0.0, 40.0, "in"], [2.0, 120.0]], "expression": [[0.0, "smile"], [1.2, "worried"]],
				"clip": [[0.0, "idle"], [2.0, "walk"]]}},
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 4.0,
			"keys": {"zoom": [[0.0, 1.0, "curve", [0.25, 0.0, 0.75, 0.5]], [2.0, 1.6]]}},
		{"id": "speech", "kind": "caption", "start": 1.0, "end": 1.5, "properties": {"text": "出発"}},
		{"id": "strings", "kind": "audio", "source": "strings.ogg", "start": 0.5, "end": 3.5,
			"properties": {"volume": 0.7}},
		{"id": "sunset", "kind": "effect", "start": 0.0, "end": 4.0,
			"keys": {"color": [[0.0, "#FFFFFF00"], [4.0, "#F0804040"]]}},
	]}
	_check(cuts.validate(shot).is_empty(), "six different scene track types validate")
	var one: Dictionary = cuts.sample(shot, 1.0)
	_check(one.portraits[0].pose.x == 50.0 and one.portraits[0].pose.y == 550.0, "independent eased channels")
	_check(is_equal_approx(one.camera.zoom, 1.1875), "camera uses shared Bezier easing")
	_check(one.portraits[0].pose.expression == "smile" and one.captions[0].pose.text == "出発", "discrete expression and timed caption")
	_check(one.audio[0].offset == 0.5 and one.audio[0].pose.volume == 0.7, "audio seeks relative to its start")
	_check(one.effects[0].pose.color is Color and one.effects[0].pose.color.a > 0.0, "effect color interpolates")
	var two: Dictionary = cuts.sample(shot, 2.0)
	_check(two.captions.is_empty() and two.portraits[0].pose.expression == "worried"
		and two.portraits[0].pose.clip == "walk", "jumping forward switches all tracks")
	_check(cuts.sample(shot, 1.0) == one, "rewind returns the exact former state")
	var malformed: Dictionary = shot.duplicate(true)
	malformed.tracks[1].keys.x = [[2.0, 20.0], [1.0, 80.0]]
	_check(not cuts.validate(malformed).is_empty(), "out-of-order keys are rejected")
	print("戦略演出の時間評価　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
