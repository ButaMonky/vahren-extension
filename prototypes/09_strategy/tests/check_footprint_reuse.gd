# 積み上げの短縮経路を、従来どおり物ごとの足場を列挙した結果と比べる。
# 同じマスへの重ね置き、門の所属、マス別の足場、破壊後と範囲外を含む。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")


func _initialize() -> void:
	var map := MapModel.new()
	map.width = 64
	map.height = 48
	var defs := [
		{"passable": true, "move_cost": 52},
		{"passable": false, "move_cost": 97},
		{"gate": "own", "move_cost": 21},
		{"gate": "closed", "move_cost": 42},
		{"walkable": true, "height": 8},
		{"footing": {"0,0": 7, "1,0": "block"}, "move_cost": 11},
		{"passable": false, "broken": {"passable": true, "move_cost": 64}},
		{"passable": true}
	]
	for def: Dictionary in defs:
		def.cells = [[0, 0], [1, 0]]
	for i in 2584:
		map.objects.append({"x": i % 65 - 1, "y": i / 65, "def": defs[i % defs.size()], "team": i % 3})
	for phase in 4:
		map._auto_frozen = phase >= 2
		map.gates_closed = phase % 2 == 1
		for ob: Dictionary in map.objects:
			ob.state = "broken" if phase >= 2 and ob.def.has("broken") else "normal"
		var start := Time.get_ticks_usec()
		map.rebuild_objects()
		print("rebuild us ", Time.get_ticks_usec() - start)
		if not _matches(map):
			push_error("足場と積み上げの結果が異なる %d" % phase)
			quit(1)
			return
	print("footprint reuse OK")
	quit()


# 基準は公開の足場列挙で、土台は置いた順に計算する。
func _matches(map: MapModel) -> bool:
	var add := PackedInt32Array()
	var cost := PackedInt32Array()
	var walk := PackedByteArray()
	var blocked := PackedByteArray()
	add.resize(map.width * map.height)
	cost.resize(add.size())
	walk.resize(add.size())
	blocked.resize(add.size())
	for ob: Dictionary in map.objects:
		var base := 0
		for c in map.object_cells(ob):
			if map.in_bounds(c): base = maxi(base, add[map.idx(c)])
		if base != ob.base: return false
		var weight := MapModel.object_move_cost(MapModel.obj_props(ob))
		for entry: Array in map.object_footprint(ob):
			if not map.in_bounds(entry[0]): continue
			var i := map.idx(entry[0])
			if entry[1] != "block": cost[i] = maxi(cost[i], weight)
			if entry[1] == "walk":
				add[i] = base + entry[2]
				walk[i] = 1
				blocked[i] = 0
			elif entry[1] == "block": blocked[i] = 1
	return add == map.obj_add and cost == map.obj_cost and walk == map.obj_walk and blocked == map.blocked
