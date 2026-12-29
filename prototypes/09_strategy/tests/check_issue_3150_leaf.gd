# godot --headless --path prototypes/09_strategy --script res://tests/check_issue_3150_leaf.gd
extends SceneTree

const Leaves := preload("res://scripts/leaf_fall.gd")
const Pixels := preload("res://scripts/leaf_pixels.gd")
var _failures := 0


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for direction in 4:
		_check(Leaves.species("est_sakura_%d" % direction) == 1, "団地の桜")
		_check(Leaves.species("sakura52_yaebeni_%d" % direction) == 1, "湖畔の桜")
		for name in ["iroha", "itaya", "oo", "hauchi", "ko", "kawa"]:
			_check(Leaves.species("tr171_maple171_%s_%d" % [name, direction]) == 2, "渓流の楓")
	for id in ["est_sakura_1_ruin", "sakura52_higan_0_burnt", "tr171_maple171_oo_0_damaged",
			"est_sakura_4", "sakura52_house_0", "tr171_maple171_stump_0", "moss52_petals_0", "pine"]:
		_check(Leaves.species(id) == 0, "破壊後や別の素材には出さない " + id)
	for i in 6:
		_check(Leaves.old_overlay("spring_breeze_%d" % i) == (i < 5), "団地の旧花弁のみ")
		_check(Leaves.old_overlay("x52_haze_%d" % i) == (i >= 3), "湖の霧を残す")
	_check(Pixels.PETAL.hex_decode().size() == 96 * 12 * 4, "桜の絵")
	_check(Pixels.MAPLE.hex_decode().size() == 96 * 12 * 4, "楓の絵")
	_check(Pixels.PETAL != Pixels.MAPLE and Pixels.SWAY.size() == 64, "姿と揺れ")
	var fx := Leaves.new()
	root.add_child(fx)
	fx.begin_batch()
	fx.register_tree(Vector2.ZERO, Vector2(90, 96), 0)
	fx.end_batch()
	_check(fx._trees.is_empty() and fx._sheets.is_empty(), "対象なしなら画像も作らない")
	fx.begin_batch()
	fx.register_tree(Vector2(10, 20), Vector2(130, 140), 1)
	fx.register_tree(Vector2(200, 80), Vector2(110, 120), 2)
	fx.end_batch()
	_check(fx._trees.size() == 2, "対象二本")
	fx.advance(2.0, 1.0)
	fx.advance(0.0, -1.0)
	_check(fx._time == 2.0 and fx._distance == 2.0, "停止中は風が変化しても静止")
	fx.advance(0.01, -1.0)
	_check(is_equal_approx(fx._distance - fx._distance_at(1.0), 0.99), "風反転の直後も空中の位置は連続")
	fx.advance(1.99, -1.0)
	_check(is_zero_approx(fx._distance) and is_equal_approx(fx._distance_at(2.0), 2.0), "逆風の積分")
	fx.advance(-2.0, 0.0)
	_check(is_equal_approx(fx._distance, 2.0), "巻き戻し")
	fx.advance(2.0, 1.0)
	_check(is_equal_approx(fx._distance_at(3.5), 3.5), "再生時に古い風を破棄")
	await process_frame
	fx.begin_batch()
	fx.end_batch()
	fx.advance(300.0, -1.0)
	_check(fx._trees.is_empty() and not fx._had_trees, "画面外・倒壊で登録を残さない")
	_check(is_equal_approx(fx._distance - fx._distance_at(fx._time - 6.0), -6.0), "長時間経過の風")
	fx.free()
	print("ISSUE-3150 leaf failures: ", _failures)
	quit(1 if _failures else 0)
