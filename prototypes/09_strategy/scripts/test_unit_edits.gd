# 編成テスト専用。元の戦場、候補一覧、同じ兵種の別の行には書き戻さない。
# 任意の test_levels_<戦場ファイル> は、作品別の成長・転職・習得技をまとめた表。
extends RefCounted

const Builder := preload("res://scripts/test_battle_squads.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Party := preload("res://scripts/battle_party_skills.gd")
var party := {}
var event_modes: Array = []
var event_mode := 0
var _party_rules: Array = []
const STATS := ["attack","defense","hp","mp","magic","magdef","speed","dext","move","hprec","mprec","summon_max","finance"]
var forms := {}
var graphs := {}
var catalog := {}
var support_images := {}


func load_for(file: String) -> void:
	forms = {}
	graphs = {}
	catalog = {}
	support_images = {}
	party = {}
	event_modes = []
	event_mode = 0
	_party_rules = []
	var path := "res://data/test_levels_" + file.get_file()
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			forms = data.get("units", {})
			graphs = data.get("graphs", {})
			catalog = data.get("catalog", {})
			support_images = data.get("support_images", {})
	var extra := "res://data/test_party_skills.json"
	if FileAccess.file_exists(extra):
		var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(extra))
		if table is Dictionary and file.get_file() in table.get("stages", []):
			party = table
			graphs.merge(party.get("graphs", {}))
	# 個別作品のイベントは、編成画面から始める戦場にだけ取り込む。
	var path_events := "res://data/test_battle_events.json"
	if FileAccess.file_exists(path_events):
		var events: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_events))
		if events is Dictionary and file.get_file() in events.get("stages", []):
			event_modes = events.get("modes", [])
			_party_rules = party.get("rules", [])
			graphs.merge(events.get("graphs", {}))
			party["graphs"] = graphs
			party["cards"] = party.get("cards", {}).merged(events.get("cards", {}))
			select_events(0)


# 選び直しても通常の連携条件と重複させない。追加なしでも元の連携は有効。
func select_events(index: int) -> void:
	if event_modes.is_empty():
		return
	event_mode = index if index >= 0 and index < event_modes.size() else 0
	party.rules = _party_rules + event_modes[event_mode].get("rules", [])


# 表示用のLv付き兵も元の系統から再計算する。分岐表の循環で固まらないようにする。
func _form(id: String, lv: int, units: Dictionary) -> String:
	var current := String(forms.get(id, {}).get("root", id))
	var seen := {}
	while not seen.has(current):
		seen[current] = true
		var change: Array = forms.get(current, {}).get("change", [])
		if change.size() != 2 or lv < int(change[0]) or not units.has(change[1]):
			break
		current = change[1]
	return current if units.has(current) else id


func _base(id: String) -> String:
	var stem := id.get_slice("_lv", 0)
	return stem if forms.has(stem) and id.trim_prefix(stem + "_lv").is_valid_int() else id


func _write(def: Dictionary, key: String, value: int) -> void:
	if not key in STATS:
		return
	def.profile.stats[key] = value
	if key == "move":
		def.move = value * float(def.get("classic_move_scale", 1.0))
	elif key == "attack" and not def.has(key) and def.has("atk"):
		def.atk = value
	elif key == "defense" and not def.has(key) and def.has("def"):
		def["def"] = value
	else:
		def[key] = value


func _party_id(units: Dictionary, slot: Dictionary) -> String:
	var id := _base(String(slot.get("leader", slot.get("type", ""))))
	var edit: Dictionary = slot.get("test_edit", {})
	return _form(id, int(edit.level), units) if edit.has("level") else id


# 別名に置換する前に、両軍の出撃者を確定する。表示と戦闘の判定は共通。
func party_grants(units: Dictionary, teams: Array) -> Array:
	var rosters := []
	for team: Array in teams:
		var roster := {}
		if not party.is_empty():
			for squad: Dictionary in team:
				for slot: Dictionary in [squad] + squad.get("troops", []):
					if int(slot.get("count", 1)) > 0 and units.has(slot.get("leader", slot.get("type", ""))):
						roster[_party_id(units, slot)] = true
		rosters.append(roster)
	return Party.grants(party, rosters)


