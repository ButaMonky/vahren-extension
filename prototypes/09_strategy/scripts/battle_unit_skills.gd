# 戦闘の中の技の持ち方（BATTLE-SUMMON-SKILLS §4・§5.1・§5.2、段階 S5a）。
#   攻撃の技の付け替え・Lua の変身は「型の付け替え」：兵種ID＋攻撃の技ID＋本人の補正の型を後から足して（§8 の form_type）、
#   C++ の transform_unit で替える。型は C++ の保存・巻き戻しの写しに入るので、戦闘中だけ（battle）の変更は巻き戻しで戻る。
#   今の姿（兵種・攻撃の技）は型から読む（forms）。表を別に持たないので、途中保存・巻き戻しに新しい値は要らない。
#   常に効く技の付け外し（段階 S5b）：型は替えず、ユニットごとの一覧 carried に「技ID と、その技の合図・状態を持つ型（運び手の型）」を
#   付けた順に持つ。合図の係は人の型と運び手の型の hooks を読む。状態（statuses）は付けたときにかけ、外したときに外す。
#   常に効く技の型（隊長の技が passive）の人の攻撃の技を替えるときは、前の型を運び手として一覧の先頭に移す（合図・状態を保つ）。
#   ずっと残る技の変更（段階 S6 §5.3）：本人の人材の隊長だけ。戦闘の中ではすぐ効き（battle と同じ持ち方）、加えて人材ごとの
#   「戦闘の後の形」{"battle_skill", "battle_passives"} を permanent に記録する。戦闘の後に倒れた人材にも反映する（§15-3）。
#   人材の常に効く技の一覧 battle_passives は、出撃時に隊長へ付ける（starts が出撃時の形）。
extends RefCounted

const SCOPES := {"battle": "battle", "permanent": "permanent", "戦闘中": "battle", "ずっと": "permanent"}
const REQUEST_LIMIT := 16
const PASSIVE_LIMIT := 8

var forms := {}      # 型番号 → [兵種ID, 技ID]（技ID "" は兵種の普通の攻撃）。人材・覚醒・後から足した型だけ
var lasting := {}    # 人材ID → {"unit", "skill"}：Lua の permanent の変身（隊長が生き残ったときだけ戦略へ。§4）
var starts := {}     # 人材ID → {"battle_skill", "battle_passives"}：出撃時の人材の技の形（段階 S6。ずっと残る変更の元）
var permanent := {}  # 人材ID → {"battle_skill", "battle_passives"}：ずっと残る変更の後の形（戦果・途中保存に入る。巻き戻しは区切り）
var carried := {}    # ユニット番号 → [[常に効く技ID, 運び手の型番号], ...]（付けた順）。戦闘中だけ。巻き戻し・途中保存に入る
var _warned := {}


func clear() -> void:
	forms.clear()
	lasting.clear()
	starts.clear()
	permanent.clear()
	carried.clear()
	_warned.clear()


func warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(message)


# 型 kind の姿 [兵種ID, 技ID]。記録の無い型は兵種のまま（技なし）。
func form_of_type(sim, kind: int) -> Array:
	if forms.has(kind):
		return forms[kind]
	return [String(sim.type_ids[kind]) if kind >= 0 and kind < sim.type_ids.size() else "", ""]


# ユニットの今の技 {"base": 兵種ID, "attack": 攻撃の技ID か "", "passives": [常に効く技ID...]}。
func skills_of(sim, unit: int) -> Dictionary:
	var form := form_of_type(sim, sim.utype[unit])
	var skill := String(form[1])
	var passives: Array = []
	if _skill_kind(sim, skill) == "passive":
		passives.append(skill)
		skill = ""
	for row: Array in carried.get(unit, []):
		passives.append(String(row[0]))
	return {"base": String(form[0]), "attack": skill, "passives": passives}


# 運び手の型の番号（付けた順）。合図の係が人の型の後に読む。
func carriers(unit: int) -> Array[int]:
	var out: Array[int] = []
	for row: Array in carried.get(unit, []):
		out.append(int(row[1]))
	return out


# 人の型そのものが常に効く技の型ならその技ID（隊長の技が passive）。違えば ""。
func _type_passive(sim, unit: int) -> String:
	var skill := String(form_of_type(sim, sim.utype[unit])[1])
	return skill if _skill_kind(sim, skill) == "passive" else ""


# Lua の unit_skills(u) の材料 [攻撃の技ID（"" は無し）, [常に効く技ID...]]（Lua へは配列で渡す）。
func lua_read(sim, unit: int) -> Array:
	var held := skills_of(sim, unit)
	return [String(held.attack), (held.passives as Array).duplicate()]


static func scope_of(value: Variant) -> String:
	return SCOPES.get(value, "") if value is String else ""


