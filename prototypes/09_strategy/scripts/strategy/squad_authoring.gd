extends RefCounted

const Equipment := preload("scenario_equipment.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")


# 通常戦闘と試験戦闘で、人材の戦闘設定を同じ方法で部隊に渡す。
static func apply_person(squad: Dictionary, person: Dictionary, skills: Dictionary, equipment: Dictionary, catalog: Dictionary) -> void:
	squad["leader_level"] = int(person.get("level", 1))
	# 人材ごとの成長の上書き（兵種の growth・growth_pct・growth_max を項目ごとに置き換える）。
	var growth := {}
	for key: String in ["growth", "growth_pct", "growth_max"]:
		if person.get(key) is Dictionary and not (person[key] as Dictionary).is_empty():
			growth[key] = (person[key] as Dictionary).duplicate()
	if not growth.is_empty():
		squad["leader_growth"] = growth
	if not String(person.get("leader_motion", "")).is_empty():
		squad["leader_motion"] = person["leader_motion"]
	var skill: Variant = skills.get(person.get("battle_skill", ""))
	if CombatSkill.valid(skill, catalog):
		squad["leader_skill"] = skill
		# 技ID（召喚の限度数 ⑨ の「この技」の数えに使う。BATTLE-SUMMON-SKILLS §1.4）。
		squad["leader_skill_id"] = String(person.battle_skill)
		if skill.get("kind") == CombatSkill.Classic.KIND:
			squad["leader_classic"] = CombatSkill.Classic.resolve(skill, String(person.battle_skill), skills)
		var followup := CombatSkill.resolve_impact_followup(skill, skills, catalog)
		if not followup.is_empty():
			squad["leader_impact_followup"] = followup
	# 人材のほかの攻撃の技（#1112）：[{"id", "skill", "classic"（原作式のとき）, "followup"（新方式のとき）}]。
	#   戦闘は 1つ目の技 → この順に見て、届いて使える最初の技を使う。方式が1つ目と違う技は戦闘の側で飛ばす。
	var extras: Array = []
	for id: String in CombatSkill.clean_person_extra_skills(person.get("battle_extra_skills", []), skills,
			String(person.get("battle_skill", ""))):
		var extra: Variant = skills[id]
		if not CombatSkill.valid(extra, catalog):
			continue
		var row := {"id": id, "skill": extra}
		if extra.get("kind") == CombatSkill.Classic.KIND:
			row["classic"] = CombatSkill.Classic.resolve(extra, id, skills)
		else:
			var more_followup := CombatSkill.resolve_impact_followup(extra, skills, catalog)
			if not more_followup.is_empty():
				row["followup"] = more_followup
		extras.append(row)
	if not extras.is_empty():
		squad["leader_extra_skills"] = extras
	# 人材の常に効く技の一覧（BATTLE-SUMMON-SKILLS §5.3、段階 S6）。戦闘は出撃時に隊長へ付ける（範囲 battle と同じ持ち方）。
	var passives: Array = []
	for id: String in CombatSkill.clean_person_passives(person.get("battle_passives", []), skills):
		if CombatSkill.valid(skills[id], catalog):
			passives.append(id)
	if not passives.is_empty():
		squad["leader_passives"] = passives
	var personal: Variant = person.get("battle_bonuses", {})
	if personal is Dictionary and not personal.is_empty() and Equipment.bonuses_problem(personal).is_empty():
		squad["leader_battle_bonuses"] = personal.duplicate()
	var gear := Equipment.resolve(person.get("equipment", {}), equipment)
	if not gear.is_empty():
		squad["leader_equipment"] = gear.duplicate(true)
