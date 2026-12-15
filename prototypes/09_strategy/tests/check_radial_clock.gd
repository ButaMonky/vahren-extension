# 親の放射角と保存した目標を同時に渡し、円運動から直進に切り替える合成試験。
extends SceneTree
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

func _initialize() -> void:
	var data := Loader.load_all()
	var expanding := _trial(data,false)
	var fixed := _trial(data,true)
	quit(0 if expanding and fixed else 1)


# 固定半径で周回し続ける場合と、拡大して次へ渡す場合を分ける。
func _trial(data: Dictionary, fixed: bool) -> bool:
	var parts := {
		"root":{"func":"missile","special":true,"check":400,"time":0,"next_last":true,
			"rush":4,"rush_degree":90,"rush_interval":-1,"damage":-3,"next":["orbit"]},
		"orbit":{"func":"missile","homing":"origin","movetype":"circle","yorozu":"type*1,radius*20",
			"range":96,"height":200,"speed":12,"w":17,"h":17,"damage":-3,
			"next_last":true,"next":["line"],"send_target":true},
		"line":{"func":"missile","range":180,"speed":4,"w":23,"h":23,"damage":-3}}
	if fixed:
		parts.orbit.height = 0
		parts.orbit.homing = "on"
	var skill := {"entry":"root","name":"周回","kind":"classic","parts":parts}
	var defs := {
		"actor":data.units.archer.merged({"hp":1000, "atk":0, "move":0, "speed":85, "classic_skills":["ring"]}, true),
		"target":data.units.soldier.merged({"hp":100000, "atk":0, "move":0, "speed":0}, true)}
	var map := Map.new()
	map.setup(Map.blank_dict(32,32),data.terrains,data.rules,data.objects)
	var squads := [{"team":0, "leader":"actor", "x":12, "y":16, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"target", "x":22, "y":16, "facing":[-1,0], "hold":true, "troops":[]}]
	var stage := {"_owners":["ally","enemy"], "_attack_team":0, "squads":squads, "combat":"vt",
		"_battle_transform_skills":{"ring":skill}, "vt":{"army_retreat":false, "frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(map,stage,defs,data.rules,53,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,false)
	sim.native.adjust_unit_hp(0,-600)
	var center := Vector2(12,16)
	var first := {}
	var exits := {}
	var aligned := 0
	for tick in 180:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var w := int(shots[j*8+5])
			var pos := Vector2(shots[j*8+1],shots[j*8+2])
			var offset := (pos-center)*32.0
			if w == 17 and offset.length() > 1 and not first.has(ids[j]):
				first[ids[j]] = offset.round()
			if w == 23 and not exits.has(ids[j]):
				exits[ids[j]] = offset.length()
				var heading := Vector2(shots[j*8+3],shots[j*8+4])
				if heading.dot((Vector2(22,16)-pos).normalized()) > 0.999:
					aligned += 1
	if fixed:
		var orbiting := 0
		var final: PackedFloat32Array = sim.native.get_classic_shots()
		for i in int(final.size()/8):
			if int(final[i*8+5]) != 17:
				continue
			var p := Vector2(final[i*8+1],final[i*8+2])
			if absf(p.distance_to(center)*32.0 - 20.0) < 0.01:
				orbiting += 1
		sim.native.adjust_unit_hp(0,-99999)
		sim.step()
		var removed: bool = sim.native.get_classic_shots().is_empty()
		print("周回維持 ",orbiting," 退場後消滅 ",removed)
		return orbiting == 4 and exits.is_empty() and removed
	var quadrants := {}
	for v: Vector2 in first.values():
		quadrants[v.sign()] = true
	var ok := quadrants.size() == 4 and aligned == 4 and exits.size() == 4
	for distance: float in exits.values():
		ok = ok and distance >= 94 and distance <= 101
	print("check_radial_clock ",first," ",exits," aligned=",aligned)
	return ok
