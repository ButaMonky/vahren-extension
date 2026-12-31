# TASK-3242 少数マスの破壊を歩行と追加4層に順に伝え、区域と処理時間を記録する。
# 比較するDLLを入れた独立プロジェクトから同じスクリプトを実行する。
extends SceneTree

const SIDE := 256
const N := SIDE * SIDE


func _initialize() -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var height := PackedInt32Array()
	var cost := PackedInt32Array()
	var walk := PackedByteArray()
	var speed := PackedFloat32Array()
	height.resize(N)
	cost.resize(N)
	cost.fill(10)
	walk.resize(N)
	walk.fill(1)
	speed.resize(N)
	speed.fill(1.0)
	battle.set_map(SIDE, SIDE, height, walk, cost, height)
	for mt in range(2, 6):
		battle.set_move_layer(mt, 6, walk, cost, speed)
	battle.finish_setup()
	for kind in ["cost", "block"]:
		var samples := []
		for i in 12:
			var cells := PackedInt32Array([N / 2 + 122 + i / 2])
			var weights := PackedInt32Array([11 + i])
			var enter := PackedByteArray([0 if kind == "block" and i % 2 == 0 else 1])
			var zero := PackedInt32Array([0])
			var multiplier := PackedFloat32Array([1.0])
			var start := Time.get_ticks_usec()
			battle.set_gate_cells(PackedInt32Array(), PackedInt32Array())
			battle.set_cells(cells, zero, enter, weights, zero)
			for mt in range(2, 6):
				battle.set_layer_cells(mt, cells, enter, weights, multiplier)
			var elapsed := Time.get_ticks_usec() - start
			if i >= 2: samples.append(elapsed)
			for mt in [0, 2, 3, 4, 5]:
				var regions: PackedInt32Array = battle.get_regions(mt)
				if regions.size() != N or regions[cells[0]] != (0 if enter[0] else -1) or regions[0] != 0:
					push_error("通行区域の不一致")
					quit(1)
					return
		samples.sort()
		print("EDGE72 ", kind, " ", (samples[4]+samples[5])*0.5, " ", samples)
	quit()
