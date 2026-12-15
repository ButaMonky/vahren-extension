# テスト戦闘の攻撃 AI を、自作の回数付き飛び道具と連鎖召喚で確認する。
# 同じ配置・同じ種で両軍の選択だけを入れ替え、片方の設定が他方に漏れないかを見る。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Effects := preload("res://scripts/effect_data.gd")
const LEFT := ["auto", "cautious"]
const RIGHT := ["cautious", "auto"]

var data: Dictionary
var passed := 0
var failed := 0


# 発動の有無はダメージ量ではなく、術者ごとの弾の番号か召喚された人数で調べる。
func _initialize() -> void:
	data = Loader.load_all()
	_check(_saved_mp(200) == 3, "直接召喚枠0でも近接攻撃中に余剰MPで連鎖召喚を1回使える")
	_check(_saved_mp(100) == 2, "消費MP未満なら召喚しない")
	_check(_shots(LEFT) == [1, 0], "満 HP で味方だけ自動、1 回が上限")
	_check(_shots(RIGHT) == [0, 1], "設定だけを反転して敵だけ自動")
	_check(_shots([]) == [0, 0], "未指定なら従来どおり満 HP で温存")
	_check(_shots([], 0.4) == [1, 1], "未指定でも HP 40% なら両軍発動")
	_check(_shots(["cautious", "cautious"], 0.4) == [1, 1], "両軍とも慎重でも HP 40% なら発動")
	_check(_shots(LEFT, 1.0, true)[0] == 0, "自動でも移動力 0 の標的には撃たない")
	_check(_shots(LEFT, 1.0, true, false, true)[0] == 1, "明示指定の練習標的だけは移動力 0 でも撃つ")
	_check(_shots(LEFT, 1.0, true, true, true)[0] == 0, "練習標的でも密集度の条件を保つ")
	_check(_shots(LEFT, 1.0, false, true)[0] == 0, "標的の近くに 2 人中 1 人だけなら 80% 未満")
	_check(_summons(LEFT) == 1, "自動なら満 HP でも静止した標的に対し連鎖召喚")
	_check(_summons(RIGHT) == 0, "慎重なら満 HP では連鎖召喚を温存")
	_check(_summons(RIGHT, 0.4) == 1, "慎重でも HP 40% なら連鎖召喚")
	_check(_summons([]) == 1, "未指定なら既存の連鎖召喚の挙動を保つ")
	print("check_attack_ai: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 一つ失敗してもほかの条件を調べる。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 召喚は演出用の無威力弾を入口にする。攻撃の弾とは異なる条件で選ばれる。
func _skill(summon: bool) -> Dictionary:
	var entry := {"func": "missile", "check": 320, "range": 320, "special": 1, "w": 16, "h": 16}
	var parts := {"entry": entry}
	if summon:
		entry.merge({"time": 8, "speed": 0, "damage": -2, "next_last": true, "next3": ["child"]})
		parts["child"] = {"func": "summon", "add": "child_unit", "summon_level": 50}
	else:
		entry.merge({"speed": 6, "str": {"type": "fix", "pct": 1}, "time": 80})
	return {"name": "自動選択の試験", "kind": "classic", "entry": "entry", "parts": parts}


# 新方式の move を変え、行動の速さ speed は変えない。隊形を止めて距離を保つ。
func _battle(modes: Array, health: float, stationary: bool, sparse: bool, summon: bool, practice := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	var base: Dictionary = data.units.soldier.merged({"hp": 10000, "move": 1.0, "speed": 100.0,
		"atk": 1, "summon_max": 1, "hprec": 0}, true)
	units["left_unit"] = base
	units["right_unit"] = base.merged({"move": 0.0 if stationary else 1.0}, true)
	if practice:
		units.right_unit.test_special_target = true
	units["child_unit"] = base.duplicate()
	var board := Map.new()
	board.setup(Map.blank_dict(60, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "left_unit", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "right_unit", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	for side in 2:
		if side == 1 and summon:
			continue
		var skill := _skill(summon)
		var id := "test_ai_%d" % side
		squads[side]["leader_skill"] = skill
		squads[side]["leader_classic"] = Classic.resolve(skill, id, {id: skill})
	if sparse:
		squads.append({"team": 1, "leader": "right_unit", "x": 50, "y": 8, "facing": [-1, 0], "hold": true, "troops": []})
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"vt": {"frames_per_sec": 30, "army_retreat": false}}
	if not modes.is_empty():
		stage.vt["attack_ai"] = modes.duplicate()
	var sim := Sim.new()
	sim.setup(board, stage, units, data.rules.duplicate(true), 43, [], Effects.effects_v2(data.effects), data.move_types)
	for side in 2:
		sim.set_auto(side, true)
		var leader: int = sim.squad_leader[sim.stage_squad_ids[side]]
		if health < 1.0:
			sim.native.adjust_unit_hp(leader, -sim.max_hp[leader] * (1.0 - health))
	return sim


# 弾が何刻みも残っていても同じ番号なら一発と数える。
func _shots(modes: Array, health := 1.0, stationary := false, sparse := false, practice := false) -> Array:
	var sim := _battle(modes, health, stationary, sparse, false, practice)
	var seen := [{}, {}]
	for tick in 600:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for i in ids.size():
			var owner := int(shots[i * 8 + 7])
			for side in 2:
				if owner == sim.squad_leader[sim.stage_squad_ids[side]]:
					seen[side][ids[i]] = true
	return [seen[0].size(), seen[1].size()]


# 入口の演出だけで終わらず、実際に新しい兵が出たかを見る。
func _summons(modes: Array, health := 1.0) -> int:
	var sim := _battle(modes, health, true, false, true)
	var before: int = sim.n
	for tick in 600:
		sim.step()
	return sim.n - before


# 初回の一度だけ負の消費でMPを得る。以後、先頭の無消費近接技も常に届く。
func _saved_mp(gain: int) -> int:
	var charge := _skill(false)
	charge.parts.entry.mp = -gain
	var normal := {"kind":"classic", "name":"近接", "entry":"p", "parts":{"p":{"func":"sword", "range":80}}}
	var call := _skill(true)
	call.parts.entry.mp = 250
	var graphs := {"charge_once":charge, "normal":normal, "call":call}
	var units := {"actor":data.units.soldier.merged({"hp":10000, "mp":100, "mprec":0,
		"move":0, "speed":100, "summon_max":0, "classic_skills":["charge_once","normal","call"]}, true),
		"target":data.units.soldier.merged({"hp":100000, "move":0, "speed":0, "test_special_target":true}, true),
		"child_unit":data.units.soldier.merged({"move":0, "speed":0}, true)}
	var board := Map.new()
	board.setup(Map.blank_dict(24,24), data.terrains, data.rules, data.objects)
	var squads := [{"team":0, "leader":"actor", "x":8, "y":8, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"target", "x":9, "y":8, "facing":[-1,0], "hold":true, "troops":[]}]
	var stage := {"_owners":["a","b"], "_attack_team":0, "squads":squads, "combat":"vt",
		"_battle_transform_skills":graphs, "vt":{"unit_summon_min":0, "army_retreat":false, "attack_ai":LEFT}}
	var sim := Sim.new()
	sim.setup(board,stage,units,data.rules.duplicate(true),43,[],Effects.effects_v2(data.effects),data.move_types)
	sim.set_auto(0,true)
	sim.set_auto(1,false)
	for tick in 400:
		sim.step()
	return sim.n