func _skill_kind(sim, skill: String) -> String:
	var def: Variant = sim._late_source.get("skills", {}).get(skill) if not skill.is_empty() else null
	return String(def.get("kind", "")) if def is Dictionary else ""


func _person_leader(sim, unit: int) -> String:
	return sim._unit_person_id(unit)


# 技を付け外しできる人か：生きている・建物でない。常に効く技は召喚物にも付けられる。
func _alive_target(sim, unit: int) -> bool:
	if unit < 0 or unit >= sim.n or unit >= sim.alive.size() or sim.alive[unit] == 0:
		return false
	var fixed: PackedByteArray = sim.native.get_fixed_units()
	return not (unit < fixed.size() and fixed[unit] != 0)


# 攻撃の技を替えられる人か：上に加えて召喚物（写しを含む）でない（C++ の transform_unit の決まり）。
func _changeable(sim, unit: int) -> bool:
	if not _alive_target(sim, unit):
		return false
	return not (unit < sim.summon_sources.size() and sim.summon_sources[unit] >= 0)


# Lua の要求を受け付けるか（戻り値。適用は Lua の後）。spec は {op, skill, scope} か変身の {op = "transform", ...}。
func accept(sim, unit: int, spec: Variant) -> bool:
	if not spec is Dictionary or sim._late_source.is_empty() or not sim.native.has_method("transform_unit"):
		return false
	var op := String(spec.get("op", ""))
	var scope := scope_of(spec.get("scope", "battle"))
	if scope.is_empty() or not _alive_target(sim, unit):
		return false
	var held := skills_of(sim, unit)
	if op == "transform":
		return _changeable(sim, unit) and _transform_target(sim, unit, spec, scope, held).size() == 2
	var skill := String(spec.get("skill", ""))
	var kind := _skill_kind(sim, skill)
	if kind.is_empty():
		return false
	# ずっと残る変更は本人の人材の隊長だけ（写し・兵・召喚物は false。§5.3）。
	if scope == "permanent" and not starts.has(_person_leader(sim, unit)):
		return false
	if kind == "passive":
		if op == "grant":
			return not (held.passives as Array).has(skill) and (held.passives as Array).size() < PASSIVE_LIMIT \
				and sim._late_source.get("type_index", {}).has(held.base)
		return op == "remove" and (held.passives as Array).has(skill)
	if not _changeable(sim, unit):
		return false
	if op == "grant":
		return held.attack != skill
	if op == "remove":
		return held.attack == skill
	return false


# その場で技を付ける（召喚の grant。範囲 battle）。受け付けて付けられたら true。
func grant_now(sim, unit: int, skill: String) -> bool:
	if not accept(sim, unit, {"op": "grant", "skill": skill, "scope": "battle"}):
		return false
	var held := skills_of(sim, unit)
	if _skill_kind(sim, skill) == "passive":
		return _grant_passive(sim, unit, held.base, skill)
	return _change(sim, unit, held.base, skill)


# 変身の行き先 [兵種ID, 技ID]（受け付けないなら []）。
func _transform_target(sim, unit: int, spec: Dictionary, scope: String, held: Dictionary) -> Array:
	var base := String(spec.get("unit", ""))
	if base.is_empty():
		base = held.base
	if not sim._late_source.get("type_index", {}).has(base):
		return []
	var attack := String(held.attack) if spec.get("keep", true) == true else String(spec.get("skill", ""))
	if not attack.is_empty() and _skill_kind(sim, attack).is_empty():
		return []
	if _skill_kind(sim, attack) == "passive":
		return []
	if scope == "permanent" and _person_leader(sim, unit).is_empty():
		return []
	if base == held.base and attack == held.attack:
		return []
	return [base, attack]


# 要求を書いた順に適用する。rows：["grant"/"remove", 番号, 技ID, 範囲]・["transform", 番号, 兵種ID, 技ID, 範囲, 技を保つか 1/0]。
func apply(sim, rows: Variant) -> void:
	if not rows is Array:
		return
	for row: Variant in rows:
		if not row is Array or (row as Array).is_empty():
			continue
		var unit := int(row[1])
		if row[0] == "transform" and row.size() == 6:
			var spec := {"op": "transform", "unit": row[2], "skill": row[3], "scope": row[4], "keep": int(row[5]) != 0}
			if not accept(sim, unit, spec):
				continue
			var held := skills_of(sim, unit)
			var target := _transform_target(sim, unit, spec, scope_of(row[4]), held)
			if _change(sim, unit, String(target[0]), String(target[1])) and scope_of(row[4]) == "permanent":
				lasting[_person_leader(sim, unit)] = {"unit": String(target[0]), "skill": String(target[1])}
				sim._lasting_awakenings.erase(_person_leader(sim, unit))
				sim.rewind_cut("変身（ずっと）")
		elif row.size() == 4 and (row[0] == "grant" or row[0] == "remove"):
			if not accept(sim, unit, {"op": row[0], "skill": row[2], "scope": row[3]}):
				continue
			var held := skills_of(sim, unit)
			var done := false
			if _skill_kind(sim, String(row[2])) == "passive":
				if row[0] == "grant":
					done = _grant_passive(sim, unit, held.base, String(row[2]))
				else:
					done = _remove_passive(sim, unit, held.base, String(row[2]))
			else:
				done = _change(sim, unit, held.base, String(row[2]) if row[0] == "grant" else "")
			if done and scope_of(row[3]) == "permanent":
				_record_permanent(sim, _person_leader(sim, unit), String(row[0]), String(row[2]))
				sim.rewind_cut("技の変更（ずっと）")


