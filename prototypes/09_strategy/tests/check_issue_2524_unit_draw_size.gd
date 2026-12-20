# #2524 ユニットの描く大きさ（原作の w・h → chip の draw_w・draw_h）の試験。
# 使い方：godot --headless --path . --script res://tests/check_issue_2524_unit_draw_size.gd
extends SceneTree

const View := preload("res://scripts/battle_view.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var pixels := Vector2(32, 32)
	var foot := Vector2(16, 28)
	var plain := View.unit_draw_geometry({"w": 32, "h": 32}, pixels, foot)
	_check(plain == Vector4(32, 32, 16, 28), "書いていなければ絵の大きさのまま")
	var big := View.unit_draw_geometry({"draw_w": 64, "draw_h": 48}, pixels, foot)
	_check(big == Vector4(64, 48, 32, 42), "指定の大きさに伸ばし、足元も同じ割合で動かす")
	var half := View.unit_draw_geometry({"draw_w": 16}, pixels, foot)
	_check(half == Vector4(16, 32, 8, 28), "片方だけならその向きだけ変える")
	var bad := View.unit_draw_geometry({"draw_w": -5, "draw_h": "40", "w": 99}, pixels, foot)
	_check(bad == Vector4(32, 32, 16, 28), "負の数・文字は無視する（chip の w・h は使わない）")
	var nan := View.unit_draw_geometry({"draw_w": NAN, "draw_h": INF}, pixels, foot)
	_check(nan == Vector4(32, 32, 16, 28), "数でない値は無視する")
	print("check_issue_2524_unit_draw_size: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
