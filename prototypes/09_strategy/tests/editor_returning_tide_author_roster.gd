# 地図を作り直した同じ作品に、制作画面から人材・兵種・技と初期指揮役を設定する。
extends "res://tests/editor_returning_tide_geography.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const SKILL_MENU := {"fixed_strike": "槍突きを追加", "piercing_shot": "貫通弾を追加",
	"homing_shot": "追尾弾を追加", "area_burst": "範囲技を追加", "ally_heal": "回復を追加"}
const SKILL_FIELDS := {"reach": "SkillReach", "radius": "SkillRadius", "duration": "SkillDuration",
	"hit_start": "SkillHitStart", "hit_end": "SkillHitEnd", "speed": "SkillShotSpeed",
	"distance": "SkillShotDistance", "max_hits": "SkillShotMaxHits", "windup": "SkillWindup",
	"amount": "SkillHealAmount"}
const UNIT_FIELDS := {"hp": "UnitHp", "atk": "UnitAttack", "def": "UnitDefense", "speed": "UnitSpeed",
	"range": "UnitRange", "cooldown": "UnitCooldown", "radius": "UnitRadius"}
var _made_units := {}
var _made_skills := {}


func _author_additional_content(editor: Node) -> bool:
	if not await _people_from_ui(editor) or not await _units_from_ui(editor) \
			or not await _skills_from_ui(editor):
		return false
	_press(editor, "勢力…")
	var window := _last_dialog(editor)
	for faction: Dictionary in _reference.factions:
		if faction.has("leader_person"):
			_pick_listed(window.find_child("StrategyFactionList", true, false), faction.name)
			_check(_pick_id(window.find_child("StrategyFactionInitialCommander", true, false), faction.leader_person),
				faction.name + " の最初の指揮役を所属者から選ぶ")
	_close_window(window)
	await process_frame
	return true


func _people_from_ui(editor: Node) -> bool:
	if not _check(_press(editor, "人材…"), "新規作品の人材を作る画面を開く"):
		return false
	var window := _last_dialog(editor)
	for person: Dictionary in _reference.persons:
		_press(window, "人材を追加")
		_set_text(window.find_child("StrategyPersonId", true, false), person.id)
		_set_text(window.find_child("StrategyPersonName", true, false), person.name)
		_pick_id(window.find_child("StrategyPersonFaction", true, false), _made_factions[person.faction])
		_pick_id(window.find_child("StrategyPersonBase", true, false), _made_bases[person.base])
		window.find_child("StrategyPersonTroops", true, false).value = person.troops
		for id: String in person.skills:
			window.find_child("StrategyPersonSkill_" + id, true, false).button_pressed = true
		if not _check(_press(window, "追加"), person.name + " の初期配置を適用する"):
			return false
	_close_window(window)
	await process_frame
	return true


