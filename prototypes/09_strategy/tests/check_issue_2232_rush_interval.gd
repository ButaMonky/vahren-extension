# #2232 原作互換：rush_interval の読み方（原作 0x59C889〜89E・0x59C8AF〜917）。
#   書かない・0・「@」・読めない文字は 5、−1・off は 0（同じコマに全部）、−2 以下と正の数はそのまま。
# 使い方：godot --headless --path . --script res://tests/check_issue_2232_rush_interval.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var cases := [[null, 5], [0, 5], ["@", 5], ["", 5], [-1, 0], ["off", 0], [false, 0], [-2, -2], [-7, -7],
		[3, 3], [5, 5], ["4", 4], [2.0, 2]]
	for c: Array in cases:
		var part := {"func": "missile", "rush": 3}
		if c[0] != null:
			part["rush_interval"] = c[0]
		var got: int = Classic.native_part(part, {}).get("rush_interval", -999)
		_check(got == int(c[1]), "%s → %d（結果 %d）" % [str(c[0]), int(c[1]), got])
	print("check_issue_2232_rush_interval: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("OK ", label)
	else:
		failed += 1
		print("NG ", label)
