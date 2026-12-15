# 通常戦闘の接触後の回復・移動補正と、状態治療の対象を合成部隊で検証。
# godot --headless --path . --script res://tests/check_contact_heal.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
var data: Dictionary
var failures := 0


# どの条件で差が出たかを表示する。
func _check(ok: bool, label: String) -> void:
	if not ok:
		print("失敗 ", label)
		failures += 1


# 入口を1つだけ与え、味方は3マス先、敵は8マス先に固定する。
func _battle(parts: Dictionary, poison := false, self_boost := false) -> Sim:
	var skills := {"test": {"entry":"root", "name":"試験", "kind":"classic", "parts":parts}}
	var defs := {
		"actor": data.units.archer.merged({"hp":1000, "attack":0, "move":0, "speed":90,
			"classic_skills":["test"]},true),
		"ally": data.units.soldier.merged({"hp":5000, "attack":0, "move":0, "speed":0,
			"dext":0, "consti":{"poison":0}},true),
		"foe": data.units.soldier.merged({"hp":100000, "attack":0, "move":1.5, "move_max":150,
			"classic_move_scale":0.015, "speed":0},true)}
	if self_boost:
		defs.actor.merge({"move":1.5,"move_max":150,"classic_move_scale":0.015}, true)
		defs.ally.merge({"move":3.0,"move_max":150,"classic_move_scale":0.015}, true)
	if poison:
		skills["poison"] = {"entry":"p", "name":"毒", "kind":"classic", "parts":{"p":{
			"func":"missile", "speed":24, "range":320, "check":320, "w":24, "h":24,
			"str":{"type":"attack","pct":1}, "add":"poi", "add_per":100}}}
		defs.foe.merge({"classic_skills":["poison"], "attack":100, "speed":40, "dext":170, "move":0},true)
	var board := Map.new()
	board.setup(Map.blank_dict(48,32),data.terrains,data.rules,data.objects)
	var squads := [{"team":0,"leader":"actor","x":12,"y":16,"facing":[1,0],"hold":true,"troops":[]},
		{"team":0,"leader":"ally","x":15,"y":16,"facing":[1,0],"hold":true,"troops":[]},
		{"team":1,"leader":"foe","x":20,"y":16,"facing":[-1,0],"hold":true,"troops":[]}]
	var stage := {"_owners":["ally","enemy"], "_attack_team":0, "squads":squads, "combat":"vt",
		"_battle_transform_skills":skills, "vt":{"army_retreat":false, "frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(board,stage,defs,data.rules,17,[],{},data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,poison)
	sim.native.adjust_unit_hp(0,-600)
	return sim


# 負傷し、毒を受けていない術者は選ばない。味方は毒を受けた直後にHPを満タンに戻す。
func _cure() -> void:
	var sim := _battle({"root":{"func":"heal","attr":"all","range":380,"speed":5,
		"str":{"type":"fix","pct":1000}}},true)
	var poisoned := false
	var restored := false
	var wasted := false
	for tick in 480:
		sim.step()
		var status: float = sim.native.get_vt_status()[7]
		if status < 0:
			poisoned = true
			sim.native.adjust_unit_hp(1,5000)
		elif poisoned and status > 0:
			restored = true
			break
		if not poisoned:
			var shots: PackedFloat32Array = sim.native.get_classic_shots()
			for j in range(7,shots.size(),8):
				if shots[j] == 0:
					wasted = true
	_check(not wasted, "毒なしでは治療を使わない")
	_check(poisoned and restored, "毒の味方を回復")


# 接触した味方に一度だけ回復し、移動補正は原作単位で下限を計算する。
func _initialize() -> void:
	data = Loader.load_all()
	var area := _battle({
		"root":{"func":"missile","special":true,"vt_chain":true,"range":360,"check":360,
			"attack_us":5,"bom":true,"w":320,"h":320,"time":1,"next3":["restore"]},
		"restore":{"func":"heal","attr":"hp","speed":5,"range":320,"str":{"type":"fix","pct":250}}})
	area.native.adjust_unit_hp(1,-2000)
	for tick in 240:
		area.step()
	_check(area.hp[1] == 3250, "味方への回復を一度だけ適用 %s" % area.hp[1])
	for amount: int in [-30,-1000]:
		var sim := _battle({
			"root":{"func":"missile","special":true,"vt_chain":true,"check":360,"range":360,"speed":12,
				"w":32,"h":32,"next3":["slow"],"str":{"type":"fix","pct":1}},
			"slow":{"func":"heal","attr":"move","speed":5,"range":1,"str":{"type":"fix","pct":amount}}})
		for tick in 220:
			sim.step()
		var move: float = sim.native.get_unit_stats()[30]
		_check(is_equal_approx(move,1.05 if amount == -30 else 0.75), "移動補正 %d → %f" % [amount,move])
	# 同じ落下型の移動強化を、単独nextと入口から発動。速い隣人には付与しない。
	var boost := {"func":"heal", "attr":"move", "speed":5, "height":0, "movetype":"drop",
		"gun_delay":"boost*999", "range":0, "str":{"type":"fix","pct":20}}
	for row in [{"root":boost}, {"root":{"func":"missile","check":360,"time":1,"attack_us":7,
			"special":true,"w":32,"h":32,"next":["boost"]},"boost":boost}]:
		var owner := _battle(row,false,true)
		for tick in 120:
			owner.step()
		var stats: PackedFloat32Array = owner.native.get_unit_stats()
		_check(is_equal_approx(stats[8],1.8) and is_equal_approx(stats[19],3.0),
			"自己移動補正、部品数%d、本人%f・味方%f" % [row.size(),stats[8],stats[19]])
	_cure()
	print("check_contact_heal: ", failures, " failed")
	quit(1 if failures else 0)