# 常に効く技を付ける：運び手の型（兵種＋その技。§8 の form_type）を用意し、一覧の末に足して状態をかける。
func _grant_passive(sim, unit: int, base: String, skill: String) -> bool:
	var carrier: int = sim.form_type(base, skill, "")
	if carrier < 0:
		warn_once("type:" + base + "/" + skill, "兵種「%s」と技「%s」の型を作れないため、技を付けられません。" % [base, skill])
		return false
	if not carried.has(unit):
		carried[unit] = []
	carried[unit].append([skill, carrier])
	sim.passive_attached(unit, carrier)
	return true


# 常に効く技を外す：一覧から外すか、人の型そのものの技なら兵種の普通の型へ替える。その技の状態を外す。
func _remove_passive(sim, unit: int, base: String, skill: String) -> bool:
	var rows: Array = carried.get(unit, [])
	for i in rows.size():
		if String(rows[i][0]) == skill:
			var carrier := int(rows[i][1])
			rows.remove_at(i)
			if rows.is_empty():
				carried.erase(unit)
			sim.passive_detached(unit, carrier)
			return true
	if _type_passive(sim, unit) == skill:
		var own: int = sim.utype[unit]
		if _change(sim, unit, base, "", false):
			sim.passive_detached(unit, own)
			return true
	return false


# ずっと残る変更を、人材の「戦闘の後の形」に当てる（§5.3）。攻撃の技は1つで置き換え、常に効く技は一覧に足す・外す。
#   人材の battle_skill が常に効く技のときに攻撃の技を付けると、その技は一覧の先頭へ移す（戦闘の中の持ち方と同じ）。
func _record_permanent(sim, person: String, op: String, skill: String) -> void:
	var shape: Dictionary = permanent.get(person, starts.get(person, {"battle_skill": "", "battle_passives": []})).duplicate(true)
	var passives: Array = shape.battle_passives
	if _skill_kind(sim, skill) == "passive":
		if op == "grant":
			if not passives.has(skill) and String(shape.battle_skill) != skill and passives.size() < PASSIVE_LIMIT:
				passives.append(skill)
		else:
			passives.erase(skill)
			if String(shape.battle_skill) == skill:
				shape.battle_skill = ""
	elif op == "grant":
		var old := String(shape.battle_skill)
		if _skill_kind(sim, old) == "passive" and not passives.has(old) and passives.size() < PASSIVE_LIMIT:
			passives.push_front(old)
		shape.battle_skill = skill
	elif String(shape.battle_skill) == skill:
		shape.battle_skill = ""
	permanent[person] = shape


# 出撃時の人材の技の形を覚え、常に効く技の一覧を隊長 unit へ付ける（段階 S6）。passives は出撃枠の部隊の leader_passives。
#   unit が -1（後から来る予備隊）は形だけ覚え、着いたときに grant_start で付ける。同じ人材の2つ目の部隊は何もしない。
func deploy_person(sim, person: String, unit: int, battle_skill: String, passives: Array) -> void:
	if person.is_empty() or starts.has(person):
		return
	starts[person] = {"battle_skill": battle_skill, "battle_passives": passives.duplicate()}
	grant_start(sim, person, unit)


func grant_start(sim, person: String, unit: int) -> void:
	if unit < 0 or not starts.has(person):
		return
	for id: Variant in starts[person].battle_passives:
		if not grant_now(sim, unit, String(id)):
			warn_once("start:" + String(id), "人材「%s」に常に効く技「%s」を付けられません。" % [person, String(id)])


# 途中保存の permanent_skills：{人材ID: {"battle_skill", "battle_passives"}}。
func checkpoint_permanent() -> Dictionary:
	return permanent.duplicate(true)


