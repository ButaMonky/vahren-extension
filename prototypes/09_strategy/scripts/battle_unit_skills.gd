# 戦闘の中の技の持ち方（BATTLE-SUMMON-SKILLS §4・§5.1・§5.2、段階 S5a）。
#   攻撃の技の付け替え・Lua の変身は「型の付け替え」：兵種ID＋攻撃の技ID＋本人の補正の型を後から足して（§8 の form_type）、
#   C++ の transform_unit で替える。型は C++ の保存・巻き戻しの写しに入るので、戦闘中だけ（battle）の変更は巻き戻しで戻る。
#   今の姿（兵種・攻撃の技）は型から読む（forms）。表を別に持たないので、途中保存・巻き戻しに新しい値は要らない。
#   常に効く技の付け外し（passives）は段階 S5b、ずっと残る技の変更（permanent の skill_grant など）は段階 S6。
extends RefCounted

const SCOPES := {"battle": "battle", "permanent": "permanent", "戦闘中": "battle", "ずっと": "permanent"}
const REQUEST_LIMIT := 16

var forms := {}      # 型番号 → [兵種ID, 技ID]（技ID "" は兵種の普通の攻撃）。人材・覚醒・後から足した型だけ
var lasting := {}    # 人材ID → {"unit", "skill"}：Lua の permanent の変身（隊長が生き残ったときだけ戦略へ。§4）
var _warned := {}


func clear() -> void:
	forms.clear()
	lasting.clear()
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
	if _skill_kind(sim, skill) == "passive":
		return {"base": String(form[0]), "attack": "", "passives": [skill]}
	return {"base": String(form[0]), "attack": skill, "passives": []}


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


# 攻撃の技を替えられる人か：生きている・建物でない・召喚物（写しを含む）でない（C++ の transform_unit の決まり）。
func _changeable(sim, unit: int) -> bool:
	if unit < 0 or unit >= sim.n or unit >= sim.alive.size() or sim.alive[unit] == 0:
		return false
	if unit < sim.summon_sources.size() and sim.summon_sources[unit] >= 0:
		return false
	var fixed: PackedByteArray = sim.native.get_fixed_units()
	return not (unit < fixed.size() and fixed[unit] != 0)


# Lua の要求を受け付けるか（戻り値。適用は Lua の後）。spec は {op, skill, scope} か変身の {op = "transform", ...}。
func accept(sim, unit: int, spec: Variant) -> bool:
	if not spec is Dictionary or sim._late_source.is_empty() or not sim.native.has_method("transform_unit"):
		return false
	var op := String(spec.get("op", ""))
	var scope := scope_of(spec.get("scope", "battle"))
	if scope.is_empty() or not _changeable(sim, unit):
		return false
	var held := skills_of(sim, unit)
	if op == "transform":
		return _transform_target(sim, unit, spec, scope, held).size() == 2
	var skill := String(spec.get("skill", ""))
	var kind := _skill_kind(sim, skill)
	if kind.is_empty():
		return false
	if scope == "permanent":
		warn_once("permanent", "ずっと残る技の変更（skill_grant などの \"permanent\"）はまだ使えません。")
		return false
	if kind == "passive" or not (held.passives as Array).is_empty():
		warn_once("passive", "常に効く技の付け外しと、常に効く技を持つ人の攻撃の技の付け替えはまだ使えません。")
		return false
	if op == "grant":
		return held.attack != skill
	if op == "remove":
		return held.attack == skill
	return false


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
	if not (held.passives as Array).is_empty() or _skill_kind(sim, attack) == "passive":
		warn_once("passive", "常に効く技の付け外しと、常に効く技を持つ人の攻撃の技の付け替えはまだ使えません。")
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
			_change(sim, unit, held.base, String(row[2]) if row[0] == "grant" else "")


# 兵種 base・攻撃の技 attack の型へ替える。本人の隊長は本人の補正つきの型。失敗は技ごとに1回警告。
func _change(sim, unit: int, base: String, attack: String) -> bool:
	var kind: int = sim.form_type(base, attack, _person_leader(sim, unit))
	if kind < 0:
		warn_once("type:" + base + "/" + attack, "兵種「%s」と技「%s」の型を作れないため、技を替えられません。" % [base, attack])
		return false
	if kind == sim.utype[unit]:
		return true
	if not sim.native.transform_unit(unit, kind):
		warn_once("move:" + base + "/" + attack, "その場所では兵種「%s」に替えられません（歩けない場所など）。" % base)
		return false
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
