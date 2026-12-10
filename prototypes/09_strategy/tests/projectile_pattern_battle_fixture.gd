# 扇と散布を同じ射程で撃ち、通常の戦闘セーブで組み直せる出撃を用意する。
extends "res://tests/projectile_pattern_author_fixture.gd"

const PatternBattleMap := preload("res://scripts/battle_map.gd")
const PatternStrategy := preload("res://scripts/strategy/strategy_data.gd")
const PatternBattle := preload("res://scripts/strategy/strategy_battle.gd")
const PATTERN_SEED := 9017
const PATTERN_ORIGIN := Vector2(18.5, 22.5)
const PATTERN_TARGET := Vector2(23.5, 22.5)
const PATTERN_SKILL_ID := "pattern_shot"


func prepare_stage(skill: Dictionary, folder: String) -> Dictionary:
	var map_path := ProjectSettings.globalize_path(folder.path_join("projectile-pattern-field.json"))
	var field := PatternBattleMap.blank_dict(48, 48)
	field.name = "扇と散布の試験場"
	field.deploy = [_pattern_deploy("射手", "attack", Vector2i(PATTERN_ORIGIN)),
		_pattern_deploy("青の見守り", "attack", Vector2i(0, 46)),
		_pattern_deploy("標的", "defend", Vector2i(PATTERN_TARGET)),
		_pattern_deploy("横の標的", "defend", Vector2i(25, 19))]
	if not _check(PatternEditor.Document._write_document(map_path, field) == OK, "同じ射程と配置の戦場を保存"):
		return {}
	var scenario := _pattern_scenario(map_path, skill)
	var problem := PatternEditor.Document.validate(scenario)
	if not _check(problem.is_empty(), "技を割り当てた出撃用作品を検査　" + problem):
		return {}
	var core = PatternStrategy.make_core(scenario)
	core.new_game(PATTERN_SEED)
	core.weather["center"] = "clear"
	var attack: Dictionary = core.make_attack(["pattern_caster", "pattern_ally"], "workshop_east")
	attack.seed = PATTERN_SEED
	var stage := PatternBattle.build_stage(core, attack, "attack")
	if not _check(stage.squads.size() == 4 and stage._owners == ["pattern_caster", "pattern_ally", "pattern_target", "pattern_enemy"]
			and stage.squads[0].get("leader_skill") == skill, "保存した技を四つの一人部隊の通常出撃へ渡す"):
		return {}
	var bridge := root.get_node("Bridge")
	bridge.core = core
	bridge.restored_battle.clear()
	bridge.battle_result.clear()
	return {"attack": attack, "stage": stage}


# 一つのマスだけを配置区域にし、通常出撃でも再開でも同じ位置と向きで待機する。
func _pattern_deploy(label: String, role: String, cell: Vector2i) -> Dictionary:
	return {"name": label, "role": role, "dir": "any", "hold": true,
		"rect": [[cell.x, cell.y], [cell.x, cell.y]]}


# 戦闘中セーブが地図・技・参加人材を作品からもう一度組み立てられる形にする。
func _pattern_scenario(map_path: String, skill: Dictionary) -> Dictionary:
	var scenario: Dictionary = PatternLoader.load_json("res://data/strategy/city_workshop.json").duplicate(true)
	scenario.name = "扇と散布の試験作品"
	scenario.bases = [scenario.bases[0], scenario.bases[2]]
	scenario.bases[1].maps.default = map_path
	scenario.roads = [["workshop_west", "workshop_east"]]
	scenario.retreat_routes = []
	scenario.factions = [scenario.factions[0], scenario.factions[1]]
	scenario.intro_events = {}
	scenario.events = []
	scenario.battle_skills = {PATTERN_SKILL_ID: skill.duplicate(true)}
	var base: Dictionary = PatternLoader.load_json("res://data/units.json").soldier
	var dummy := base.duplicate(true)
	dummy.merge({"name": "観測用の兵", "hp": 1000, "atk": 0, "radius": 0.25, "speed": 0.0,
		"range": 0.0, "ranged": true}, true)
	var caster := dummy.duplicate(true)
	caster.merge({"name": "試験用の射手", "atk": 10, "cooldown": 20.0}, true)
	scenario.unit_defs = {"pattern_idle": dummy, "pattern_caster": caster}
	scenario.persons = [_pattern_person("pattern_caster", "射手", "blue", "workshop_west"),
		_pattern_person("pattern_ally", "青の見守り", "blue", "workshop_west"),
		_pattern_person("pattern_target", "標的", "red", "workshop_east"),
		_pattern_person("pattern_enemy", "横の標的", "red", "workshop_east")]
	scenario.persons[0].leader = "pattern_caster"
	scenario.persons[0].battle_skill = PATTERN_SKILL_ID
	return scenario


func _pattern_person(id: String, label: String, faction: String, base: String) -> Dictionary:
	return {"id": id, "name": label, "faction": faction, "base": base, "leader": "pattern_idle",
		"troop": "soldier", "troops": 0, "level": 1, "skills": [], "cost": 0}