func _units_from_ui(editor: Node) -> bool:
	if not _check(_press(editor, "兵種と配属…"), "作品専用の兵種を作る画面を開く"):
		return false
	var window := _last_dialog(editor)
	var kinds := window.find_child("UnitRosterKind", true, false) as ItemList
	for id: String in _reference.unit_defs:
		var definition: Dictionary = _reference.unit_defs[id]
		var original: String = definition.chip.image.get_file().get_slice("_", 0)
		if not _check(_pick_id(kinds, original) and _press(window, "複製して作る"), definition.name + " の絵と足元を引き継ぐ"):
			return false
		_made_units[id] = kinds.get_item_metadata(kinds.get_selected_items()[0])
		_set_text(window.find_child("UnitName", true, false), definition.name)
		for field: String in UNIT_FIELDS:
			var number := window.find_child(UNIT_FIELDS[field], true, false) as SpinBox
			number.value = definition[field]
		_pick_id(window.find_child("UnitMove", true, false), definition.move)
		window.find_child("UnitRanged", true, false).button_pressed = definition.ranged
	var select_person := window.find_child("RosterPerson", true, false) as OptionButton
	for person: Dictionary in _reference.persons:
		if not _check(_pick_id(select_person, person.id)
				and _pick_id(window.find_child("RosterLeader", true, false), _made_units[person.leader])
				and _pick_id(window.find_child("RosterTroop", true, false), person.troop), person.name + " の隊長と配下を指定する"):
			return false
	var capture := OS.get_environment("VAHREN_TIDE_AUTHOR_ROSTER_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(window.get_texture().get_image().save_png(capture) == OK, "兵種と配属の画面を記録する")
	_close_window(window)
	await process_frame
	return true


func _skills_from_ui(editor: Node) -> bool:
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		return false
	var window := _last_dialog(editor)
	var skills := window.find_child("SkillList", true, false) as ItemList
	for id: String in _reference.battle_skills:
		var definition: Dictionary = _reference.battle_skills[id]
		_press(window, "技を追加 ▾")
		if not _check(_press(window, SKILL_MENU[definition.kind]), definition.name + " を技のメニューから追加する"):
			return false
		_made_skills[id] = skills.get_item_metadata(skills.get_selected_items()[0])
		_set_text(window.find_child("SkillName", true, false), definition.name)
		for field: String in SKILL_FIELDS:
			if definition.has(field):
				var number := window.find_child(SKILL_FIELDS[field], true, false) as SpinBox
				number.value = definition[field]
	var person_picker := window.find_child("SkillAssignmentPerson", true, false) as OptionButton
	for person: Dictionary in _reference.persons:
		if not _check(_pick_id(skills, _made_skills[person.battle_skill]) and _pick_id(person_picker, person.id)
				and _press(window, "選んだ人材に割り当てる"), person.name + " に戦闘の技を割り当てる"):
			return false
	_close_window(window)
	await process_frame
	return true


# 生成されたIDと兵種の編集用補助項目を除き、作品の全人材・全兵種・全技の値を照合する。
func _assert_additional_content(data: Dictionary, stage: String) -> void:
	_check(data.persons.size() == 17 and data.unit_defs.size() == 4 and data.battle_skills.size() == 10,
		stage + "：指定した17人・4兵種・10技がそろう")
	for id: String in _reference.unit_defs:
		var actual: Dictionary = data.unit_defs[_made_units[id]]
		_check(_same_values(_reference.unit_defs[id], actual), stage + "：兵種 " + id + " の値とチップ")
	for id: String in _reference.battle_skills:
		var actual: Dictionary = data.battle_skills[_made_skills[id]]
		_check(_same_values(_reference.battle_skills[id], actual), stage + "：技 " + id + " の全設定")
	for person: Dictionary in _reference.persons:
		var expected := person.duplicate()
		expected.faction = _made_factions[person.faction]
		expected.base = _made_bases[person.base]
		expected.leader = _made_units[person.leader]
		expected.battle_skill = _made_skills[person.battle_skill]
		_check(_same_values(expected, _entry(data.persons, person.id)), stage + "：" + person.name + " の配属・技能・技")
	_check(_entry(data.factions, _made_factions.shore_watch).get("leader_person") == "osagi",
		stage + "：潮見の番衆を最初に指揮するのはオサギ")


func _same_values(expected: Dictionary, actual: Dictionary) -> bool:
	for key: String in expected:
		if not actual.has(key):
			return false
		var value: Variant = expected[key]
		if value is float or value is int:
			if not is_equal_approx(float(actual[key]), float(value)):
				return false
		elif value is Dictionary:
			if not actual[key] is Dictionary or not _same_values(value, actual[key]):
				return false
		elif actual[key] != value:
			return false
	return true


# 書き出した作品を通常の入口で開き、両勢力の実戦で再制作した隊長の技が出ることを確かめる。
func _verify_exported_play(path: String) -> void:
	var author := preload("res://scripts/strategy/scenario_authoring.gd").new()
	if not _check(author.open(path) == OK and author.asset_issues().is_empty(),
			"別フォルダーの制作物を作品として開く"):
		return
	# 先に作った地図エディターは戦略シーンの子なので、戦闘へ入る前に参照を確保する。
	for route: Array in [["boat_union", "west_reed", "saya", "w_patrol"], ["beacon_watch", "east_flat", "toma", "e_patrol"]]:
		var data: Dictionary = author.data.duplicate(true)
		for faction: Dictionary in data.factions:
			faction.player = faction.id == _made_factions[route[0]]
		var core = Strategy.make_core(data)
		core.new_game(777)
		var target: String = _made_bases[route[1]]
		if not _check(core.can_attack([route[2]], target).is_empty(), route[2] + " は設定した道で通常出撃できる"):
			continue
		var attack: Dictionary = core.make_attack([route[2]], target)
		var stage := Battle.build_stage(core, attack, "attack")
		for person_id: String in [route[2], route[3]]:
			var person := _entry(data.persons, person_id)
			var index: int = stage._owners.find(person_id)
			_check(index >= 0 and stage.squads[index].leader == person.leader
				and stage.squads[index].troops == [{"type": person.troop, "count": int(person.troops)}]
				and stage.squads[index].get("leader_skill", {}) == data.battle_skills[person.battle_skill],
				"戦闘の出撃枠で " + person.name + " の隊長・配下・技が設定どおり")
		_bridge.core = core
		current_scene._fight(attack, stage)
		await scene_changed
		var battle := current_scene
		battle.paused = true
		var sim = battle.sim
		var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
		var person := _entry(data.persons, route[2])
		var authored: Dictionary = data.battle_skills[person.battle_skill]
		_check(sim.types[sim.utype[caster]].has(authored.kind), person.name + " の技を通常戦闘の型に使う")
		var seen := false
		while sim.winner == -1 and sim.tick < 6000:
			sim.step()
			if not seen:
				if authored.kind == "fixed_strike":
					var strikes: PackedFloat32Array = sim.native.get_fixed_strikes()
					for i in range(0, strikes.size(), 4):
						seen = seen or int(strikes[i]) == caster
				elif authored.kind == "piercing_shot":
					seen = not sim.native.get_piercing_shots().is_empty()
		_check(seen and sim.winner >= 0, person.name + " の技を発動し、通常戦闘が決着する")
		battle._back_to_strategy()
		await scene_changed
		_check(_bridge.battle_request.is_empty() and current_scene.core.persons.has(person.id),
			person.name + " の戦闘結果を戦略に戻す")
	_bridge.core = null
