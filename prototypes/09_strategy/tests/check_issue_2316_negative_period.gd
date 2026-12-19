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
	for mode: String in ["onehit", "wave", "follow", "moving", "unlimited", "drop"]:
		var base := _contact_trace(0, mode)
		var negative := _contact_trace(-1, mode)
		var ok := not base.is_empty() and base == negative
		if mode in ["onehit", "wave", "follow"]:
			ok = ok and base[0][0] == 0 and base[0][1] == 1
		print("scope contact %s: %s" % [mode, "PASS" if ok else "FAIL"])
		if not ok:
			failed += 1
	var periodic := _contact_trace(-2, "normal")
	var ordered := not periodic.is_empty() and periodic.map(func(row: Array): return row.slice(0, 3)) == [
		[1, 0, 0], [1, 1, 0], [1, 1, 0], [1, 1, 1], [0, 1, 1], [0, 1, 1]]
	ordered = ordered and periodic[0][3] < 1000.0 and periodic[0][3] == periodic[5][3]
	print("contact: negative phase, ordered children, no extra fire, end tick: %s" % ("PASS" if ordered else "FAIL"))
	if not ordered:
		failed += 1
	print("成功 %d 件、失敗 %d 件" % [17 - failed, failed])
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


func _contact_trace(period: int, mode: String) -> Array:
	var native = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	heights.resize(400)
	var walkable := PackedByteArray()
	walkable.resize(400)
	walkable.fill(1)
	var costs := heights.duplicate()
	costs.fill(10)
	native.set_map(20, 20, heights, walkable, costs, heights)
	native.set_rules({"tick_rate": 30})
	native.set_vt_rules({"combat": "vt", "vt": {"frames_per_sec": 30.0}})
	var attacker: int = native.add_unit_type({"hp": 1000, "speed": 0, "atk": 100, "range": 0})
	var target: int = native.add_unit_type({"hp": 1000, "speed": 0, "atk": 0, "range": 0})
	native.set_unit_type_vt(attacker, {"action_speed": 0})
	native.set_unit_type_vt(target, {"action_speed": 0})
	var data := {"func": "missile", "vt_chain": true, "next_order": true, "speed": 0, "time": 3,
		"damage": 0, "str": {"type": "attack", "pct": 100}, "next_interval": period, "w": 24, "h": 24}
	match mode:
		"onehit": data["onehit"] = true
		"wave": data["wave"] = "free*120,fix*6,interval*12,max*180,min*30,rotate"
		"follow": data["follow"] = true
		"moving": data["speed"] = 2
		"unlimited": data.erase("time")
		"drop": data["movetype"] = "drop"
	var parent: int = native.add_classic_part(Classic.native_part(data, {}))
	var child_a: int = native.add_classic_part(Classic.native_part({"func": "missile",
		"speed": 0, "time": 20, "damage": -3, "w": 77, "h": 77}, {}))
	var child_b: int = native.add_classic_part(Classic.native_part({"func": "missile",
		"speed": 0, "time": 20, "damage": -3, "w": 78, "h": 78}, {}))
	native.set_classic_part_next(parent, 1, PackedInt32Array([child_a, child_b]))
	native.begin(9)
	native.add_squad(0, attacker, Vector2(4, 4), Vector2.RIGHT)
	native.add_squad(1, target, Vector2(4.125, 4), Vector2.LEFT)
	native.finish_setup()
	native.set_auto_team(0, false)
	native.set_auto_team(1, false)
	if native.fire_classic_part(parent, 0, 1, 1, false) != 1:
		return []
	var trace: Array = []
	for tick in range(6):
		native.step()
		var shots: PackedFloat32Array = native.get_classic_shots()
		var counts := [0, 0, 0]
		for i in range(0, shots.size(), 8):
			if int(shots[i]) == parent:
				counts[0] += 1
			elif int(shots[i]) == child_a:
				counts[1] += 1
			elif int(shots[i]) == child_b:
				counts[2] += 1
		trace.append([counts[0], counts[1], counts[2], native.get_hp()[1]])
	return trace
