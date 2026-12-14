# #2049 slide_speed の単位の試験。自作の数値だけを使う。
#   原作は slide_speed を「数 × 0.01」で持つ（0x59ABCE）。sword・status は既定の速さ（4px/コマ）に掛け、
#   ほかは 1コマに進む px（0x545032）。0・書いていないは既定。
#   以前は数をそのまま px/コマにしていたので、slide 400・slide_speed 1500 の技が1コマで滑り切っていた。
# 使い方：godot --headless --path . --script res://tests/check_issue_2049_slide_speed.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var missile := Classic.native_part({"func": "missile", "slide": 400, "slide_speed": 1500}, {})
	_check(is_equal_approx(float(missile.get("slide_speed", -1)), 15.0), "missile の 1500 は 1コマに 15px（%s）" % missile.get("slide_speed"))
	var sword := Classic.native_part({"func": "sword", "slide": 100, "slide_speed": 13}, {})
	_check(is_equal_approx(float(sword.get("slide_speed", -1)), 0.52), "sword の 13 は既定 4px × 13%% = 0.52px（%s）" % sword.get("slide_speed"))
	var plain := Classic.native_part({"func": "missile", "slide": 32}, {})
	_check(not plain.has("slide_speed"), "書いていなければ C++ の既定（4px/コマ）")
	var zero := Classic.native_part({"func": "missile", "slide": 32, "slide_speed": 0}, {})
	_check(not zero.has("slide_speed"), "0 も既定")
	# 400px を 15px/コマで滑ると 27 コマ近くかかる（瞬間移動にならない）。
	_check(ceili(400.0 / float(missile.slide_speed)) >= 20, "slide 400 は 20 コマ以上かけて滑る")
	print("check_issue_2049_slide_speed: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
