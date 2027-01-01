# 同じ深度の並びを含め、従来の比較と各行の参照が一致するか調べる。
extends SceneTree

const View := preload("res://scripts/battle_view.gd")


# 旧DLLの代わりに専用メソッドのないオブジェクトも渡す。
func _initialize() -> void:
	var view := View.new()
	var terrain = ClassDB.instantiate("TerrainNative")
	var legacy := RefCounted.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3196
	var total := 0
	var failures := 0
	var calls := 0
	for n: int in [0, 1, 2, 8, 15, 16, 17, 24, 31, 32, 33, 63, 64, 65, 100, 257, 512, 588, 1825, 1917, 4096]:
		for rep in 10:
			var items := []
			for i in n:
				var depth: float = [1.0, i, -i, i%4, (i%13)*0.00000001, rng.randi_range(-2,2), rng.randi_range(-300,300)*0.5, rng.randf(), floori(i/11.0), -floori(i/4.0)][rep]
				items.append([depth, i])
			var expected := items.duplicate()
			expected.sort_custom(func(a,b): return a[0] < b[0])
			var fallback: Array = view._ordered_depth_items(items.duplicate(), legacy)
			var result: Array = view._ordered_depth_items(items.duplicate(), terrain)
			if terrain.has_method(&"ordered_depth_items") and n >= 64 and Engine.get_version_info().hex == 0x040702:
				calls += 1
				if terrain.ordered_depth_items(items) != expected: failures += 1
			for i in n:
				if not is_same(expected[i], result[i]) or not is_same(expected[i], fallback[i]):
					failures += 1
			total += n
	if terrain.has_method(&"ordered_depth_items"):
		for bad: Array in [[null], [[]], [[1]], [[NAN]], [[INF]]]:
			if not terrain.ordered_depth_items(bad).is_empty(): failures += 1
	print("DEPTH3262 ", total, " native=", calls, " failures=", failures)
	view.free()
	quit(int(failures != 0))
