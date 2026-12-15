# 満 HP の味方を強化する歌の試験。攻撃が届かない位置でも支援技を一覧から探す。
# 自作の射撃・支援技だけを使い、演出用の弾と命中後の能力値を分けて検査する。
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Effects := preload("res://scripts/effect_data.gd")
const Stats := preload("res://scripts/unit_stats.gd")

var data: Dictionary
var passed := 0
var failed := 0


# 同じ射程と配置で、一覧の順序、味方の位置、上昇限度だけを変える。
func _initialize() -> void:
	data = Loader.load_all()
	var near := _run(1, 4, 120)
	_check(near.shots > 0 and near.first_shot == near.first_change, "発射時に強化する")
	_check(near.bend >= 2.9 and near.peak >= 85, "直線上から横に外れ、高さも上がる")
	_check(near.arrival > near.first_change and near.icons == 1, "到着時に1回だけ表示する")
	_check(near.full and near.attack == 120, "満 HP の味方を攻撃 100 から上限 120 まで強化")
	_check(near.shots == 1, "上限に達した味方には繰り返し撃たない")
	var last := _run(10, 4, 120)
	_check(last.full and last.shots > 0 and last.attack == 120, "先頭9技が届かなくても10番目の歌を選ぶ")
	var far := _run(1, 20, 120)
	_check(far.shots == 0 and far.attack == 100, "射程外の味方は対象にしない")
	var capped := _run(1, 4, 100)
	_check(capped.shots == 0 and capped.attack == 100, "最初から上限なら強化しない")
	print("check_classic_song: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 別の条件の成否も確かめるため、最後まで試験する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 最後だけ強化の技。他は遠方の敵に届かない飛び道具。
func _performer(index: int) -> Dictionary:
	var row := {"team": 0, "leader": "singer", "x": 6, "y": 8, "facing": [1, 0], "hold": true,
		"troops": [], "leader_classic_more": []}
	for i in index:
		var id := "song_%d" % i
		var part := {"func": "missile", "check": 96 + i, "range": 96 + i, "speed": 6, "w": 12, "h": 12,
			"str": {"type": "fix", "pct": 1}}
		if i == index - 1:
			part = {"func": "heal", "attr": "attack", "range": 320, "speed": 5, "w": 24, "h": 24,
				"str": {"type": "fix", "pct": 50}}
		var skill := {"name": id, "kind": "classic", "entry": "p", "parts": {"p": part}}
		var resolved := Classic.resolve(skill, id, {id: skill})
		if i == 0:
			row["leader_skill"] = skill
			row["leader_classic"] = resolved
		else:
			row.leader_classic_more.append({"skill": skill, "classic": resolved})
	return row


# 術者自身は強化上限に置き、判定対象を味方一人に絞る。
func _run(index: int, distance: int, cap: int) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	var base: Dictionary = data.units.soldier.merged({"hp": 10000, "attack": 100, "attack_max": 100,
		"speed": 100, "move": 0, "hprec": 0}, true)
	units["singer"] = base
	units["listener"] = base.merged({"attack_max": cap}, true)
	units["target"] = base.duplicate()
	var squads := [_performer(index),
		{"team": 0, "leader": "listener", "x": 6 + distance, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "target", "x": 55, "y": 8, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["left", "right"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"vt": {"army_retreat": false, "attack_ai": ["auto", "auto"], "frames_per_sec": 30}}
	stage["_support_images"] = {"attack":"test.png"}
	var board := Map.new()
	board.setup(Map.blank_dict(60, 24), data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(board, stage, units, data.rules.duplicate(true), 53, [], Effects.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	var singer: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var listener: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var offset: int = listener * Stats.STAT_NAMES.size() + Stats.STAT_NAMES.find("attack")
	var result := {"shots": 0, "first_shot": -1, "first_change": -1, "attack": 100, "full": true, "peak":0.0, "bend":0.0, "arrival":-1, "icons":0}
	var seen := {}
	for tick in 900:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		var looks: PackedFloat32Array = sim.native.get_classic_shot_looks()
		if not sim.support_icons.is_empty():
			result.arrival = tick
			result.icons += sim.support_icons.size()
			sim.support_icons.clear()
		for i in ids.size():
			result.peak = maxf(result.peak, looks[i * 4])
			result.bend = maxf(result.bend, absf(shots[i * 8 + 2] - 8.0))
			if int(shots[i * 8 + 7]) != singer or seen.has(ids[i]):
				continue
			seen[ids[i]] = true
			if result.first_shot < 0:
				result.first_shot = tick
		result.attack = roundi(sim.native.get_unit_stats()[offset])
		if result.first_change < 0 and result.attack > 100:
			result.first_change = tick
		if sim.hp[listener] < sim.max_hp[listener]:
			result.full = false
	result.shots = seen.size()
	return result
