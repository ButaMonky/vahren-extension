# 編成テストの戦死時付与を合成した隊長2人で比較する。
# HPの境界、別名の戦死者、技の順と再発動、元データの保存を画面なしで確認する。
extends SceneTree
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Grants := preload("res://scripts/test_death_grants.gd")
const Classic := preload("res://scripts/classic_skill.gd")
var failures := 0


# 落ちた箇所をまとめ、途中で次の検査を飛ばさない。
func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("失敗 ", label)


# 切替後に先頭の技が実際に選ばれたことを弾の幅で区別する。
func _graph(width: int) -> Dictionary:
	return {"entry":"bolt", "kind":"classic", "name":"試験弾", "parts":{
		"bolt":{"func":"missile", "check":800, "range":800, "speed":8, "damage":-3,
			"time":50, "w":width, "h":7}}}


# 1人目だけを50%未満にし、別の敵が倒れた場合と指定の兵が倒れた場合を比べる。
func _initialize() -> void:
	var data := Loader.load_all()
	var board := Map.new()
	board.setup(Map.blank_dict(32,32), data.terrains, data.rules, data.objects)
	var graphs := {"before":_graph(13), "gain":_graph(23)}
	var carrier: Dictionary = data.units.archer.merged({"hp":1000, "move":0, "speed":80,
		"classic_skills":["before"], "profile":{"skills":["元"], "skill_icons":["旧"], "skill_details":["元の説明"]}}, true)
	var defs := {"test_slot_0_owner":carrier, "test_slot_1_owner":carrier,
		"test_slot_2_source":data.units.soldier.merged({"hp":1,"speed":0,"move":0,"defense":0}, true),
		"foe":data.units.soldier.merged({"hp":1000000, "speed":200,"attack":5000,"atk":5000,"move":0}, true)}
	var squads := []
	var rules := []
	for i in 2:
		var id := "test_slot_%d_owner" % i
		var row := {"team":0, "leader":id, "x":5, "y":13+i*5, "facing":[1,0], "hold":true, "troops":[]}
		if i == 0:
			row.leader_skill_id = "before"
			row.leader_skill = graphs.before
			row.leader_classic = Classic.resolve(graphs.before,"before",graphs)
		squads.append(row)
		rules.append({"unit":id,"fallen":"source","below":50,"skill":"gain","card":["新","絵","新しい説明"]})
	squads.append({"team":0,"leader":"test_slot_2_source","x":16,"y":16,"facing":[1,0],"hold":true,"troops":[]})
	squads.append({"team":1,"leader":"foe","x":17,"y":16,"facing":[-1,0],"hold":true,"troops":[]})
	var stage := {"_owners":["ally","enemy"],"_attack_team":0,"squads":squads,"combat":"vt",
		"_battle_transform_skills":graphs,"_test_death_grants":rules,"vt":{"army_retreat":false,"frames_per_sec":30}}
	var sim := Sim.new()
	sim.setup(board,stage,defs,data.rules,53,[],{},data.move_types)
	sim.set_auto(0,false)
	sim.set_auto(1,true)
	var original: int = sim.utype[0]
	var boundary: int = sim.utype[1]
	sim.native.adjust_unit_hp(0,-510)
	sim.native.adjust_unit_hp(1,-500)
	sim._pull()
	Grants.apply(sim,sim._death_grants,PackedFloat32Array([1,3,0,0,0]))
	_check(sim.utype[0] == original, "条件外の戦死")
	for tick in 300:
		sim.step()
		if not sim.alive[2]:
			break
	_check(not sim.alive[2], "兵が通常戦闘で倒れた")
	_check(sim.utype[0] != original and sim.utype[1] == boundary, "49%にだけ付与")
	var added: int = sim.utype[0]
	var current: Dictionary = sim.types[added]
	_check(current.classic_skills == ["gain","before"], "先頭に挿入")
	_check(current.profile.skills == ["新","元"] and current.profile.skill_details[0] == "新しい説明", "詳細も同じ順")
	_check(sim.hp[0] == 490 and sim.max_hp[0] == 1000, "HPを維持")
	_check(carrier.classic_skills == ["before"] and carrier.profile.skills == ["元"], "原型を変更しない")
	Grants.apply(sim,sim._death_grants,PackedFloat32Array([1,2,0,0,0]))
	_check(sim.utype[0] == added, "重複付与なし")
	sim.native.adjust_unit_hp(1,-10)
	sim.set_auto(0,true)
	var fired := false
	for tick in 240:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for i in range(0,shots.size(),8):
			if int(shots[i+7]) == 0 and int(shots[i+5]) == 23:
				fired = true
		if fired:
			break
	_check(fired, "追加した技が通常戦闘で発動")
	_check(sim.utype[1] == boundary, "戦死より後のHP低下で付与しない")
	print("check_test_death_grants 失敗 ", failures)
	quit(int(failures > 0))
