# 通常戦闘の保存から、画面に出す前の戦闘を別に組み立てる。
extends RefCounted

const Loader := preload("res://scripts/data_loader.gd")
const TerrainLua := preload("res://scripts/terrain_lua.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")
const VERSION := 1
const CHAPTER_VALUES := "reads_chapter_values"
const MAX_RECORD_CHARS := 179000000


# 通常出撃・再開のどちらでも同じ編成と地形から計算部分を作る。
static func make_sim(data: Dictionary, seed_value: int, live_stage: Variant = null) -> Sim:
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	if live_stage is Dictionary:
		var added := TerrainLua.battle_start(map, live_stage, seed_value, data.effects)
		if added.is_empty(): data.erase(TerrainLua.SAVED_EFFECTS)
		else: data[TerrainLua.SAVED_EFFECTS] = added
	else:
		var problem := TerrainLua.apply_effects(map, data.get(TerrainLua.SAVED_EFFECTS, []), data.effects)
		if not problem.is_empty():
			data.terrain_lua_problem = problem
			return null
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, seed_value, data.gimmicks, data.effects, data.move_types)
	var person: String = data.stage.get("_player_person", "")
	if not person.is_empty():
		for squad: int in data.stage.get("_owners", []).size():
			var owner: String = data.stage._owners[squad]
			if owner != person and data.stage.squads[squad].team == 0:
				sim.set_person_control(owner, false)
	return sim


# 保存時の出撃を、読み込んだ作品の現在の素材位置で組み直す。
static func restore(core, saved: Variant) -> Dictionary:
	if not saved is Dictionary or saved.get("version") != VERSION:
		return _failure("この版の戦闘中セーブを読めません。")
	var id: Variant = saved.get("id")
	var code: Variant = saved.get("checkpoint")
	var attack: Variant = saved.get("attack")
	var retains_awakened_bonuses: Variant = saved.get("awakening_keeps_bonuses", false)
	var reads_chapter_values: Variant = saved.get(CHAPTER_VALUES, false)
	if not retains_awakened_bonuses is bool or not reads_chapter_values is bool or not id is String or id.length() != 32 or not id.is_valid_hex_number() \
			or not code is String or code.is_empty() or code.length() > MAX_RECORD_CHARS \
			or not _whole_number(saved.get("tick"), 0, 2000000000) \
			or not _whole_number(saved.get("seed"), 0, 0x7fffffff) or not _valid_attack(core, attack):
		return _failure("戦闘中セーブの出撃や時刻が正しくありません。")
	var checkpoint := Marshalls.base64_to_raw(code)
	if checkpoint.size() <= 32:
		return _failure("保存した戦闘の記録が壊れています。")
	var target: Dictionary = core.bases[attack.to]
	var map_path := StrategyBattle.map_for_base(target, String(core.season().id))
	var problem := ScenarioAssets.new().replacement_map_problem(Loader.battle_map_path(map_path))
	if not problem.is_empty():
		return _failure(problem)
	var is_attack: bool = attack.attacker == core.player_faction()
	var stage := StrategyBattle.build_stage(core, attack, "attack" if is_attack else "defend")
	stage._seed = int(saved.seed)
	# 章の記録を読む機能がなかった戦闘は、公開前の開始状態で再開する。
	if not reads_chapter_values:
		stage.erase("_chapter_values")
	if not retains_awakened_bonuses:
		stage["_legacy_awakening_without_bonuses"] = true
	var data := Loader.load_all(stage)
	if data.is_empty():
		return _failure("戦場を初期化できませんでした。")
	if saved.has(TerrainLua.SAVED_EFFECTS):
		data[TerrainLua.SAVED_EFFECTS] = saved[TerrainLua.SAVED_EFFECTS]
	var sim := make_sim(data, int(saved.seed))
	if sim == null:
		return _failure(data.get("terrain_lua_problem", ""))
	if not sim.prepare_checkpoint() or not sim.restore_checkpoint(checkpoint):
		return _failure(sim.checkpoint_problem)
	if sim.tick != int(saved.tick) or sim.winner != -1:
		return _failure("保存時の戦闘の時刻または勝敗が一致しません。")
	return {"problem": "", "request": {"attack": attack, "stage": stage},
		"data": data, "sim": sim, "view": saved.get("view", {})}


# 人材や拠点の参照を先に調べ、壊れた出撃を計算部分へ渡さない。
static func _valid_attack(core, attack: Variant) -> bool:
	if not attack is Dictionary or not attack.get("from") is String or not attack.get("to") is String \
			or attack.from == attack.to or not core.bases.has(attack.from) or not core.bases.has(attack.to) \
			or not attack.get("attacker") is String or not attack.get("defender") is String \
			or attack.attacker != core.bases[attack.from].owner or attack.defender != core.bases[attack.to].owner \
			or not core.can_target_faction(attack.attacker, attack.defender) or not _whole_number(attack.get("seed"), 0, 0xffffffff):
		return false
	if core.player_faction() not in [attack.attacker, attack.defender] \
			or not attack.get("attackers") is Array or attack.attackers.is_empty() \
			or not attack.get("defenders") is Array or attack.defenders.is_empty():
		return false
	var support: Variant = attack.get("reinforcements", {})
	if not support is Dictionary:
		return false
	var player: String = core.player_person_id
	if not player.is_empty():
		if attack.attacker == core.player_faction():
			if attack.attackers != [player] or support.has(player):
				return false
		elif player not in attack.defenders or support.has(player):
			return false
	var seen := {}
	var verified_support := 0
	for side in [[attack.attackers, attack.attacker, attack.from, "attack"],
			[attack.defenders, attack.defender, attack.to, "defend"]]:
		var eligible: Dictionary = {} if support.is_empty() else core.reinforcement_origins(attack, side[3])
		var selected_support := {}
		var regular := 0
		for id: Variant in side[0]:
			if not id is String or seen.has(id) or not core.persons.has(id):
				return false
			var person: Dictionary = core.persons[id]
			if support.has(id):
				if not support[id] is String or not eligible.has(id) or support[id] != eligible[id]:
					return false
				selected_support[id] = support[id]
				verified_support += 1
			elif person.faction == side[1] and person.base == side[2]:
				regular += 1
			else:
				return false
			seen[id] = true
		if regular == 0 or (side[3] == "attack" and not core.main_sortie_problem(regular).is_empty()) \
				or not core.reinforcement_limit_problem(selected_support).is_empty():
			return false
	return verified_support == support.size()


# JSONから読む数も含め、戦闘の刻みや乱数の種として使える整数だけを受ける。
static func _whole_number(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= low and value <= high and float(int(value)) == float(value)


# 原因が分かる文字列だけを返し、画面側の現在の戦闘は入れ替えない。
static func _failure(problem: String) -> Dictionary:
	return {"problem": problem if not problem.is_empty() else "保存した戦闘を読み戻せません。"}
