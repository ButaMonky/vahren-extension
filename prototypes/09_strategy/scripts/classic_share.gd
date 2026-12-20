# 原作式のリーダースキル・アシストスキル（#2126）：部隊ごとに、隊長と部下の技を分け合う。
# 原作（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §32.1）：
#   リーダースキル：部下のレベルが |N| 以上なら、隊長の技のうち隊長の印の表（classic_leader_marks）にある技を部下も使う。
#   アシストスキル：隊長のレベルが |N| 以上なら、部下の技のうち部下の印の表（classic_assist_marks）にある技を隊長も使う。
#   足すのは、まだ持っていない技だけ。N ≥ 0 なら後ろに、N < 0 なら前から順に差し込み、最後に技の sortkey の順に並べ直す。
# 兵種の欄（作品のデータが書く）：
#   classic_skills        技 ID の並び（今までどおり）
#   classic_leader_marks  {技 ID: N}。技 ID は "__" より前（同じ技の台詞違いの写しも同じ技とみなす）
#   classic_assist_marks  {技 ID: N}
#   classic_level         その兵種のレベル（無ければ 1）。部隊の leader_level があれば隊長はそれを使う
# 技（_battle_transform_skills の1つ）の欄 sortkey（無ければ 0）で並べ直す。
# 使い方：battle_sim.gd の setup が、兵種を作る前に share を呼ぶ。戦闘の始めに1回だけ決める（戦闘中にレベルが上がっても変えない。仮）。
extends RefCounted

const MAX_SKILLS := 32   # 兵種の欄 classic_skills と同じ上限
const UnitProfile := preload("res://scripts/unit_profile.gd")


# 部隊の並びと兵種の表を受け取り、技を足した写しを返す：{"squads": 部隊の並び, "unit_defs": 兵種の表}。
# 足す物が無ければ、受け取った物をそのまま返す（作品のデータは変えない）。
static func share(squads: Array, unit_defs: Dictionary, skills: Dictionary) -> Dictionary:
	var out_squads: Array = squads
	var out_defs: Dictionary = unit_defs
	for i in squads.size():
		var squad: Variant = squads[i]
		if not squad is Dictionary:
			continue
		var leader_def: Variant = unit_defs.get(String(squad.get("leader", "")))
		if not leader_def is Dictionary:
			continue
		var changed: Dictionary = _share_squad(squad, leader_def, unit_defs, skills)
		if changed.is_empty():
			continue
		if is_same(out_squads, squads):
			out_squads = squads.duplicate()
			out_defs = unit_defs.duplicate()
		out_squads[i] = changed.squad
		for id: String in changed.defs:
			out_defs[id] = changed.defs[id]
	return {"squads": out_squads, "unit_defs": out_defs}


# 情報パネルに出す「付いた技」：[[見出し, [技の名前…], 任意の表示行]…]。troop が −1 なら隊長（部下から付く技）、
#   0 以上なら部隊の troop 番目の部下（隊長から付く技）。付く技が無ければ []。
static func given_lines(squad: Dictionary, unit_defs: Dictionary, skills: Dictionary, troop: int) -> Array:
	var out := share([squad], unit_defs, skills)
	var after: Dictionary = out.squads[0]
	var before_ids: Array = []
	var after_ids: Array = []
	var label := ""
	if troop < 0:
		label = "部下から付く技："
		var def: Variant = unit_defs.get(String(squad.get("leader", "")))
		before_ids = _ids(def.get("classic_skills")) if def is Dictionary else []
		if after.has("leader_classic_more") and not is_same(after, squad):
			after_ids = [String(after.get("leader_skill_id", ""))]
			for entry: Variant in after.leader_classic_more:
				after_ids.append(_id_of(entry, skills))
	else:
		label = "隊長から付く技："
		var rows: Array = squad.get("troops", [])
		var new_rows: Array = after.get("troops", [])
		if troop >= rows.size() or troop >= new_rows.size() or not rows[troop] is Dictionary:
			return []
		var def: Variant = unit_defs.get(String(rows[troop].get("type", "")))
		before_ids = _ids(def.get("classic_skills")) if def is Dictionary else []
		var new_def: Variant = out.unit_defs.get(String(new_rows[troop].get("type", "")))
		after_ids = _ids(new_def.get("classic_skills")) if new_def is Dictionary else []
	var had := {}
	for id: String in before_ids:
		had[base_id(id)] = true
	var names: Array = []
	var rows := []
	var sources: Variant = null
	for id: String in after_ids:
		if id.is_empty() or had.has(base_id(id)):
			continue
		var skill: Variant = skills.get(id)
		var name := String(skill.get("name", id)) if skill is Dictionary else id
		if not name in names:
			names.append(name)
		# 同名の別技と台詞なしの写しがある。表示名ではなく、実際に渡された技の
		# 入口IDで付与元のアイコンと詳細を拾う。古いデータでは名前の行だけ残す。
		if sources == null:
			sources = _given_sources(squad, unit_defs, troop)
		var entry := String(skill.get("entry", "")) if skill is Dictionary else ""
		for key: String in [entry, base_id(id)]:
			if not key.is_empty() and sources.has(key):
				rows.append(sources[key])
				break
	if names.is_empty():
		return []
	return [[label, names]] if rows.is_empty() else [[label, names, rows]]


