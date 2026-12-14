# #2061 能力を上げる技（func status）の direct の移動力は、兵種の欄 classic_move_scale を掛けてから足す。
# 使い方：godot --headless --path . --script res://tests/check_issue_2061_status_move_scale.gd
extends SceneTree

const ClassicStatus := preload("res://scripts/classic_status.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var def := {"speed": 1.95, "action_speed": 60.0, "atk": 100.0, "classic_move_scale": 0.015}
	var add_move := [{"attr": "move", "direct": true, "time": 20}]
	var out := ClassicStatus.apply(def, add_move)
	_check(is_equal_approx(float(out.speed), 1.95 + 20 * 0.015), "direct の移動力は単位を直してから足す（+20 → +0.3）")
	_check(is_equal_approx(float(def.speed), 1.95), "元の兵種は変えない")
	var yorozu := ClassicStatus.apply(def, [{"add2": "move,attack", "direct": true, "yorozu": "move*200,attack*64"}])
	_check(is_equal_approx(float(yorozu.speed), 1.95 + 3.0) and is_equal_approx(float(yorozu.atk), 164.0), "yorozu の移動力も直し、ほかの能力はそのまま足す")
	var percent := ClassicStatus.apply(def, [{"attr": "move", "time": 20}])
	_check(is_equal_approx(float(percent.speed), 1.95 * 1.2), "% で上げるときは単位を掛けない")
	var plain := ClassicStatus.apply({"speed": 2.0}, add_move)
	_check(is_equal_approx(float(plain.speed), 22.0), "classic_move_scale が無ければ今までどおり（1 倍）")
	_check(ClassicStatus.move_scale({"classic_move_scale": -1}) == 1.0 and ClassicStatus.move_scale({"classic_move_scale": "x"}) == 1.0, "おかしな値は 1 倍")
	var action := ClassicStatus.apply(def, [{"attr": "speed", "direct": true, "time": 6}])
	_check(is_equal_approx(float(action.action_speed), 66.0) and is_equal_approx(float(action.speed), 1.95), "素早さ（行動の速さ）には掛けない")
	print("check_issue_2061_status_move_scale: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", what)
