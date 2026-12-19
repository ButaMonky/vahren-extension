# 停止した原作互換の弾で、負の周期も子弾の登録に使われることを確認する。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")

func _initialize() -> void:
	if not ClassDB.class_exists("BattleNative"):
		push_error("BattleNative を読み込めません")
		quit(5)
		return
	var failed := 0
	for period: int in [-2, -1, 0, 1, 2]:
		for compat: bool in [false, true]:
			var expected: int = (4 if abs(period) == 1 else 2) if period > 0 or (period < 0 and compat) else 0
			if not _try_period(period, compat, expected):
				failed += 1
	print("成功 %d 件、失敗 %d 件" % [10 - failed, failed])
	quit(1 if failed else 0)

func _try_period(period: int, compat: bool, expected: int) -> bool:
	var native = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	heights.resize(400)
	var walkable := PackedByteArray()
	walkable.resize(400)
	walkable.fill(1)
	var costs := heights.duplicate()
	costs.fill(10)
	native.set_map(20, 20, heights, walkable, costs, heights)
	var kind: int = native.add_unit_type({"hp": 1000.0, "speed": 0.0, "reach": 0.3, "atk": 0.0})
	var parent: int = native.add_classic_part(Classic.native_part({"func": "missile", "vt_chain": compat, "speed": 0,
		"time": 3, "damage": -3, "next_interval": period, "w": 8, "h": 8}, {}))
	var child: int = native.add_classic_part(Classic.native_part({"func": "missile", "speed": 0,
		"time": 20, "damage": -3, "w": 77, "h": 77}, {}))
	native.set_classic_part_next(parent, 2, PackedInt32Array([child]))
	native.begin(9)
	native.add_squad(0, kind, Vector2(4, 4), Vector2.RIGHT)
	native.add_squad(1, kind, Vector2(10, 4), Vector2.LEFT)
	native.finish_setup()
	native.set_auto_team(0, false)
	native.set_auto_team(1, false)
	var fired: int = native.fire_classic_part(parent, 0, 1, 1, false)
	for tick in range(3):
		native.step()
	var shots: PackedFloat32Array = native.get_classic_shots()
	var count := 0
	for i in range(0, shots.size(), 8):
		if int(shots[i]) == child:
			count += 1
	print("period=%d compat=%s fired=%d children=%d expected=%d" % [period, compat, fired, count, expected])
	return fired > 0 and count == expected
