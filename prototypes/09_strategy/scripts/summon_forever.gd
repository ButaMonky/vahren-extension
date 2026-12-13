# ⑨ 限度数の forever（戦闘をまたいで数え続ける分。BATTLE-SUMMON-SKILLS §1.4・§15-8、段階 S6b、#1779）。
#   戦略の保存では、数えを持ち主ごとの「数えの表」で持つ：{what: {枠: 数}}。
#     what：uses（使った回数）・spawned（出た数）。alive は数えない（今いる数なので戦闘ごと）。
#     枠：人材は "caster"・"squad"（その人材が隊長の部隊）・"skill:技ID"、勢力は "side"、作品全体は "field"。
#   人材でない使い手（写し・兵・召喚物）の forever の行は数えない（おすすめ案）。
#   保存の版は上げない：無い欄は 0 として読み、形の崩れた枠は捨てる。
extends RefCounted

const WHATS := ["uses", "spawned"]
const PERSON_SLOTS := ["caster", "squad"]   # 人材の持つ枠（ほかに "skill:技ID"）
const SLOT_LIMIT := 256                     # 1つの持ち主が持てる枠（技ごとの枠が増えすぎないように）
const COUNT_MAX := 999999999


# 枠の名前。by が skill なら "skill:技ID"（技IDが無ければ空＝数えない）。
static func slot_of(by: String, skill: String) -> String:
	if by == "skill":
		return "" if skill.is_empty() or skill.begins_with("#") else "skill:" + skill
	return by


# 持ち主の種類（person・faction・field）で使える枠か。
static func slot_ok(owner: String, slot: Variant) -> bool:
	if not slot is String:
		return false
	match owner:
		"person":
			return PERSON_SLOTS.has(slot) or (String(slot).begins_with("skill:") and String(slot).length() > 6)
		"faction":
			return slot == "side"
		"field":
			return slot == "field"
	return false


# 保存の数えの表を正しい形にそろえる（読めない枠・負の数・知らない what は捨てる）。空なら {}。
static func clean(value: Variant, owner: String) -> Dictionary:
	var out := {}
	if not value is Dictionary:
		return out
	var kept := 0
	for what: Variant in WHATS:
		var slots: Variant = value.get(what)
		if not slots is Dictionary:
			continue
		var row := {}
		for slot: Variant in slots:
			var n: Variant = slots[slot]
			if kept >= SLOT_LIMIT or not slot_ok(owner, slot) or not (n is int or n is float) \
					or float(n) != floorf(float(n)) or float(n) < 1.0:
				continue
			row[slot] = mini(int(n), COUNT_MAX)
			kept += 1
		if not row.is_empty():
			out[what] = row
	return out


static func count(holder: Variant, what: String, slot: String) -> int:
	if not holder is Dictionary or slot.is_empty():
		return 0
	var slots: Variant = holder.get(what)
	return int(slots.get(slot, 0)) if slots is Dictionary else 0


# delta を足した新しい表（持ち主の種類で使えない枠は足さない）。
static func added(holder: Variant, delta: Variant, owner: String) -> Dictionary:
	var out := clean(holder, owner)
	var more := clean(delta, owner)
	for what: String in more:
		var row: Dictionary = out.get_or_add(what, {})
		for slot: String in more[what]:
			if not row.has(slot) and _size(out) >= SLOT_LIMIT:
				continue
			row[slot] = mini(int(row.get(slot, 0)) + int(more[what][slot]), COUNT_MAX)
	return out


static func _size(holder: Dictionary) -> int:
	var total := 0
	for what: String in holder:
		total += (holder[what] as Dictionary).size()
	return total
