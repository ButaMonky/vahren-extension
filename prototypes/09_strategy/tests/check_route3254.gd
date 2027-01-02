extends SceneTree
# 大きな迂回、閉鎖、門からの再接続、複数回の同一性を実際の戦闘用経路表で検査する。
const W := 256
const H := 256
const START := Vector2i(5, 5)
const GOAL := Vector2i(250, 5)


func _initialize() -> void:
	var battle = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	heights.resize(W * H)
	var walk := PackedByteArray()
	walk.resize(W * H)
	walk.fill(1)
	var costs := heights.duplicate()
	costs.fill(18)
	for y in H:
		walk[y * W + 128] = 0
	var door := 5 * W + 128
	for mode in ["detour", "closed", "gate", "reopen"]:
		walk[(H - 1) * W + 128] = int(mode == "detour")
		walk[door] = int(mode == "gate" or mode == "reopen")
		battle.set_map(W, H, heights, walk, costs, heights)
		if not battle.find_path(START, GOAL, false).is_empty():
			quit(4)
			return
		battle.finish_setup()
		if mode == "gate":
			battle.set_gate_cells(PackedInt32Array([door]), PackedInt32Array([0]))
		var reference: PackedVector2Array = battle.find_path(START, GOAL, false)
		var t := Time.get_ticks_usec()
		for i in 8:
			if battle.find_path(START, GOAL, false) != reference:
				quit(2)
				return
		print(mode, " steps=", reference.size(), " hash=", hash(reference), " us8=", Time.get_ticks_usec() - t)
		if not valid(reference, mode, walk):
			quit(1)
			return
		if battle.find_path(START, GOAL, true).size() != GOAL.x - START.x:
			quit(3)
			return
	# 負の移動費用から無限に安い経路を作らない。
	costs[door] = -10
	battle.set_map(W, H, heights, walk, costs, heights)
	battle.finish_setup()
	if not battle.find_path(START, GOAL, false).is_empty():
		quit(5)
		return
	# 同じ長さの上下の迂回では、従来の優先度とマス番号が選ぶ上側の経路を保つ。
	heights.resize(35)
	heights.fill(0)
	walk.resize(35)
	walk.fill(1)
	walk[17] = 0
	costs.resize(35)
	costs.fill(10)
	battle.set_map(7,5,heights,walk,costs,heights)
	battle.finish_setup()
	var expected := PackedVector2Array([Vector2(2.5,1.5),Vector2(3.5,1.5),Vector2(4.5,1.5),Vector2(5.5,2.5)])
	if battle.find_path(Vector2i(1,2),Vector2i(5,2),false) != expected:
		quit(7)
		return
	# 以前の20ビットの番号が折り返す位置をまたぐ。最下段だけを歩けるようにする。
	var n := 1024 * 1025
	heights.resize(n)
	heights.fill(0)
	walk.resize(n)
	walk.fill(0)
	for x in 1024:
		walk[1024 * 1024 + x] = 1
	costs.resize(n)
	costs.fill(10)
	battle.set_map(1024, 1025, heights, walk, costs, heights)
	battle.finish_setup()
	var tail: PackedVector2Array = battle.find_path(Vector2i(0, 1024), Vector2i(4, 1024), false)
	if tail.size() != 4 or tail[3] != Vector2(4.5, 1024.5):
		quit(6)
		return
	print("負費用と20ビット超の番号を確認")
	quit(0)


func valid(path: PackedVector2Array, mode: String, walk: PackedByteArray) -> bool:
	if mode == "closed": return path.is_empty()
	var at := START
	for point in path:
		var cell := Vector2i(point)
		var delta := (cell - at).abs()
		if delta == Vector2i.ZERO or maxi(delta.x, delta.y) > 1: return false
		if not walk[cell.y * W + cell.x]: return false
		if not walk[cell.y * W + at.x] or not walk[at.y * W + cell.x]: return false
		at = cell
	return at == GOAL
