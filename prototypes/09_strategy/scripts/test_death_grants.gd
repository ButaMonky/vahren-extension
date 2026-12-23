# 編成テストで、指定兵の死亡時にだけ生存中の隊長に技を追加する。
# 旧型と技を先頭に足した型を開戦時に登録。切替後は旧型に一致しないため、
# 発動済みの記録を別に持たず、巻き戻した時にも型番号だけで条件を再判定できる。
extends RefCounted

const Classic := preload("res://scripts/classic_skill.gd")
const Share := preload("res://scripts/classic_share.gd")


# その枠の補正や既存技を保ち、追加後の型を作る。共有の定義・編成を変更しない。
static func prepare(sim, stage: Dictionary, leaders: PackedInt32Array) -> Dictionary:
	var rows: Variant = stage.get("_test_death_grants")
	var out := {}
	if not rows is Array or rows.is_empty() or not sim.native.has_method("switch_skill_profile"):
		return out
	var defs: Dictionary = sim._late_source.unit_defs
	var skills: Dictionary = sim._late_source.skills
	for spec: Variant in rows:
		if not spec is Dictionary:
			continue
		var id := str(spec.get("unit", ""))
		var fallen := str(spec.get("fallen", ""))
		var added := str(spec.get("skill", ""))
		var limit: Variant = spec.get("below")
		if id.is_empty() or fallen.is_empty() or not defs.has(id) or not skills.has(added):
			continue
		if not (limit is int or limit is float) or not (limit > 0 and limit <= 100):
			continue
		var graph: Variant = skills[added]
		if not graph is Dictionary or graph.get("kind") != Classic.KIND:
			continue
		var resolved := Classic.resolve(graph, added, skills)
		if resolved.is_empty():
			continue
		for i in leaders.size():
			var squad: Dictionary = stage.squads[i]
			if squad.leader != id or out.has(leaders[i]):
				continue
			var original: Dictionary = defs[id]
			var ids: Array = original.get("classic_skills", []).duplicate()
			if added in ids or squad.get("leader_skill_id") == added:
				continue
			var earlier := _earlier(sim, squad, original)
			if earlier.size() >= Share.MAX_SKILLS:
				continue  # 末尾の既存技を黙って消さない。
			var changed := squad.duplicate()
			var skill: Dictionary = graph.duplicate()
			skill.erase("sortkey")
			changed.leader_skill = skill
			changed.leader_skill_id = added
			changed.leader_classic = resolved
			changed.leader_classic_more = earlier
			var local := defs.duplicate()
			var updated := original.duplicate()
			ids.push_front(added)
			updated.classic_skills = ids
			_add_card(updated, spec.get("card"))
			local[id] = updated
			var kind: int = sim._leader_motion_types([changed], local, sim._late_source.type_index, sim._late_source.catalog)[0]
			if kind != sim._late_source.type_index[id] and kind != leaders[i]:
				out[leaders[i]] = {"fallen":fallen, "below":float(limit), "kind":kind}
	return out


# 明示した隊長技の順を優先し、なければ兵種の技を使う。
static func _earlier(sim, squad: Dictionary, original: Dictionary) -> Array:
	if not squad.has("leader_skill"):
		return sim._type_classic_list(original)
	var extra: Array = squad.get("leader_classic_more", []).duplicate()
	if not squad.get("leader_classic", {}).is_empty():
		extra.push_front({"skill":squad.leader_skill, "classic":squad.leader_classic})
	return extra


# 詳細表示用の3列も、付与後の型のみに先頭追加する。
static func _add_card(definition: Dictionary, card: Variant) -> void:
	if not card is Array or card.size() != 3:
		return
	var profile: Dictionary = definition.get("profile", {}).duplicate()
	var keys := ["skills", "skill_icons", "skill_details"]
	for i in keys.size():
		var column: Array = profile.get(keys[i], []).duplicate()
		column.push_front(card[i])
		profile[keys[i]] = column
	definition.profile = profile


# 戦死者を別名にした編成でも、指定した元の兵種名を照合できるようにする。
static func _source(id: String) -> String:
	var pieces := id.split("_", true, 3)
	if pieces.size() == 4 and pieces[0] == "test" and pieces[1] == "slot" and pieces[2].is_valid_int():
		return pieces[3]
	return id


# 死亡イベントがあった刻みにだけHPを比較する。撤退・残り時間切れは対象外。
static func apply(sim, rules: Dictionary, events: PackedFloat32Array) -> void:
	var fallen := {}
	for offset in range(0, events.size(), 5):
		if int(events[offset]) != 1:  # EV_DEATH
			continue
		var unit := int(events[offset + 1])
		if unit >= 0 and unit < sim.n:
			var id: String = sim.type_ids[sim.utype[unit]]
			fallen[id] = true
			fallen[_source(id)] = true
	if fallen.is_empty():
		return
	for unit in sim.n:
		if sim.alive[unit] == 0 or not rules.has(sim.utype[unit]):
			continue
		var rule: Dictionary = rules[sim.utype[unit]]
		if not fallen.has(rule.fallen) or sim.hp[unit] * 100.0 >= sim.max_hp[unit] * rule.below:
			continue
		if sim.native.switch_skill_profile(unit, rule.kind):
			sim.utype[unit] = rule.kind
			sim._refresh_learned(unit)
			sim.unit_form_changed.emit(unit)
