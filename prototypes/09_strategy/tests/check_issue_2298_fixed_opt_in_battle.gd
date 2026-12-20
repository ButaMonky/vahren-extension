extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Editor := preload("res://scripts/strategy/classic_skill_editor.gd")
var base: Dictionary

func _initialize() -> void:
	base = Loader.load_all()
	var old := OS.get_environment("EXPECT_2298_STOCK") == "1"
	var ok := check_editor()
	var results := []
	var fixture := [
		[2,100.0,true,200.0,100.0],
		[2,100.0,null,200.0,200.0],
		[2,100.0,"on",200.0,200.0],
		[7,100.0,true,60.0,100.0],
		[7,100.0,false,60.0,60.0],
		[0,100.0,true,50000.0,50000.0],
		[10,100.0,true,0.0,0.0],
		[2,0.0,true,0.0,0.0],
		[2,40.0,true,40.0,40.0],
	]
	for i in fixture.size():
		var case: Array = fixture[i]
		var heal := i == fixture.size()-1
		var hit := probe(int(case[0]),float(case[1]),case[2],heal)
		var expected: float = case[3] if old else case[4]
		var pass_one := hit.size() == 7
		if pass_one:
			var hp_want: float = hit[1] + expected * hit[6] if heal else maxf(0.0, hit[1] - expected * hit[6])
			pass_one = hit[0] == expected and hit[2] == hp_want and hit[3] > 0 and hit[4] == (5 if heal else 0) and hit[5] == 1 and hit[6] >= 1
		results.append(pass_one)
		print("FIXED_STAGE_REGISTERED ",[case[0],case[1],case[2],heal,hit,expected,pass_one])
		ok = ok and pass_one
	print("FIXED_STAGE_SUMMARY ",[old,results.count(true),results.size(),ok])
	quit(0 if ok else 1)

func graph_with(power: float, mark: Variant, heal: bool) -> Dictionary:
	var part := {"func":"heal" if heal else "missile","str":{"type":"fix","pct":power},
		"attr":"hp" if heal else "dark","check":160.0,"range":160.0,"speed":5.0 if heal else 12.0,
		"w":22.0,"h":22.0,"onehit":true,"time":90.0}
	if mark != null:
		part.vt_fixed_power = mark
	return {"kind":"classic","name":"Fixture","entry":"entry","parts":{"entry":part}}

func check_editor() -> bool:
	var good := 0
	for val in [true,false,1,"on",null]:
		var skill := graph_with(100.0,val,false)
		var work := {"battle_skills":{"fixture":skill}}
		var ui := Editor.new(work,"fixture")
		var hidden := ui.find_child("ClassicField_vt_fixed_power",true,false) == null
		var warned := ui.find_child("ClassicUnknownFields",true,false) != null
		var moved := ui.rename_part("entry","renamed")
		var same := is_same(work.battle_skills.fixture.parts.renamed.get("vt_fixed_power"),val) if moved else false
		var textual := Classic.lua_text(skill,"fixture").contains("vt_fixed_power = true")
		var fields := Classic.native_part(skill.parts.renamed,{})
		var wanted := is_same(val,true)
		if hidden and not warned and moved and same and textual == wanted and fields.has("vt_fixed_power") == wanted:
			good += 1
		else:
			print("FIXED_EDITOR_MISS ",[val,hidden,warned,moved,same,textual,fields.has("vt_fixed_power")])
		ui.side.free()
		ui.free()
	print("FIXED_EDITOR_META ",good,"/5")
	return good == 5

func probe(tier: int, power: float, mark: Variant, heal: bool) -> Array:
	var stats := {"hp":7000.0,"attack":0.0,"defense":0.0,"move":0.0,"speed":0.0,"radius":0.25}
	var ids := {"fix_source":stats.duplicate(true),"fix_target":stats.merged({"consti":{"dark":tier}},true),"fix_dummy":stats.duplicate(true)}
	var vt := {"damage_min":1.0,"damage_max":1.0,"lethal_damage":50000.0,"frames_per_sec":25}
	var cfg: Dictionary = base.rules.merged({"combat":"vt","vt":vt},true)
	var board := Map.new()
	board.setup(Map.blank_dict(25,24),base.terrains,cfg,base.objects)
	var graph := graph_with(power,mark,heal)
	var stage := {"_owners":["left","right"],"_attack_team":0,"combat":"vt","vt":vt,
		"unit_defs":ids,"_battle_transform_skills":{"fixture":graph},
		"squads":[
			{"team":0,"leader":"fix_source","leader_skill_id":"fixture","leader_skill":graph,"leader_classic":Classic.resolve(graph,"fixture",{"fixture":graph}),"x":6.0,"y":8.0,"hold":true,"facing":[1,0],"troops":[]},
			{"team":0 if heal else 1,"leader":"fix_target","x":6.9,"y":8.0,"hold":true,"facing":[1,0],"troops":[]},
			{"team":1,"leader":"fix_dummy","x":20.0,"y":20.0,"hold":true,"facing":[1,0],"troops":[]}
		]}
	var sim := Sim.new()
	sim.setup(board,stage,Loader.units_for(stage),cfg,7,[],{},base.move_types)
	sim.set_auto(0,false)
	sim.set_auto(1,false)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var target: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var registered := int(sim._classic_ref_index.get("fixture#entry",-1))
	if registered<0: return []
	if heal: sim.native.adjust_unit_hp(target,-100.0)
	var hp: float = sim.native.get_hp()[target]
	var fired: int = sim.native.fire_classic_part(registered,caster,target,-1,false,false)
	for tick in range(1,130):
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		var count := 0
		var value := 0.0
		var per := 0.0
		for p in range(0,ev.size(),5):
			var kind := int(ev[p])
			if int(ev[p+1])==caster and int(ev[p+2])==target and kind == (5 if heal else 0):
				count += 1
				value += ev[p+4]
				per = ev[p+4]
		if count > 0:
			return [per if is_equal_approx(per * count,value) else -999.0,hp,sim.hp[target],tick,5 if heal else 0,fired,count]
	return []
