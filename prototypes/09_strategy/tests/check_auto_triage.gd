# 自動の単体回復と状態治療。HPの実数や失った量ではなく、残りの割合で決める。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
var data: Dictionary
var failures := 0


func _initialize() -> void:
	data = Loader.load_all()
	_check(_first(0.6, 0.2), 2, "傷の量が少なくても割合が低い味方")
	_check(_first(0.1, 0.4), 1, "残量の数値が大きくても割合が低い味方")
	_check(_first(0.5, 0.5), 1, "同率なら近い味方")
	_check(_first(0.6, 0.2, 112), 1, "射程外の重傷者は除く")
	_check(_first(0.2, 0.5, 240, 112), 2, "最小射程より近い味方は除く")
	_check(_cure(0.7, 0.2), 2, "治療も重症の遠い味方を優先")
	_check(_cure(0.5, 0.5), 1, "治療で同率なら近い味方")
	_check(_ordinary(), 2, "通常回復も残りHP割合で選ぶ")
	print("auto_triage failures ", failures)
	quit(1 if failures else 0)


func _check(actual: int, expected: int, label: String) -> void:
	print(label, " ", actual, " / ", expected)
	if actual != expected: failures += 1


func _first(near_rate: float, far_rate: float, reach := 240, minimum := 0) -> int:
	var skills := {"mend": {"entry":"root", "name":"試験", "kind":"classic", "parts":{"root":{
		"func":"heal", "attr":"hp", "range":reach, "random_space_min":minimum, "str":{"type":"fix","pct":50}}}}}
	var defs := {
		"medic": data.units.archer.merged({"hp":1000, "attack":0, "move":0, "speed":90, "classic_skills":["mend"]},true),
		"big": data.units.soldier.merged({"hp":10000,"attack":0,"move":0,"speed":0},true),
		"small": data.units.soldier.merged({"hp":1000,"attack":0,"move":0,"speed":0},true)}
	var board := Map.new()
	board.setup(Map.blank_dict(48,32),data.terrains,data.rules,data.objects)
	var squads := []
	for row: Array in [["medic",12,0],["big",15,0],["small",18,0],["big",35,1]]:
		squads.append({"team":row[2],"leader":row[0],"x":row[1],"y":16,"facing":[1,0],"hold":true,"troops":[]})
	var stage := {"_owners":["ally","enemy"], "_attack_team":0, "squads":squads, "combat":"vt",
		"_battle_transform_skills":skills, "vt":{"army_retreat":false, "frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(board,stage,defs,data.rules,17,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,false)
	var hp: PackedFloat32Array = sim.native.get_hp()
	sim.native.adjust_unit_hp(1, hp[1] * (near_rate-1.0))
	sim.native.adjust_unit_hp(2, hp[2] * (far_rate-1.0))
	for i in 180:
		sim.step()
		var events: PackedFloat32Array = sim.native.get_events()
		for j in range(0,events.size(),5):
			if int(events[j]) == 5 and int(events[j+1]) == 0: return int(events[j+2])
	return -1


func _cure(near_rate: float, far_rate: float) -> int:
	var skills := {
		"cure":{"entry":"c","name":"治療","kind":"classic","parts":{"c":{
			"func":"heal","attr":"all","range":320,"str":{"type":"fix","pct":1000}}}},
		"poison":{"entry":"p","name":"毒","kind":"classic","parts":{"p":{
			"func":"missile","speed":24,"range":320,"check":320,"w":24,"h":24,
			"str":{"type":"attack","pct":1},"add":"poi","add_per":100}}}}
	var defs := {
		"medic":data.units.archer.merged({"hp":1000,"attack":0,"move":0,"speed":10,"classic_skills":["cure"]},true),
		"ally":data.units.soldier.merged({"hp":5000,"attack":0,"move":0,"speed":0,"dext":0,"consti":{"poison":0}},true),
		"foe":data.units.soldier.merged({"hp":10000,"attack":100,"move":0,"speed":90,"dext":170,"classic_skills":["poison"]},true)}
	var board := Map.new()
	board.setup(Map.blank_dict(48,40),data.terrains,data.rules,data.objects)
	var squads := []
	for row: Array in [["medic",12,16,0],["ally",15,16,0],["ally",12,22,0],["foe",20,16,1],["foe",12,27,1]]:
		squads.append({"team":row[3],"leader":row[0],"x":row[1],"y":row[2],"facing":[1,0],"hold":true,"troops":[]})
	var stage := {"_owners":["ally","enemy"],"_attack_team":0,"squads":squads,"combat":"vt",
		"_battle_transform_skills":skills,"vt":{"army_retreat":false,"frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(board,stage,defs,data.rules,17,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,true)
	sim.native.adjust_unit_hp(0,-900)
	# 最もHPの低い術者は無毒。両方に毒が入ってから毎刻みHPをそろえる。
	var both := false
	for i in 480:
		if both:
			var hp: PackedFloat32Array = sim.native.get_hp()
			sim.native.adjust_unit_hp(1,5000.0*near_rate-hp[1])
			sim.native.adjust_unit_hp(2,5000.0*far_rate-hp[2])
		sim.step()
		var status: PackedFloat32Array = sim.native.get_vt_status()
		if both and (status[7] > 0 or status[14] > 0):
			if status[7] > 0 and status[14] > 0: return -1
			return 1 if status[7] > 0 else 2
		if not both and status[7]<0 and status[14]<0:
			both = true
	return -1


func _ordinary() -> int:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(15*12)
	walk.resize(heights.size())
	costs.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	battle.set_map(15,12,heights,walk,costs,heights)
	battle.set_rules({"tick_rate":30})
	var caster: int = battle.add_unit_type({"hp":100,"atk":35,"range":4,"radius":0.25,
		"cooldown":1.0,"ranged":true,"ally_heal":{"amount":20}})
	var big: int = battle.add_unit_type({"hp":1000,"range":0,"radius":0.25,"ranged":true})
	var small: int = battle.add_unit_type({"hp":100,"range":0,"radius":0.25,"ranged":true})
	battle.begin(7501)
	battle.add_squad(0,caster,Vector2(5.5,5.5),Vector2.RIGHT)
	battle.add_squad(0,big,Vector2(6.75,5.5),Vector2.RIGHT)
	battle.add_squad(0,small,Vector2(8,5.5),Vector2.RIGHT)
	battle.add_squad(1,big,Vector2(13,5.5),Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0,false)
	battle.set_auto_team(1,false)
	battle.adjust_unit_hp(1,-300)
	battle.adjust_unit_hp(2,-80)
	for i in 60:
		battle.step()
		var healing: PackedFloat32Array = battle.get_heal_events()
		if not healing.is_empty(): return int(healing[1])
	return -1
