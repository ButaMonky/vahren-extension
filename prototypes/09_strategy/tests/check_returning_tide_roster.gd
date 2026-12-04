# 「返し潮の灯台」の人材データを作品へ合わせ、通常戦闘の部隊と技を解決する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const FIXTURE := "res://data/strategy/fixtures/returning_tide_roster.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(FileAccess.file_exists(FIXTURE), "作品に差し込む人材データがある"):
		_finish()
		return
	var part: Dictionary = Loader.load_json(FIXTURE)
	var scenario := _test_world()
	scenario.merge(part, true)
	var problem := Document.validate(scenario)
	if not _check(problem.is_empty(), "既存の作品検査に合格　%s" % problem):
		_finish()
		return
	var doc := Document.new()
	doc.data = scenario
	var snapshot := "user://check-returning-tide-roster-%d.json" % Time.get_ticks_usec()
	var reopened := Document.new()
	var roundtrip := doc.save(snapshot) == OK and reopened.open(snapshot) == OK
	if FileAccess.file_exists(snapshot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(snapshot))
	if not _check(roundtrip and reopened.data.persons == part.persons and reopened.data.unit_defs == part.unit_defs
			and reopened.data.battle_skills == part.battle_skills, "作品の保存と再読込で人材・兵種・技が一致"):
		_finish()
		return
	scenario = reopened.data
	var ids: Array = part.persons.map(func(person: Dictionary) -> String: return person.id)
	ids.sort()
	_check(ids == ["e_line", "e_patrol", "e_reserve", "fumi", "haku", "ino", "muro", "nagi", "osagi",
		"razu", "ren", "saya", "sui", "toma", "w_line", "w_patrol", "w_reserve"], "台本の人物17人を重複なしで収録")
	var effects := Loader.effects_for(scenario)
	var units := Loader.units_for(scenario)
	var core = Strategy.make_core(scenario)
	core.new_game(642)
	for person: Dictionary in scenario.persons:
		var skill: Dictionary = part.battle_skills.get(person.battle_skill, {})
		var kind: String = skill.get("kind", "")
		_check(scenario.bases.any(func(base: Dictionary) -> bool:
			return base.id == person.base and base.owner == person.faction), "%s は初期の自領に所属" % person.id)
		_check(Skill.valid(skill, effects) and Skill.apply(units[person.leader], skill).has(kind),
			"%s の隊長の技を戦闘形式に変換" % person.id)
		if person.troops > 0:
			_check(core.can_hire_type(person, person.troop).is_empty(), "%s の配下兵種は補充可能" % person.id)
	_check(core.recruit("ren", "boat_union") != "", "所属中のレンは通常の登用では加入しない")
	_check_sides(core, "west", ["saya", "w_line"], "fumi", ["nagi", "w_reserve"])
	_check_sides(core, "east", ["toma", "e_line"], "sui", ["ino", "e_reserve"])
	_finish()


# 拠点と道だけの検査用世界をメモリ上で作る。製品の作品や地図は編集しない。
func _test_world() -> Dictionary:
	var document := Document.new()
	document.begin_new()
	var routes := {
		"west_quay": "boat_union", "west_reed": "shore_watch", "west_slip": "boat_union",
		"east_lodge": "beacon_watch", "east_flat": "shore_watch", "east_slip": "beacon_watch",
		"signal_post": "shore_watch", "salt_store": "shore_watch", "shoal_mooring": "sill_order",
		"tide_keep": "sill_order",
	}
	var bases: Array = []
	for id: String in routes:
		bases.append({"id": id, "name": id, "owner": routes[id], "x": bases.size() * 40, "y": 50,
			"kind": "castle" if id == "tide_keep" else "town", "region": "center", "income": 0, "tags": [],
			"maps": {"default": "maps/st_castle.json" if id == "tide_keep" else "maps/st_field.json"}})
	document.data.bases = bases
	document.data.roads = [["west_quay", "west_reed"], ["east_lodge", "east_flat"]]
	document.data.factions = [
		{"id": "boat_union", "name": "舟組", "capital": "west_quay", "player": true, "initiative": 70},
		{"id": "beacon_watch", "name": "烽火隊", "capital": "east_lodge", "initiative": 60},
		{"id": "shore_watch", "name": "番衆", "capital": "salt_store", "neutral": true},
		{"id": "sill_order", "name": "潮門衆", "capital": "shoal_mooring", "neutral": true},
	]
	return document.data