static func _given_sources(squad: Dictionary, defs: Dictionary, troop: int) -> Dictionary:
	var rows := {}
	var donors: Array = squad.get("troops", []) if troop < 0 else [{"type": squad.get("leader", "")}]
	for donor: Variant in donors:
		if not donor is Dictionary:
			continue
		var source: Variant = defs.get(String(donor.get("type", "")))
		if not source is Dictionary:
			continue
		for row: Dictionary in UnitProfile.skill_list(source):
			var key := String(row.get("detail", {}).get("id", ""))
			if not key.is_empty() and not rows.has(key):
				rows[key] = row
	return rows


# 技 ID の「同じ技」の名前（"__" より前）。
static func base_id(id: String) -> String:
	var at := id.find("__")
	return id if at < 0 else id.substr(0, at)


# 1つの部隊。変えなければ {}。変えたら {"squad": 部隊の写し, "defs": {新しい兵種 ID: 定義}}。
static func _share_squad(squad: Dictionary, leader_def: Dictionary, unit_defs: Dictionary, skills: Dictionary) -> Dictionary:
	var leader_level := _level(squad.get("leader_level"), leader_def)
	var leader_list := _ids(leader_def.get("classic_skills"))
	var leader_marks := _marks(leader_def.get("classic_leader_marks"))
	var defs := {}
	var troops: Array = []
	var troops_changed := false
	var assist_adds: Array = []   # [技 ID, N]
	var seen_assist := {}
	for troop: Variant in squad.get("troops", []):
		if not troop is Dictionary or not unit_defs.get(String(troop.get("type", ""))) is Dictionary:
			troops.append(troop)
			continue
		var type_id := String(troop.type)
		var troop_def: Dictionary = unit_defs[type_id]
		var own := _ids(troop_def.get("classic_skills"))
		# アシストスキル：部下の技のうち、部下の印の表にある技を隊長へ。
		if not seen_assist.has(type_id):
			seen_assist[type_id] = true
			var assist := _marks(troop_def.get("classic_assist_marks"))
			for id: String in own:
				var mark: Variant = assist.get(base_id(id))
				if mark != null and leader_level >= absi(int(mark)):
					assist_adds.append([id, int(mark)])
		# リーダースキル：隊長の技のうち、隊長の印の表にある技を部下へ。
		var adds: Array = []
		var troop_level := _level(null, troop_def)
		for id: String in leader_list:
			var mark: Variant = leader_marks.get(base_id(id))
			if mark != null and troop_level >= absi(int(mark)):
				adds.append([_quiet_id(id, skills), int(mark)])
		var merged := _merge(own, adds, skills)
		if merged == own:
			troops.append(troop)
			continue
		var new_id := "%s@%s" % [type_id, String(squad.leader)]
		if not defs.has(new_id):
			var copy := troop_def.duplicate()
			copy["classic_skills"] = merged
			# 編成時の絞り込みで __mute が消えても、追加された技だけ識別できるようにする。
			# 同名の本人の技は _merge で置き換えない。隊長や他の部隊の定義にも書き戻さない。
			copy["_leader_grants"] = merged.filter(func(id: String) -> bool: return id not in own)
			copy.erase("classic_assist_marks")
			defs[new_id] = copy
		var row: Dictionary = troop.duplicate()
		row["type"] = new_id
		troops.append(row)
		troops_changed = true
	var out := squad.duplicate()
	if troops_changed:
		out["troops"] = troops
	var leader_changed := _add_to_leader(out, leader_list, assist_adds, skills)
	if not troops_changed and not leader_changed:
		return {}
	return {"squad": out, "defs": defs}


