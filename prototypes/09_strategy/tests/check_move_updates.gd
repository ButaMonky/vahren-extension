extends SceneTree

var sim = preload("res://scripts/battle_sim.gd").new()
var sent := 0
var failed := false

func set_layer_cells(layer, cells, walk, cost, speed):
	var d = sim.move_defs[sim.move_ids[layer - 2]]
	for n in cells.size():
		var i = cells[n]
		var expected = sim.move_cell(d, i, sim._terrain_ids[sim._selected[i]])
		if walk[n] != expected[0] or cost[n] != expected[1] or speed[n] != PackedFloat32Array([expected[2]])[0]:
			failed = true
	sent += 1

func _initialize():
	sim.native = self
	sim.map = preload("res://scripts/battle_map.gd").new()
	sim._terrain_ids.assign(["land", "sea"])
	sim.map.terrain_defs["land"] = {"tags":["field"], "passable":true, "move_cost":20, "effects":[]}
	sim.map.terrain_defs["sea"] = {"tags":["wet"], "passable":false, "move_cost":50, "effects":["wet"]}
	sim.move_ids.assign(["boat", "foot"])
	for m in sim.move_ids:
		sim.move_defs[m] = {"tags":{"wet":{"enter":m == "boat", "cost_mul":1.3, "speed_mul":0.8}}, "terrains":{"land":{"enter":null, "cost_mul":0.6, "speed_mul":1.1}}, "even":false}
	var cells := PackedInt32Array()
	for i in 400:
		sim._selected.append(i % 2)
		sim.map.void_cells.append((i >> 1) % 2)
		sim.map.blocked.append((i >> 2) % 2)
		sim.map.obj_walk.append((i >> 3) % 2)
		if i < 380:
			sim.map.obj_cost.append((i % 3) * 60)
		cells.append(i)
	for n in [1, 7, 8, 32, 399, 400]:
		sim._update_move_layers(cells.slice(0, n))
	sim.map.obj_cost[0] = 177
	sim._update_move_layers(cells)
	print("move updates sent=", sent, " failed=", failed)
	quit(1 if failed or sent != 14 else 0)