func _check_sides(core, side: String, main: Array, scout: String, reserves: Array) -> void:
	var west := side == "west"
	var field := "west_reed" if west else "east_flat"
	var slip := "west_slip" if west else "east_slip"
	var patrol := "w_patrol" if west else "e_patrol"
	var s: Dictionary = core.scenario.duplicate(true)
	for faction: Dictionary in s.factions:
		faction["player"] = faction.id == ("boat_union" if west else "beacon_watch")
	core = Strategy.make_core(s)
	core.new_game(642)
	_check(core.can_attack(main, field).is_empty(), "%s の主力が野戦へ出撃できる" % side)
	_check_stage(core, main, field, [patrol], 16)
	_check_stage(core, [scout], field, [patrol], 1)
	_check(not core.can_attack(reserves, "tide_keep").is_empty(), "%s の予備隊は浮上前に攻城へ出られない" % side)
	# #600・#601 が適用する予定の結果を検査用の世界に用意してから、通常の戦闘設定を作る。
	core.bases["signal_post"]["owner"] = "sill_order"
	core.persons["ren"]["faction"] = "sill_order"
	for person_id in ["razu", "muro"]:
		core.persons[person_id]["base"] = "tide_keep"
	core.roads[slip].append("tide_keep")
	core.roads["tide_keep"].append(slip)
	_check(core.persons["ren"].base == "signal_post" and core.persons["ren"].troops == 7
		and core.persons["osagi"].faction == "shore_watch", "%s の乗っ取り後もレンの隊とオサギの所属を区別" % side)
	_check(core.can_attack(reserves, "tide_keep").is_empty(), "%s の予備隊が浮上後の攻城へ出撃できる" % side)
	_check_stage(core, reserves, "tide_keep", ["razu", "muro"], 16)


func _check_stage(core, attackers: Array, target: String, defenders: Array, attackers_count: int) -> void:
	var attack: Dictionary = core.make_attack(attackers, target)
	var stage := Battle.build_stage(core, attack, "attack")
	var expected: Array = attackers + defenders
	var label := "%s → %s" % [str(attackers), target]
	if not _check(stage._owners == expected, label + " に攻守の隊が揃う"):
		return
	var data := Loader.load_all(stage)
	var board := BattleMap.new()
	board.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(board, data.stage, data.units, data.rules, 642, data.gimmicks, data.effects, data.move_types)
	if not _check(sim.stage_squad_ids.size() == expected.size() and not sim.stage_squad_ids.has(-1),
			label + " で全隊が配置される"):
		return
	var actual_count := 0
	for i in expected.size():
		var person: Dictionary = core.persons[expected[i]]
		var skill: Dictionary = core.scenario.battle_skills[person.battle_skill]
		var squad: int = sim.stage_squad_ids[i]
		var leader: int = sim.squad_leader[squad]
		var type: Dictionary = sim.types[sim.utype[leader]]
		_check(stage.squads[i].leader == person.leader and stage.squads[i].leader_skill == skill
			and type.has(skill.kind) and is_equal_approx(type.range, skill.reach),
			"%s の隊長と技が通常戦闘に届く" % person.id)
		if i < attackers.size():
			actual_count += sim.squad_members[squad].size()
	_check(actual_count == attackers_count, label + " の攻め手の人数が一致")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _finish() -> void:
	print("返し潮の灯台　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