# アシストスキルを隊長の技（部隊の leader_skill・leader_classic_more）へ足す。足したら true。
static func _add_to_leader(squad: Dictionary, leader_list: Array, adds: Array, skills: Dictionary) -> bool:
	if adds.is_empty():
		return false
	var current: Array = []
	var first_id := String(squad.get("leader_skill_id", ""))
	if not first_id.is_empty() and skills.has(first_id):
		current.append(first_id)
		for entry: Variant in squad.get("leader_classic_more", []):
			var id := _id_of(entry, skills)
			if not id.is_empty():
				current.append(id)
	else:
		current = leader_list.duplicate()
	var merged := _merge(current, adds, skills)
	if merged == current or merged.is_empty():
		return false
	var main: Dictionary = skills[merged[0]]
	squad["leader_skill"] = _personal(main)
	squad["leader_skill_id"] = merged[0]
	squad["leader_classic"] = Classic.resolve(main, merged[0], skills)
	var more: Array = []
	for id: String in merged.slice(1):
		more.append({"skill": _personal(skills[id]), "classic": Classic.resolve(skills[id], id, skills), "id": id})
	squad["leader_classic_more"] = more
	return true


# #2323。sortkey は共有表の並べ替え用。個人技の検証で未知の欄として弾かれないよう、
# 並べ替えと参照解決には元の表を使い、隊長に装備する写しだけから除く。
static func _personal(skill: Dictionary) -> Dictionary:
	var result := skill.duplicate()
	result.erase("sortkey")
	return result


# 持っていない技を足し（N ≥ 0 は後ろ、N < 0 は前から順に差し込む）、sortkey の順（同じなら今の順）に並べ直す。
static func _merge(own: Array, adds: Array, skills: Dictionary) -> Array:
	var have := {}
	for id: String in own:
		have[base_id(id)] = true
	var out := own.duplicate()
	var front := 0
	for pair: Array in adds:
		var id: String = pair[0]
		if have.has(base_id(id)) or not skills.has(id):
			continue
		have[base_id(id)] = true
		if int(pair[1]) < 0:
			out.insert(front, id)
			front += 1
		else:
			out.append(id)
	if out.size() == own.size():
		return own
	var keyed: Array = []
	for i in out.size():
		keyed.append([_sortkey(skills.get(out[i])), i, out[i]])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var sorted: Array = keyed.map(func(row: Array) -> String: return row[2])
	return sorted.slice(0, MAX_SKILLS)


static func _sortkey(skill: Variant) -> float:
	var value: Variant = skill.get("sortkey", 0) if skill is Dictionary else 0
	return float(value) if value is int or value is float else 0.0


# 部下に渡すときは台詞の無い写し（"__mute"）があればそれを使う（原作で台詞を出すのは人材だけ）。
static func _quiet_id(id: String, skills: Dictionary) -> String:
	var quiet := base_id(id) + "__mute"
	return quiet if skills.has(quiet) else id


static func _level(value: Variant, def: Dictionary) -> int:
	if value is int or value is float:
		return int(value)
	var own: Variant = def.get("classic_level")
	return int(own) if own is int or own is float else 1


static func _ids(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for id: Variant in value:
			if id is String and not String(id).is_empty():
				out.append(String(id))
	return out


static func _marks(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id: Variant in value:
			var n: Variant = value[id]
			if id is String and (n is int or n is float):
				out[String(id)] = int(n)
	return out


# leader_classic_more の1つの技 ID（"id" が無ければ、同じ中身の技を探す）。
static func _id_of(entry: Variant, skills: Dictionary) -> String:
	if not entry is Dictionary:
		return ""
	if entry.get("id") is String and skills.has(entry.id):
		return entry.id
	var skill: Variant = entry.get("skill")
	if skill is Dictionary:
		for id: String in skills:
			# ID のない旧編成では個人技に sortkey が残っていないことがある。
			if skills[id] == skill or (skills[id] is Dictionary and skills[id].has("sortkey") and
					not skill.has("sortkey") and skills[id].get("entry") == skill.get("entry") and
					_personal(skills[id]) == skill):
				return id
	return ""


const Classic := preload("res://scripts/classic_skill.gd")
