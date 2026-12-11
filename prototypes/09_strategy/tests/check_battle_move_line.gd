extends SceneTree
# 右クリック長押しドラッグの並べ方（BattleMoveLine）の試験。実行: godot --headless --path . -s tests/check_battle_move_line.gd

const MoveLine := preload("res://scripts/battle_move_line.gd")

var ok := 0
var ng := 0


func check(name: String, cond: bool) -> void:
	if cond:
		ok += 1
	else:
		ng += 1
		print("NG: ", name)


func _init() -> void:
	var s := MoveLine.slots(Vector2(10, 10), Vector2(30, 10), 3)
	check("3部隊は線を等分", s.size() == 3 and s[0].is_equal_approx(Vector2(10, 10)) and s[1].is_equal_approx(Vector2(20, 10)) and s[2].is_equal_approx(Vector2(30, 10)))
	var one := MoveLine.slots(Vector2(10, 10), Vector2(30, 10), 1)
	check("1部隊は線の真ん中", one.size() == 1 and one[0].is_equal_approx(Vector2(20, 10)))
	check("0部隊は空", MoveLine.slots(Vector2.ZERO, Vector2(5, 5), 0).is_empty())
	# 短い線は最小間隔まで中心を保って広げる
	var w := MoveLine.slots(Vector2(10, 10), Vector2(12, 10), 3)
	check("短い線は広がる", is_equal_approx(w[0].distance_to(w[1]), MoveLine.MIN_SPACING) and w[1].is_equal_approx(Vector2(11, 10)))
	# 長さ0でも壊れない
	var z := MoveLine.slots(Vector2(5, 5), Vector2(5, 5), 2)
	check("長さ0でも2つの別の点", z.size() == 2 and z[0] != z[1])
	# 割り当て：今の位置が線の逆順なら、交差しないよう逆に割り当てる
	var r: Array = MoveLine.assign(Vector2(0, 0), Vector2(20, 0), [Vector2(15, 5), Vector2(1, 5)])
	check("近い順に割り当て（交差しない）", r[0].x > r[1].x)
	var r2: Array = MoveLine.assign(Vector2(0, 0), Vector2(20, 0), [])
	check("空でも壊れない", r2.is_empty())
	# 前線：押した点が中心、向きに垂直、幅は部隊数で決まる
	var e := MoveLine.front_ends(Vector2(10, 10), Vector2(0, -5), 3)
	check("前線は向きに垂直", is_equal_approx((e[1] - e[0]).dot(Vector2(0, -1)), 0.0))
	check("前線の中心は押した点", ((e[0] + e[1]) * 0.5).is_equal_approx(Vector2(10, 10)))
	check("前線の幅は間隔×(数-1)", is_equal_approx(e[0].distance_to(e[1]), MoveLine.MIN_SPACING * 2.0))
	var e1 := MoveLine.front_ends(Vector2(3, 3), Vector2.ZERO, 1)
	check("1部隊・向き0でも壊れない", e1[0].is_equal_approx(Vector2(3, 3)) and e1[1].is_equal_approx(Vector2(3, 3)))
	print("battle_move_line: %d OK / %d NG" % [ok, ng])
	quit(1 if ng > 0 else 0)
