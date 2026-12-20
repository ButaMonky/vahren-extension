# 編成テストの開戦時にだけ判定する追加技。作品別の条件と技は test_party_skills.json。
# 味方全員が必要な allies と、陣営不問の any_present / none_present を区別する。
# 入力は転職済みのID。戦闘に出ない候補や開戦後に召喚する兵は数えない。
extends RefCounted

static func grants(table: Dictionary, rosters: Array) -> Array:
	var all := {}
	for army: Dictionary in rosters:
		all.merge(army)
	var result := []
	for army: Dictionary in rosters:
		var active := {}
		for rule: Dictionary in table.get("rules", []):
			var target := String(rule.get("target", ""))
			if not army.has(target) or not army.has_all(rule.get("allies", [])):
				continue
			if rule.has("any_present") and not _any(all, rule.any_present):
				continue
			if _any(all, rule.get("none_present", [])):
				continue
			if not active.has(target):
				active[target] = []
			active[target].append(rule)
		result.append(active)
	return result


static func _any(roster: Dictionary, ids: Array) -> bool:
	for id: String in ids:
		if roster.has(id):
			return true
	return false


# 0x4AB6F4 の先頭追加と末尾追加を分ける。個体の写しだけに技と表示行を追加。
static func apply_to(def: Dictionary, active: Array, table: Dictionary) -> void:
	if active.is_empty():
		return
	var ids: Array = def.get("classic_skills", []).duplicate()
	var profile: Dictionary = def.get("profile", {}).duplicate(true)
	var known := {}
	for id: String in ids:
		known[id.get_slice("__", 0)] = true
	for rule: Dictionary in active:
		for id: String in rule.get("grants", []):
			var base := id.get_slice("__", 0)
			if known.has(base) or not table.get("graphs", {}).has(id) or ids.size() >= 32:
				continue
			known[base] = true
			var front := bool(rule.get("front", false))
			ids.insert(0 if front else ids.size(), id)
			var row: Array = table.get("cards", {}).get(id, [])
			if row.size() != 3:
				continue
			var keys := ["skills", "skill_icons", "skill_details"]
			for i in keys.size():
				var values: Array = profile.get(keys[i], [])
				values.insert(0 if front else values.size(), row[i])
				profile[keys[i]] = values
	def.classic_skills = ids
	def.profile = profile
