# 分断された地図を全マス照合し、取得した配列が次の読み出しに影響しないことも確認する。
extends SceneTree

func _initialize() -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var empty: PackedInt32Array = battle.get_regions(0)
	var ok := empty.is_empty()
	const W := 67
	const H := 41
	var heights := PackedInt32Array()
	var cost := PackedInt32Array()
	var flags := PackedInt32Array()
	var walk := PackedByteArray()
	for values in [heights, cost, flags, walk]:
		values.resize(W * H)
	walk.fill(1)
	cost.fill(10)
	for y in H:
		walk[y * W + 27] = 0
	battle.set_map(W, H, heights, walk, cost, flags)
	battle.begin(1)
	battle.finish_setup()
	var ids: PackedInt32Array = battle.get_regions(0)
	var absent: PackedInt32Array = battle.get_regions(25)
	ok = ok and ids.size() == W * H and absent.size() == W * H
	if ok:
		for i in ids.size():
			var x := i % W
			var expected := 0 if x < 27 else (-1 if x == 27 else 1)
			if ids[i] != expected or absent[i] != -1:
				ok = false
				break
		ids[0] = 42
		ok = ok and battle.get_regions(0)[0] == 0
	print("区域の転送 ",W * H," マス 合格 ",ok)
	quit(0 if ok else 1)
