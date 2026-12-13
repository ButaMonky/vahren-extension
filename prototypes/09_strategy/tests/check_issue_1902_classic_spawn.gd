# #1902 原作式の技の弾の出し方の欄（start_degree_type・random_space・wait_time2）を C++ に渡すことと、
#   far が on で range_min が 0 なら使う距離の下限を 1px にすること。弾の動きは C++ の classic_shot_test で確かめる。
# 使い方：godot --headless --path . --script res://tests/check_issue_1902_classic_spawn.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var skill := _skill({"start_degree_type": 4, "random_space": 64, "random_space_min": 16, "wait_time": 9, "wait_time2": 3})
	var r := Classic.resolve(skill, "x", {"x": skill})
	var part := Classic.native_part(r.parts[0], {})
	_check(part.get("start_degree_type") == 4 and part.get("random_space") == 64 and part.get("wait_time2") == 3,
		"欄をそのまま渡す（%s）" % part)
	var far := _skill({"far": true})
	_check(is_equal_approx(float(Classic.resolve(far, "x", {"x": far}).get("range_min", -1)), 1.0), "far on で range_min 0 なら 1px")
	var near := _skill({"far": true, "range_min": 50})
	_check(is_equal_approx(float(Classic.resolve(near, "x", {"x": near}).get("range_min", -1)), 50.0), "range_min があればそのまま")
	var plain := _skill({})
	_check(is_equal_approx(float(Classic.resolve(plain, "x", {"x": plain}).get("range_min", -1)), 0.0), "far が無ければ 0")
	print("check_issue_1902_classic_spawn: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func _skill(extra: Dictionary) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 300, "speed": 8, "range": 300}
	part.merge(extra, true)
	return {"name": "s", "kind": "classic", "entry": "p", "parts": {"p": part}}
