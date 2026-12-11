# Issue #862：取り込んだ物の絵の大きさから、占めるマス・足元の点・通れるかの初めの値を見積もる。
# 画面なしで動かす：godot --headless --path . --script res://tests/editor_import_object_size.gd
extends SceneTree

const Assets := preload("res://scripts/editor/tool_assets.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	# 小物（幅 20px）：1 マス・通れる・足元は真ん中の下のほう。
	var small := Assets.estimate_object(Vector2i(20, 24))
	_check(small.cells == [[0, 0]] and small.passable and small.foot == [10, 19] and not small.has("anchor"), "小物は 1 マス・通れる（%s）" % small)
	# 家（共通の素材の house と同じ 68×70px）：2×2・通れない・足元は共通の素材とほぼ同じ（52）。
	var house := Assets.estimate_object(Vector2i(68, 70))
	_check((house.cells as Array).size() == 4 and not house.passable and house.anchor == [1.0, 1.0], "家の大きさは 2×2・通れない（%s）" % house)
	_check(absi(int(house.foot[1]) - 52) <= 2 and int(house.foot[0]) == 34, "家の足元は共通の素材の値に近い（%s、素材は [34, 52]）" % [house.foot])
	# 世界樹（100×202px）：3×3、足元は素材の 176 に近い。
	var tree := Assets.estimate_object(Vector2i(100, 202))
	_check((tree.cells as Array).size() == 9 and absi(int(tree.foot[1]) - 176) <= 2, "大きな木は 3×3・足元は素材に近い（%s）" % [tree.foot])
	# とても大きな絵でも 8×8 まで。細長い 1px の絵でも壊れない。
	var huge := Assets.estimate_object(Vector2i(1000, 400))
	var thin := Assets.estimate_object(Vector2i(1, 1))
	_check((huge.cells as Array).size() == 64 and (thin.cells as Array).size() == 1 and int(thin.foot[1]) >= 0, "大きさの上限 8×8・小さすぎる絵でも壊れない")
	# 作者が直す欄と同じ決まり：占めるマスの真ん中が置く点。
	var mid := Assets.estimate_object(Vector2i(130, 120))
	_check(mid.anchor == [2.0, 2.0] and (mid.cells as Array).has([3, 3]), "置く点は占めるマスの真ん中（4×4 → [2, 2]）")
	print("取り込んだ物の大きさ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
