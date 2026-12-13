# #1915 原作式の技の homing の言葉（on・fix・hold・origin）を数にして C++ へ渡すことと、center=end・d360 を渡すこと。
#   弾の動きは C++ の classic_shot_test で確かめる。
# 使い方：godot --headless --path . --script res://tests/check_issue_1915_classic_homing.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	for pair: Array in [["on", 180], ["fix", 1810], ["hold", 3610], ["origin", -180], ["off", 0], [12, 12]]:
		var part := Classic.native_part({"func": "missile", "homing": pair[0]}, {})
		_check(part.get("homing") == pair[1], "homing %s → %s（%s）" % [pair[0], pair[1], part.get("homing")])
	var end := Classic.native_part({"func": "missile", "center": "end", "d360": true}, {})
	_check(end.get("center_end") == true and end.get("d360") == true, "center=end と d360 を渡す")
	var alias := Classic.native_part({"func": "missile", "resize_x": 4, "resize_w": 2, "resize_y_max": 90}, {})
	_check(alias.get("resize_w") == 4 and alias.get("resize_h_max") == 90, "resize_x・resize_y は resize_w・resize_h の別名（%s）" % alias)
	var plain := Classic.native_part({"func": "missile", "center": "on"}, {})
	_check(not plain.has("center_end"), "center=on は end ではない")
	# #1956：send_image_degree と数の rotate を C++ へ渡す。rotate の言葉や 0 は渡さない。
	var image := Classic.native_part({"func": "missile", "send_image_degree": true, "rotate": 9}, {})
	_check(image.get("send_image_degree") == true and image.get("rotate") == 9, "send_image_degree と rotate を渡す（%s）" % [image])
	_check(not Classic.native_part({"func": "missile", "rotate": "on"}, {}).has("rotate"), "rotate の言葉は渡さない")
	# #1976：direct＝roll は d360＝on と同じ。offset_on は offset＝on と同じ（相殺されるだけ）。
	_check(Classic.native_part({"func": "missile", "direct": "roll"}, {}).get("d360") == true, "direct＝roll は d360")
	_check(not Classic.native_part({"func": "missile", "direct": "on"}, {}).has("d360"), "direct＝on は d360 ではない")
	_check(Classic.native_part({"func": "missile", "offset_on": "on"}, {}).get("offset_mode") == 1, "offset_on は相殺される")
	print("check_issue_1915_classic_homing: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