func preview(units: Dictionary, slot: Dictionary, active: Dictionary = {}) -> Dictionary:
	var id := String(slot.get("leader", slot.get("type", "")))
	var original: Dictionary = units.get(id, {})
	var edit: Dictionary = slot.get("test_edit", {})
	var lv := clampi(int(edit.get("level", original.get("profile", {}).get("level", original.get("classic_level", 1)))), 1, 99)
	var form := _form(_base(id), lv, units) if edit.has("level") else _base(id)
	var row: Dictionary = forms.get(form, {})
	var def: Dictionary = units.get(form, original).duplicate(true) if edit.has("level") else original.duplicate(true)
	if not def.has("profile"):
		def["profile"] = {}
	if not def.profile.has("stats"):
		def.profile["stats"] = {}
	# 表示専用の能力欄が空の作品でも、一つ上書きしたときに他の欄を消さない。
	for key: String in STATS:
		if def.profile.stats.has(key): continue
		var source := key
		if key == "attack" and not def.has(key): source = "atk"
		if key == "defense" and not def.has(key): source = "def"
		if def.get(source) is int or def.get(source) is float:
			var scale := float(def.get("classic_move_scale", 1.0)) if key == "move" else 1.0
			def.profile.stats[key] = roundi(float(def[source]) / scale) if scale > 0 else 0
	# 全段から該当する一段だけを選ぶ。人材固有の兵種変更にも対応する。
	var tier := {}
	for variant: Dictionary in row.get("variants", []):
		if int(variant.level) > lv:
			break
		tier = variant
	if not tier.is_empty():
		def.classic_skills = tier.classic_skills.duplicate()
		def.classic_status = tier.classic_status.duplicate(true)
		def.merge(tier.get("override", {}), true)
		def.profile.merge(tier.get("profile", {}), true)
		if tier.has("skill_rows"):
			def.profile.skills = []
			def.profile.skill_icons = []
			def.profile.skill_details = []
			for sid: String in tier.skill_rows:
				if not catalog.has(sid): continue
				def.profile.skills.append(catalog[sid][0])
				def.profile.skill_icons.append(catalog[sid][1])
				def.profile.skill_details.append(catalog[sid][2])
		if tier.get("override", {}).has("summon_max"):
			def.profile.stats.summon_max = def.summon_max
	if edit.has("level"):
		def.classic_level = lv
		def.profile.level = lv
		def.name = String(def.get("name", id)) + " Lv%d" % lv
		var growth: Dictionary = tier.get("growth", row.get("growth", {}))
		for key: String in growth:
			var g: Array = growth[key]
			var value := int(g[0]) + (lv - 1) * int(g[1])
			_write(def, key, mini(value, int(g[2])) if g[2] != null else value)
	for key: String in edit.get("stats", {}):
		_write(def, key, int(edit.stats[key]))
	Party.apply_to(def, active.get(form, []), party)
	return def


# 個人技の入力は共有用のsortkeyを含まない。共有時の照合用IDは別に保持。
func _equip(squad: Dictionary, ids: Array, skills: Dictionary) -> void:
	for key in ["leader_skill", "leader_skill_id", "leader_classic", "leader_classic_more"]:
		squad.erase(key)
	var more := []
	for id: String in ids:
		if not skills.has(id):
			continue
		var resolved := Classic.resolve(skills[id], id, skills)
		if resolved.is_empty():
			continue
		var skill: Dictionary = skills[id].duplicate()
		skill.erase("sortkey")
		if not squad.has("leader_skill"):
			squad.leader_skill = skill
			squad.leader_skill_id = id
			squad.leader_classic = resolved
		else:
			more.append({"id":id,"skill":skill,"classic":resolved})
	if not more.is_empty():
		squad.leader_classic_more = more


func battle_stage(stage: Dictionary, teams: Array) -> Dictionary:
	var base := stage.duplicate()
	if not support_images.is_empty():
		base["_support_images"] = support_images
	var defs: Dictionary = stage.get("unit_defs", {}).duplicate()
	var skills: Dictionary = stage.get("_battle_transform_skills", {}).duplicate()
	var templates := Builder.leader_templates(stage.get("squads", []))
	var selection := teams.duplicate(true)
	var extra := []
	var serial := 0
	skills.merge(graphs)
	var grants := party_grants(defs, selection)
	defs.merge(party.get("summons", {}))
	for index in selection.size():
		var team: Array = selection[index]
		var active: Dictionary = grants[index]
		for squad: Dictionary in team:
			for slot: Dictionary in [squad] + squad.get("troops", []):
				var key := "leader" if slot.has("leader") else "type"
				var id := String(slot[key])
				var edit: Dictionary = slot.get("test_edit", {})
				if edit.is_empty() and not forms.get(_base(id), {}).has("variants") and not active.has(_base(id)):
					continue
				if not defs.has(id):
					continue
				var def := preview(defs, slot, active)
				var alias := "test_slot_%d_" % serial + id
				serial += 1
				while defs.has(alias):
					alias += "_"
				# 戦闘中の解禁は個体単位。未解禁の技も trim_to_used が除去しないよう
				# 条件表に参照を残す。初期の技一覧には追加しない。
				if key == "leader":
					for rule: Dictionary in active.get(_party_id(defs, slot), []):
						if rule.has("on_death"):
							var spec: Dictionary = rule.on_death.duplicate()
							spec.unit = alias
							spec.card = party.get("cards", {}).get(spec.skill, [])
							if not base.has("_test_death_grants"):
								base["_test_death_grants"] = []
							base._test_death_grants.append(spec)
				defs[alias] = def
				slot[key] = alias
				if key == "leader":
					var source := _form(_base(id), int(edit.level), defs) if edit.has("level") else id
					var template: Dictionary = templates.get(source, templates.get(id, {})).duplicate()
					template.leader = alias
					if def.has("classic_skills"):
						_equip(template, def.classic_skills, skills)
					extra.append(template)
	if serial == 0:
		return Builder.battle_stage(base, teams)
	base.unit_defs = defs
	base._battle_transform_skills = skills
	base.squads = stage.get("squads", []) + extra
	return Builder.battle_stage(base, selection)
