# 通常戦闘で明示した目標が親の角度を上書きしないかを、合成した負速度の連結弾で確認する。
# godot --headless --path . --script res://tests/check_joint_reverse.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")


# 外向きに飛ぶ8発が、射程に達した場所から2種類の子を順次出す。
func _initialize() -> void:
	var data := Loader.load_all()
	var parts := {
		"root": {"func":"missile", "special":true, "check":320, "time":2, "joint_skill":true, "next":["fan"]},
		"fan": {"func":"missile", "joint_skill":true, "vt_chain":true, "next_order":true,
			"next2":["a","b","a","b","a","b","a","b"], "range":128, "speed":8,
			"rush":8, "rush_interval":3, "rush_degree":45, "w":11, "h":6},
		"a": {"func":"missile", "speed":-1, "range":48, "w":17, "h":6, "damage":-3},
		"b": {"func":"missile", "speed":-2, "range":54, "w":23, "h":6, "damage":-3}}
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

	# 同じ弾の最初と最後の描画座標を比較。角度の符号と移動方向の反転を区別する。
	var origin := Vector2(12,16)
	var start := {}
	var finish := {}
	var sizes := []
	var aligned := 0
	for tick in 360:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var w := int(shots[j*8+5])
			if w != 17 and w != 23:
				continue
			var pos := Vector2(shots[j*8+1],shots[j*8+2]) - origin
			if not start.has(ids[j]):
				start[ids[j]] = pos.length()
				sizes.append(w)
				var heading := Vector2(shots[j*8+3],shots[j*8+4])
				if pos.normalized().dot(heading) > 0.999:
					aligned += 1
			finish[ids[j]] = pos.length()
	var inward := 0
	for id in start:
		if start[id] - finish[id] > 1.0:
			inward += 1
	print("check_joint_reverse: sizes=", sizes, " aligned=", aligned, " inward=", inward)
	quit(0 if sizes == [17,23,17,23,17,23,17,23] and aligned == 8 and inward == 8 else 1)