# 読み込み：出撃枠の人材・知っている技（常に効く技の一覧は常に効く技だけ、上限まで、重なりなし）。誤りは null。
func read_permanent(sim, value: Variant) -> Variant:
	if not value is Dictionary:
		return null
	var out := {}
	for person: Variant in value:
		var shape: Variant = value[person]
		if not person is String or not sim._battle_person_slots.has(person) or not shape is Dictionary or shape.size() != 2:
			return null
		var skill: Variant = shape.get("battle_skill")
		var passives: Variant = shape.get("battle_passives")
		if not skill is String or not passives is Array or (passives as Array).size() > PASSIVE_LIMIT:
			return null
		if not String(skill).is_empty() and _skill_kind(sim, skill).is_empty():
			return null
		var seen := {}
		for id: Variant in passives:
			if not id is String or seen.has(id) or _skill_kind(sim, id) != "passive":
				return null
			seen[id] = true
		out[person] = {"battle_skill": skill, "battle_passives": (passives as Array).duplicate()}
	return out


# 兵種 base・攻撃の技 attack の型へ替える。本人の隊長は本人の補正つきの型。失敗は技ごとに1回警告。
#   keep_passive：今の型が常に効く技の型なら、その型を運び手として一覧の先頭に移す（合図・状態を保つ）。
func _change(sim, unit: int, base: String, attack: String, keep_passive := true) -> bool:
	var kind: int = sim.form_type(base, attack, _person_leader(sim, unit))
	if kind < 0:
		warn_once("type:" + base + "/" + attack, "兵種「%s」と技「%s」の型を作れないため、技を替えられません。" % [base, attack])
		return false
	kind = sim._learned_kind(kind, sim._learn_level(unit))   # 覚えた技を持ったまま替える（#2672）
	if kind == sim.utype[unit]:
		return true
	var old: int = sim.utype[unit]
	var born := _type_passive(sim, unit)
	if not sim.native.transform_unit(unit, kind):
		warn_once("move:" + base + "/" + attack, "その場所では兵種「%s」に替えられません（歩けない場所など）。" % base)
		return false
	if keep_passive and not born.is_empty():
		if not carried.has(unit):
			carried[unit] = []
		carried[unit].push_front([born, old])
	sim._sync_unit_info(unit, sim.n)
	sim._pull()
	sim.unit_form_changed.emit(unit)
	return true


# 途中保存の lua_lasting_forms：[[人材ID, 兵種ID, 技ID], ...]（人材の順）。
func checkpoint_lasting() -> Array:
	var people := lasting.keys()
	people.sort()
	var rows: Array = []
	for person: String in people:
		rows.append([person, String(lasting[person].unit), String(lasting[person].skill)])
	return rows


# 読み込み：出撃枠の人材・知っている兵種と技だけ。誤りは null。
func read_lasting(sim, value: Variant) -> Variant:
	if not value is Array:
		return null
	var out := {}
	for row: Variant in value:
		if not row is Array or row.size() != 3 or not row[0] is String or not row[1] is String or not row[2] is String:
			return null
		if out.has(row[0]) or not sim._battle_person_slots.has(row[0]):
			return null
		if not sim._late_source.get("type_index", {}).has(row[1]):
			return null
		if not String(row[2]).is_empty() and _skill_kind(sim, String(row[2])).is_empty():
			return null
		out[row[0]] = {"unit": row[1], "skill": row[2]}
	return out


# 途中保存の unit_passives：[[番号, [[技ID, 運び手の型番号], ...]], ...]（番号の順）。
func checkpoint_carried() -> Array:
	var units := carried.keys()
	units.sort()
	var rows: Array = []
	for unit: int in units:
		rows.append([unit, (carried[unit] as Array).duplicate(true)])
	return rows


# 読み込み：番号が範囲内・運び手の型がその常に効く技の型・1人 PASSIVE_LIMIT 件まで・重なりなし。誤りは null。
func read_carried(sim, value: Variant, unit_count: int) -> Variant:
	if not value is Array:
		return null
	var out := {}
	for row: Variant in value:
		if not row is Array or row.size() != 2 or not row[0] is int or not row[1] is Array:
			return null
		var unit: int = row[0]
		if unit < 0 or unit >= unit_count or out.has(unit) or (row[1] as Array).is_empty() \
				or (row[1] as Array).size() > PASSIVE_LIMIT:
			return null
		var seen := {}
		for item: Variant in row[1]:
			if not item is Array or item.size() != 2 or not item[0] is String or not item[1] is int:
				return null
			var carrier: int = item[1]
			if seen.has(item[0]) or carrier < 0 or carrier >= sim.types.size() or _skill_kind(sim, item[0]) != "passive" \
					or String(form_of_type(sim, carrier)[1]) != item[0]:
				return null
			seen[item[0]] = true
		out[unit] = (row[1] as Array).duplicate(true)
	return out
