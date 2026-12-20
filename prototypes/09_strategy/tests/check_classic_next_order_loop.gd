# 入口を100連射して重複を含む next2 の2周目以降を調べる。素材や実在の技に依存しない。
extends SceneTree
const Loader = preload("res://scripts/data_loader.gd")
const Map = preload("res://scripts/battle_map.gd")
const Sim = preload("res://scripts/battle_sim.gd")
var failed=0
func _initialize():
	var data=Loader.load_all()
	for choices in [["a","b","c"],["a","b","a","c"],["a"]]:
		run_case(data,choices)
	quit(1 if failed else 0)

# 色の代わりに子の幅を識別子にする。待ち時間1で同一順を検証する。
func run_case(data,choices):
	var parts={"root":{"func":"missile","vt_chain":true,"special":true,"check":320,"range":320,"speed":0,"time":2,"damage":-3,"next3":["link"],"next_last":true},"link":{"func":"missile","joint_skill":true,"next_order":true,"vt_chain":true,"next2":choices,"range":32,"speed":16,"damage":-3,"next_last":true,"rush":100,"rush_interval":1,"check":400}}
	var sizes={"a":14,"b":21,"c":34}
	for k in sizes:
		parts[k]={"func":"missile","w":sizes[k],"h":8,"time":3,"damage":-3}
	var skill={"entry":"root","name":"順次連射","kind":"classic","parts":parts}
	var defs={"actor":data.units.archer.merged({"hp":1000,"atk":0,"speed":85,"classic_skills":["order"]},true),"target":data.units.soldier.merged({"hp":100000,"atk":0,"speed":0.0},true)}
	var map=Map.new()
	map.setup(Map.blank_dict(24,24),data.terrains,data.rules,data.objects)
	var squads=[{"team":0,"leader":"actor","x":8,"y":12,"facing":[1,0],"hold":true,"troops":[]},
		{"team":1,"leader":"target","x":14,"y":12,"facing":[-1,0],"hold":true,"troops":[]}]
	var stage={"_owners":["ally","enemy"],"_attack_team":0,"squads":squads,"combat":"vt","_battle_transform_skills":{"order":skill},"vt":{"army_retreat":false}}
	var sim=Sim.new()
	sim.setup(map,stage,defs,data.rules,53,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,false)
	sim.native.adjust_unit_hp(0,-600)
	var observed=[]
	var seen={}
	for tick in 360:
		sim.step()
		var shots=sim.native.get_classic_shots()
		var ids=sim.native.get_classic_shot_ids()
		for j in ids.size():
			if seen.has(ids[j]):continue
			seen[ids[j]]=true
			var w=int(shots[8*j+5])
			if sizes.values().has(w):observed.append(w)
	var errors=0
	for j in observed.size():
		if observed[j]!=sizes[choices[j%choices.size()]]:errors+=1
	if observed.size()!=100 or errors:failed+=1
	print("choices ",choices," shots ",observed.size()," wrong ",errors," first ",observed.slice(0,12))
