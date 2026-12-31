extends SceneTree

const Map = preload("res://scripts/battle_map.gd")
const Shots = preload("res://scripts/object_shots.gd")
const Under = preload("res://scripts/object_under.gd")

func _initialize():
	var m = Map.new()
	m.width = 40
	m.height = 32
	m.obj_walk.resize(1280)
	m.obj_walk.fill(1)
	m.obj_add.resize(1280)
	m.obj_add.fill(18)
	var native = ClassDB.instantiate("BattleNative")
	if not native.has_method("object_grid_candidates"):
		print("SKIP: 旧DLLの全件走査は check_object_shots と check_bridge_two_level で確認")
		quit()
		return
	var defs = [{}, {"gate":"own"}, {"closed_in_battle":true}, {"blocks_shots":true},
		{"cover":60}, {"walkable":true,"under":true,"height":18}, {"broken":{"blocks_shots":true,"cover":80}},
		{"broken":{"walkable":true,"under":true,"height":18}}, {"states":{"burnt":{"cover":75}}},
		{"states":{"damaged":{"under":true,"walkable":true,"height":18}}},
		{"ghost":true,"under":true,"cover":70}, {"decal":true,"blocks_shots":true},
		{"lift":32,"blocks_shots":true}, {"gate":"own","under":true,"blocks_shots":true}]
	var statuses = ["normal", "damaged", "broken", "burnt"]
	for i in 168:
		var d = defs[i % defs.size()]
		m.objects.append({"id":str(i),"def":d,"x":i%23,"y":i%13,"dir":0,"h":-1,"base":0,"team":i%3,"state":statuses[(i/defs.size())%4]})
	for turn in 5:
		var groups = native.object_grid_candidates(m.objects)
		if groups.size()!=3 or Shots.grids(m)!=Shots.grids(m,groups[1]) or Under.under_cells(m)!=Under.under_cells(m,groups[2]) or gates(m.objects)!=gates(groups[0]):
			push_error("grid mismatch at "+str(turn))
			quit(1)
			return
		print("grid ",turn," ",m.objects.size()," ",groups[0].size()," ",groups[1].size()," ",groups[2].size())
		if turn >= 3 and (not groups[0].is_empty() or not groups[1].is_empty() or not groups[2].is_empty()):
			quit(3)
			return
		if turn == 0 and (gates(groups[0]).is_empty() or Shots.grids(m)[0].is_empty() or Under.under_cells(m).is_empty()):
			quit(2)
			return
		if turn == 1: m.objects.reverse()
		if turn == 2: m.objects.clear()
		if turn == 3: m.objects.append({"id":"test","def":{},"x":1,"y":2,"base":0,"state":"normal"})
		for ob in m.objects: ob.state = "broken"
	print("candidate grids OK")
	quit()

func gates(objects):
	var result := []
	for ob in objects:
		if Map.gate_mode(ob) == "own": result.append(ob.id)
	return result
