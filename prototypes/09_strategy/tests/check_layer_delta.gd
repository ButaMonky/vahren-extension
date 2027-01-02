# TASK-3282　少数の差を含む通行更新と、層全体の再登録で連結成分を比較する。
extends SceneTree

const SIDE := 64
const N := SIDE * SIDE

func normalized(ids: PackedInt32Array) -> PackedInt32Array:
	var first := {}
	for i in ids.size():
		if ids[i] >= 0:
			ids[i] = first.get_or_add(ids[i], i)
	return ids

func _initialize() -> void:
	var local = ClassDB.instantiate("BattleNative")
	var whole = ClassDB.instantiate("BattleNative")
	var h := PackedInt32Array()
	var w := PackedByteArray()
	var cost := PackedInt32Array()
	var speed := PackedFloat32Array()
	h.resize(N)
	w.resize(N)
	w.fill(1)
	cost.resize(N)
	cost.fill(10)
	speed.resize(N)
	speed.fill(1.0)
	for y in SIDE:
		w[y * SIDE + 32] = 0
	for sim in [local, whole]:
		sim.set_map(SIDE, SIDE, h, w, cost, h)
		sim.set_move_layer(2, 2, w, cost, speed)
		sim.finish_setup()
	var gate := N / 2 + 32
	for trial in 36:
		var cells := PackedInt32Array()
		var walk := PackedByteArray()
		var weight := PackedInt32Array()
		var mult := PackedFloat32Array()
		# 通知数が全域更新のしきい値の前後。通路の開閉、費用のみ、速度のみを交互に試す。
		for j in [255, 256, 257][trial % 3]:
			var i: int = gate if j < 2 else (j * 73 + trial) % N
			if i == gate and trial % 4 < 2:
				w[i] = 1 - trial % 4 if j else trial % 4
			if trial % 4 == 2 and j == 5:
				cost[i] += 3
			speed[i] = 0.75 if trial % 2 else 1.0
			cells.append(i)
			walk.append(w[i])
			weight.append(cost[i])
			mult.append(speed[i])
		local.set_layer_cells(2, cells, walk, weight, mult)
		whole.set_move_layer(2, 2, w, cost, speed)
		var ids: PackedInt32Array = local.get_regions(2)
		if ids.size() != N or normalized(ids.duplicate()) != normalized(whole.get_regions(2)):
			print("区域の不一致 ",trial)
			quit(1)
			return
		var saved: PackedByteArray = local.capture_checkpoint()
		if saved.is_empty() or saved != whole.capture_checkpoint():
			print("保存内容の不一致 ", trial)
			quit(2)
			return
		print("区域 ", trial, " ", hash(ids), " ", hash(saved))
	quit()
