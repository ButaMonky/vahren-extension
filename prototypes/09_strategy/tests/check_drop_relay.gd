# 射程端の静止中継と、上昇・落下で異なる後続の時刻を合成部品で比較する。
# godot --headless --path . --script res://tests/check_drop_relay.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")


# 速度の符号以外は同じ連鎖で検証する。
func _initialize() -> void:
	var data := Loader.load_all()
	var up := _trial(data,-10)
	var down := _trial(data,10)
	var fan := _trial(data, 10, true)
	quit(0 if up and down and fan else 1)


# 4か所に静止した中継から、それぞれ後続を1回だけ出す。
func _trial(data: Dictionary, speed: int, fan := false) -> bool:
	var parts := {
		"root": {"func":"missile", "special":true, "check":320, "time":0, "damage":-2,
			"vt_chain":true, "next_first":true, "next3":["ring"]},
		"ring": {"func":"missile", "range":96, "time":0, "damage":-3,
			"rush":4, "rush_interval":-1, "rush_degree":90, "next_last":true, "next":["relay"], "w":11, "h":6},
		"relay": {"joint_skill":true, "vt_chain":true, "next2":["drop"], "time":0},
		"drop": {"func":"missile", "movetype":"drop", "speed":speed, "height":40, "time":0,
			"vt_chain":true, "next_order":true, "next_last":true, "next2":["tail"], "w":17, "h":6, "damage":-3},
		"tail": {"func":"missile", "time":3, "w":23, "h":6, "damage":-3}}
	if fan:
		parts.ring.erase("next")
		parts.ring.merge({"vt_chain":true, "joint_skill":true, "next_order":true, "next2":["relay"]})
	var skill := {"entry":"root", "name":"往復", "kind":"classic", "parts":parts}
	var defs := {
		"actor":data.units.archer.merged({"hp":1000, "atk":0, "move":0, "speed":85, "classic_skills":["ring"]}, true),
		"target":data.units.soldier.merged({"hp":100000, "atk":0, "move":0, "speed":0}, true)}
	var map := Map.new()
	map.setup(Map.blank_dict(32,32),data.terrains,data.rules,data.objects)
	var squads := [{"team":0, "leader":"actor", "x":12, "y":16, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"target", "x":14, "y":16, "facing":[-1,0], "hold":true, "troops":[]}]
	var stage := {"_owners":["ally","enemy"], "_attack_team":0, "squads":squads, "combat":"vt",
		"_battle_transform_skills":{"ring":skill}, "vt":{"army_retreat":false, "frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(map,stage,defs,data.rules,53,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,false)
	sim.native.adjust_unit_hp(0,-600)

	var points := {}
	var births := []
	var tails := []
	var seen := {}
	var end := -1
	for tick in 360:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var width := int(shots[j*8+5])
			if width == 17:
				end = tick
			if seen.has(ids[j]):
				continue
			seen[ids[j]] = true
			if width == 11:
				var pos := Vector2(shots[j*8+1],shots[j*8+2]) - Vector2(12,16)
				points[pos] = pos.length()
			elif width == 17:
				births.append(tick)
			elif width == 23:
				tails.append(tick)
	print("check_drop_relay: ",speed," points=",points," births=",births," tails=",tails," end=",end)
	if points.size() != 4 or births.size() != 4 or tails.size() != 4:
		return false
	for radius in points.values():
		if absf(radius-3.0) > 0.01:
			return false
	for i in 4:
		if tails[i]-births[i] != (1 if speed < 0 else 6) or end-births[i] != 5:
			return false
	return true
