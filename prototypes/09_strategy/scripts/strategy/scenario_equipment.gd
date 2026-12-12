# 作品ごとの装備と人材の装備欄を検査し、元の兵種から戦闘用の能力を作る。
extends RefCounted

const UnitStats := preload("res://scripts/unit_stats.gd")
const SLOTS := {"weapon":"武器", "armor":"防具", "trinket":"装飾品"}

# 表示名、刻み、補正の絶対値上限、合算した後の最小・最大。
# 兵種編集と同じ範囲を使い、速さと攻撃間隔は0.05刻みにする。
const BONUSES := {
	"hp": ["体力", 1.0, 9999.0, 1.0, 9999.0],
	"atk": ["攻撃", 1.0, 9999.0, 0.0, 9999.0],
	"def": ["守り", 1.0, 9999.0, 0.0, 9999.0],
	"speed": ["移動の速さ（マス/秒）", 0.05, 20.0, 0.0, 20.0],
	"range": ["通常攻撃の射程（マス）", 0.05, 30.0, 0.0, 30.0],
	"cooldown": ["攻撃の間隔（秒）", 0.05, 60.0, 0.05, 60.0],
}

# 古い兵種で値を省略したときは BattleNative.add_unit_type と同じ初期値を使う。
const _BATTLE_DEFAULTS := {"hp":1.0, "atk":1.0, "def":0.0, "speed":1.0, "range":0.3, "cooldown":1.0}


# 日本語は表示名に使い、参照IDは小文字の英字から始める。
static func valid_id(id: String) -> bool:
	if id.is_empty() or id[0] < "a" or id[0] > "z":
		return false
	for character: String in id:
		if character != "_" and not (character >= "a" and character <= "z") and not (character >= "0" and character <= "9"):
			return false
	return true


# 補正がまだ入っていない装備を用意する。
static func defaults(name: String, slot: String = "weapon") -> Dictionary:
	return {"name":name, "slot":slot, "bonuses":{}, "resist":{}}


# 装備の補正は有限で、登録済みの能力と耐性の範囲に収める。
static func definition_problem(id: String, definition: Variant) -> String:
	if not valid_id(id) or not definition is Dictionary:
		return "装備「%s」のIDか定義を確認してください。" % id
	var title: Variant = definition.get("name")
	if not title is String or title.strip_edges().is_empty():
		return "装備「%s」の表示名を入力してください。" % id
	var slot: Variant = definition.get("slot")
	if not slot is String or not SLOTS.has(slot):
		return "装備「%s」の枠を選んでください。" % id
	var bonus_error := bonuses_problem(definition.get("bonuses", {}))
	if not bonus_error.is_empty():
		return "装備「%s」：%s" % [id, bonus_error]
	var resist: Variant = definition.get("resist", {})
	if not resist is Dictionary:
		return "装備「%s」の耐性補正を確認してください。" % id
	for category: Variant in resist:
		if not category is String or category.strip_edges().is_empty() or not _finite_number(resist[category]) or absf(float(resist[category])) > 1.0:
			return "装備「%s」の耐性補正「%s」を確認してください。" % [id, str(category)]
	return ""


# 装備と人材本人の補正は同じ能力名と有効範囲を使う。原作と同じ attack・defense・move も受け付ける。
#   補正の speed（と move）は移動の速さ（新方式の作品でも今と同じ）。
static func bonuses_problem(values: Variant) -> String:
	if not values is Dictionary:
		return "能力補正の形式を確認してください。"
	for stat: Variant in values:
		var key: Variant = UnitStats.internal_name(stat) if stat is String else stat
		if not BONUSES.has(key) or not _finite_number(values[stat]) or absf(float(values[stat])) > BONUSES[key][2]:
			return "能力補正「%s」の項目か値を確認してください。" % str(stat)
	return ""


# 装備欄は実在する装備だけを、定義と同じ枠に入れる。
static func loadout_problem(loadout: Variant, catalog: Dictionary) -> String:
	if not loadout is Dictionary:
		return "装備欄の形式を確認してください。"
	for slot: Variant in loadout:
		if not slot is String or not SLOTS.has(slot):
			return "装備の枠「%s」を確認してください。" % str(slot)
		var id: Variant = loadout[slot]
		if not id is String or not catalog.has(id):
			return "「%s」に指定した装備「%s」が見つかりません。" % [SLOTS[slot], str(id)]
		var problem := definition_problem(id, catalog[id])
		if not problem.is_empty():
			return problem
		if catalog[id].slot != slot:
			return "装備「%s」は%sの枠に入れられません。" % [id, SLOTS[slot]]
	return ""


# 戦闘では、使えない指定を飛ばし、武器・防具・装飾品の順に取り出す。
static func resolve(loadout: Variant, catalog: Dictionary) -> Array[Dictionary]:
	var equipped: Array[Dictionary] = []
	if not loadout is Dictionary:
		return equipped
	for slot: String in SLOTS:
		var id: Variant = loadout.get(slot)
		if id is String and catalog.has(id):
			var entry: Variant = catalog[id]
			if definition_problem(id, entry).is_empty() and entry.slot == slot:
				equipped.append(entry)
	return equipped


# 合算した値だけを最後に範囲に収める。元の兵種と同じ部隊の配下には波及しない。
static func apply(unit: Dictionary, equipped: Array, personal: Variant = {}) -> Dictionary:
	var bonus_totals: Dictionary = UnitStats.stat_table(personal).duplicate() if bonuses_problem(personal).is_empty() else {}
	if equipped.is_empty() and bonus_totals.is_empty():
		return unit
	var resist_totals := {}
	var active := not bonus_totals.is_empty()
	# 戦闘のJSONから直接来る配列も、正常な定義を確認してから扱う。
	for raw: Variant in equipped:
		if not definition_problem("battle_equipment", raw).is_empty():
			continue
		var entry: Dictionary = raw
		_sum_into(bonus_totals, UnitStats.stat_table(entry.get("bonuses", {})))
		_sum_into(resist_totals, entry.get("resist", {}))
		active = true
	if not active:
		return unit
	var result := unit.duplicate(true)
	for stat: String in bonus_totals:
		var amount: float = bonus_totals[stat]
		if amount == 0.0:
			continue
		var base: Variant = unit.get(stat, _BATTLE_DEFAULTS[stat])
		var origin: float = float(base) if _finite_number(base) else _BATTLE_DEFAULTS[stat]
		var limits: Array = BONUSES[stat]
		result[stat] = clampf(origin + amount, limits[3], limits[4])
	var saved: Variant = result.get("resist")
	var resist: Dictionary = saved if saved is Dictionary else {}
	for category: String in resist_totals:
		var amount: float = resist_totals[category]
		if amount == 0.0:
			continue
		var base: Variant = resist.get(category, 0.0)
		var origin := float(base) if _finite_number(base) else 0.0
		resist[category] = clampf(origin + amount, -1.0, 1.0)
		result.resist = resist
	return result


# 装備の各項目を足し、範囲の制限は合計を使う側で行う。
static func _sum_into(totals: Dictionary, values: Dictionary) -> void:
	for key: String in values:
		totals[key] = float(totals.get(key, 0.0)) + float(values[key])


# 文字列や真偽値を数に見立てない。
static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
