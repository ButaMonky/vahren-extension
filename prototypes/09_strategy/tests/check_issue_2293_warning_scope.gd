extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const ID := "hk_kenri_kidan"
const PART := "keikoku_yaku"

func _initialize() -> void:
	var fields := {"image": "res://warning_1.png", "func": "missile", "vt_draw": true,
		"a": 255, "damage": -3, "time": 17, "wait_time": 1, "w": 0, "h": 0, "range": 30,
		"resize_a": 15, "resize_a_start": 10, "resize_reverse": 26,
		"resize_w": 3, "resize_w_min": 40, "resize_w_max": 40,
		"resize_h": 2, "resize_h_min": 35, "resize_h_max": 35,
		"speed": 1.15, "resize_s": 1.05, "resize_s_start": 26, "resize_s_min": 0.1,
		"start_degree": 0, "start_degree_type": 4}
	var count := 0
	var cases: Array[Array] = [
		[ID, {}, true], [ID, {"vt_warning_post_range": true}, true],
		[ID, {"vt_warning_post_range": false}, false],
		[ID, {"vt_warning_post_range": "on"}, false],
		[ID, {"vt_warning_post_range": 1}, false],
		["other_skill", {}, false], [ID, {"image": "res://other_1.png"}, false]]
	for c: Array in cases:
		var input: Dictionary = fields.merged(c[1], true)
		var before := input.duplicate(true)
		var graph := {"entry": PART, "parts": {PART: input}}
		var solved := Classic.resolve(graph, c[0], {c[0]: graph})
		if solved.is_empty():
			push_error("Warning clock fixture did not resolve: %s" % [c])
			quit(1)
			return
		var native := Classic.native_part(solved.parts[0], {})
		if native.has("vt_warning_post_range") != c[2] or input != before:
			push_error("Unexpected warning opt-in or source mutation: %s" % [c])
			quit(1)
			return
		count += 1
	print("KENRI_WARNING_SCOPE %d/%d" % [count, cases.size()])
	quit()
