# 小さな既知の地図で、範囲選択の境界と比べ方の組み合わせを検証する。
# 画面側の試験と同じ集計に結果を渡す。
extends RefCounted

const RangeSelect := preload("res://scripts/editor/selection_range.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const DEFINITIONS := {"grass": {"category": "草地"}, "meadow": {"category": "草地"}, "rock": {}}
const OUTSIDE := Vector2i(-1, -1)


# 成否と項目名を受け取る集計関数に、条件別の結果を通知する。
static func run(check: Callable) -> void:
	var map := BattleMap.new()
	map.width = 3
	map.height = 3
	map.heights = PackedInt32Array([99,100,101, 100,100,100, 103,100,112])
	map.terrain.assign(["grass","rock","meadow", "rock","grass","rock", "meadow","rock","grass"])
	var config := {"near":false, "height":true, "height_min":99, "height_max":100}
	var mask := _select(map, config)
	check.call(mask.values == PackedFloat32Array([1,1,0, 1,1,1, 0,1,0]), "高さの両端を含む（開始位置なし）")
	config = {"near":false, "slope":true, "slope_min":12, "slope_max":12}
	check.call(_select(map, config).values == PackedFloat32Array([0,0,0, 0,0,1, 0,1,1]), "傾き4方向の最大差")
	config.slope_diagonal = true
	check.call(_select(map, config).values == PackedFloat32Array([0,0,0, 0,1,1, 0,1,1]), "傾き8方向の最大差")
	config = {"near":false, "terrain":true, "ids":["grass","meadow"]}
	var vegetation := PackedFloat32Array([1,0,1, 0,1,0, 1,0,1])
	check.call(_select(map, config).values == vegetation, "複数の地形ID")
	config.ids = []
	config.category = "草地"
	check.call(_select(map, config).values == vegetation, "同じ分類の地形")
	config.category = "従来の地形"
	check.call(_select(map, config).values == PackedFloat32Array([0,1,0, 1,0,1, 0,1,0]), "従来の地形の分類")
	config.ids = ["meadow"]
	check.call(_select(map, config).values == PackedFloat32Array([0,1,1, 1,0,1, 1,1,0]), "地形IDと分類の和集合")
	config.category = "草地"
	config.merge({"height":true, "height_min":99, "height_max":101})
	check.call(_select(map, config).values == PackedFloat32Array([1,0,1, 0,1,0, 0,0,0]), "高さと地形の積集合")
	config.near = true
	check.call(_select(map, config, Vector2i.ZERO).values == PackedFloat32Array([1,0,0, 0,0,0, 0,0,0]), "開始位置との近さも重ねる")
	config.near = false
	var fuzzy := _select(map, config, Vector2i.ZERO, true)
	check.call(fuzzy.values == PackedFloat32Array([1,0,0, 0,0,0, 0,0,0]), "4方向のファジーで飛び地を除く")
	fuzzy = _select(map, config, Vector2i.ZERO, true, true)
	check.call(fuzzy.values == PackedFloat32Array([1,0,1, 0,1,0, 0,0,0]), "8方向のファジーで角をたどる")
	check.call(_select(map, config, Vector2i(1,0), true).is_empty(), "開始マスが条件外ならファジーは空")
	var smooth := RangeSelect.select(map, Vector2i.ZERO, "height", 0, true, true, true, config, DEFINITIONS)
	check.call(smooth.values[4] > 0.5 and smooth.values[4] < 1 and smooth.values[1] == 0, "角の濃淡を適合マスだけに付ける")
	var source := map.heights.duplicate()
	source[4] = 200
	mask = RangeSelect.select(map, OUTSIDE, "height", 0, false, false, false, config, DEFINITIONS, source)
	check.call(mask.values[4] == 0 and map.heights[4] == 100, "渡された高さで調べ、地図の高さを保つ")
	_distance_cases(map, check)


# 地図全体と開始位置つきの選択を同じ条件で比較する。
static func _select(map, config: Dictionary, start := OUTSIDE, connected := false,
		diagonal := false) -> EditorSelectionMask:
	return RangeSelect.select(map, start, "height", 0, connected, diagonal, false, config, DEFINITIONS)


# 左上と右端に異なる対象地形を置き、各マスと対象の座標から直接求めた距離と比較する。
static func _distance_cases(map, check: Callable) -> void:
	map.width = 11
	map.height = 8
	map.terrain.resize(map.width * map.height)
	map.terrain.fill("grass")
	map.heights.resize(map.terrain.size())
	var seeds := [Vector2i(0, 1), Vector2i(10, 6)]
	map.terrain[map.idx(seeds[0])] = "river"
	map.terrain[map.idx(seeds[1])] = "pond"
	for metric in 3:
		for far: bool in [false, true]:
			var ok := true
			for radius: int in [0, 1, 2, 5, 20]:
				var config := {"near":false, "distance":true, "near_ids":["river","pond"],
					"metric":metric, "far":far, "radius":radius}
				var mask := _select(map, config)
				for y in map.height:
					for x in map.width:
						var within := false
						for seed: Vector2i in seeds:
							var delta := (Vector2i(x,y) - seed).abs()
							match metric:
								0: within = within or delta.x + delta.y <= radius
								1: within = within or maxi(delta.x, delta.y) <= radius
								2: within = within or delta.length_squared() <= radius * radius
						if (mask.value(Vector2i(x,y)) > 0) != (within != far): ok = false
			check.call(ok, "近くの地形 %s・%s" % [["4方向","8方向","丸"][metric], "より遠い" if far else "以内"])
