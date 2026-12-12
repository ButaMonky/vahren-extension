# 成長（レベル・経験値・兵1人ずつのレベル）の計算だけを集めた部品。画面なし・状態を持たない。
#   仕様：docs/codex/tasks/BATTLE-GROWTH-EXP.md（§1）。
#   レベル L の能力は、毎回「基本値 ＋ (L−1)×1レベル分（上限まで）」の式で求める（足し込みを保存しない）。
#   兵種の欄：growth（1レベルで上がる量）・growth_pct（基本値の○％、小数は切り捨て）・growth_max（上限）・
#   level_max・exp・exp_mul・exp_max。人材の growth／growth_pct／growth_max は兵種の値を項目ごとに上書きする。
#   troop_ranks：兵1人ずつの [レベル, 経験値] または [レベル, 経験値, {"atk": 2, ...}]。並びは「先に雇った順」。
#     3つ目（省略可）はその兵だけの伸ばした分。項目は hp・atk・def・speed、範囲は人材の battle_bonuses と同じ。
#     4つ目（省略可）はその兵の兵種ID（転職した兵。成長③ #1361）。4つ目があるときは3つ目は {} でもよい。
#     4つ目が無ければ人材の troop。存在しない兵種は読むときに4つ目を外して人材の troop に戻す（誤りにしない）。
#   能力の名前は原作と同じ attack・defense・move も受け付ける（新しい名前を優先、unit_stats.gd）。
#   新方式（"combat": "vt"）の兵種の growth の speed は行動の速さなので、移動の速さには足さない。
extends RefCounted

const Equipment := preload("res://scripts/strategy/scenario_equipment.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")

const STATS: Array[String] = ["hp", "atk", "def", "speed"]
const RULES_PATH := "res://data/strategy/rules.json"
# rules.json に growth が無いときにも使う、全体の既定値（§1.3）。
const DEFAULTS := {"exp": 100, "exp_mul": 1.1, "exp_max": 0, "level_max": 99, "new_troop_level": 1,
	"exp_hit": 1.0, "exp_level_ratio_min": 0.5, "exp_level_ratio_max": 2.0,
	"exp_kill_base": 10, "exp_taken": 0.5, "exp_heal": 1.0, "exp_win": 20}
# 必要量の計算が大きくなりすぎないようにする上限（JSON で安全に扱える整数の範囲）。
const MAX_EXP_NEED := 9_007_199_254_740_991


# 既定値（または base）に、与えた growth の項目（数だけ）を重ねた決まりを返す。
static func rules_with(overrides: Variant, base: Dictionary = {}) -> Dictionary:
	var result := DEFAULTS.duplicate() if base.is_empty() else base.duplicate()
	if overrides is Dictionary:
		for key: Variant in overrides:
			if key is String and result.has(key) and _finite(overrides[key]):
				result[key] = overrides[key]
	return result


# rules.json の growth を既定値に重ねて返す（作品の決まりが無い場面、例えば試験戦闘で使う）。
static func default_rules() -> Dictionary:
	var file := FileAccess.open(RULES_PATH, FileAccess.READ)
	if file == null:
		return rules_with({})
	var data: Variant = JSON.parse_string(file.get_as_text())
	return rules_with(data.get("growth", {}) if data is Dictionary else {})


# 兵種で使えるレベルの上限（兵種の level_max、無ければ全体の決まり）。
static func level_cap(unit_def: Dictionary, rules: Dictionary = {}) -> int:
	var cap: Variant = unit_def.get("level_max", rules.get("level_max", DEFAULTS.level_max))
	return maxi(1, int(cap)) if _finite(cap) else int(DEFAULTS.level_max)


# 1レベルで上がる量（固定量＋基本値の○％の切り捨て）。人材の上書きがあれば項目ごとに優先する。
static func per_level(unit_def: Dictionary, stat: String, person: Dictionary = {}) -> float:
	var base := _number(unit_def.get(stat, 0))
	var fixed := _number(_table(unit_def, person, "growth").get(stat, 0))
	var pct := _number(_table(unit_def, person, "growth_pct").get(stat, 0))
	return fixed + floorf(base * pct / 100.0)


# レベル L の能力 {hp, atk, def, speed}。L は 1〜上限に収める。
static func stats_at(unit_def: Dictionary, level: int, person: Dictionary = {}, rules: Dictionary = {}) -> Dictionary:
	var lv := clampi(level, 1, level_cap(unit_def, rules))
	var limits := _table(unit_def, person, "growth_max")
	var out := {}
	for stat: String in STATS:
		var base := _number(unit_def.get(stat, 0))
		var value := base + float(lv - 1) * per_level(unit_def, stat, person)
		if limits.has(stat) and _finite(limits[stat]):
			# 上限は基本値より下げない（上限は「育ってもここまで」の意味）。
			value = minf(value, maxf(base, float(limits[stat])))
		out[stat] = value
	return out


# レベル L の能力から基本値を引いた加算（戦闘の計算へ渡す値）。Lv1 なら全部 0。
static func stat_bonus(unit_def: Dictionary, level: int, person: Dictionary = {}, rules: Dictionary = {}) -> Dictionary:
	var at := stats_at(unit_def, level, person, rules)
	var out := {}
	for stat: String in STATS:
		out[stat] = float(at[stat]) - _number(unit_def.get(stat, 0))
	return out


# 加算が全部 0 か（0 なら戦闘の計算へ渡さなくてよい）。
static func is_zero_bonus(bonus: Dictionary) -> bool:
	for stat: String in STATS:
		if float(bonus.get(stat, 0.0)) != 0.0:
			return false
	return true


# レベル L から L+1 に要る経験値 ＝ round(exp × exp_mul^(L−1))。exp_max>0 ならそれ以上にしない。
static func exp_need(level: int, unit_def: Dictionary = {}, rules: Dictionary = {}) -> int:
	var base := _pick(unit_def, rules, "exp")
	var mul := _pick(unit_def, rules, "exp_mul")
	var top := _pick(unit_def, rules, "exp_max")
	var need := float(base) * pow(float(mul), float(maxi(1, level) - 1))
	if not is_finite(need) or need > float(MAX_EXP_NEED):
		need = float(MAX_EXP_NEED)
	var result := maxi(1, int(round(need)))
	if top > 0:
		result = mini(result, maxi(1, int(round(top))))
	return result


# 総経験値 ＝ 1〜L−1 の必要量の合計 ＋ 今のレベルの中の経験値。
static func exp_total(level: int, exp_now: float, unit_def: Dictionary = {}, rules: Dictionary = {}) -> float:
	var total := 0.0
	for k in range(1, clampi(level, 1, level_cap(unit_def, rules))):
		total += float(exp_need(k, unit_def, rules))
	return total + maxf(0.0, exp_now)


# 経験値を足して、届いた分だけレベルを上げる（何段でも）。上限では止めて経験値を残す。
# 戻り値：{"level": 新レベル, "exp": 今のレベルの中の経験値, "gained": 上がった段数}
static func add_exp(level: int, exp_now: float, amount: float, unit_def: Dictionary = {}, rules: Dictionary = {}) -> Dictionary:
	var cap := level_cap(unit_def, rules)
	var lv := maxi(1, level)
	var value := maxf(0.0, exp_now + amount)
	var gained := 0
	while lv < cap and value >= float(exp_need(lv, unit_def, rules)):
		value -= float(exp_need(lv, unit_def, rules))
		lv += 1
		gained += 1
	return {"level": lv, "exp": _tidy(value), "gained": gained}


# troop_ranks の形の誤りを日本語で返す（正しければ空）。長さの違いは誤りにしない（読むときにそろえる）。
#   4つ目の兵種IDは文字列かだけを見る。存在しない兵種は誤りにせず、読むときに外す（normalize_ranks）。
static func ranks_problem(ranks: Variant, level_max: int) -> String:
	if ranks == null:
		return ""
	if not ranks is Array:
		return "兵のレベル（troop_ranks）は一覧で書いてください。"
	for row: Variant in ranks:
		if not row is Array or row.size() < 2 or row.size() > 4:
			return "兵のレベル（troop_ranks）は [レベル, 経験値] か [レベル, 経験値, 伸ばした分] か [レベル, 経験値, 伸ばした分, 兵種ID] の組で書いてください。"
		var lv: Variant = row[0]
		var value: Variant = row[1]
		# 上限を超えた分は誤りにせず、読むときに上限へ丸める（作者が後から上限を下げても古い保存が読める）。
		if not _whole(lv) or lv < 1:
			return "兵のレベル（troop_ranks）は 1 以上の整数で書いてください。"
		if not _finite(value) or value < 0:
			return "兵の経験値（troop_ranks）は 0 以上の数で書いてください。"
		if row.size() >= 3:
			var bonus_error := rank_bonus_problem(row[2])
			if not bonus_error.is_empty():
				return "兵の伸ばした分（troop_ranks）：" + bonus_error
		if row.size() == 4 and (not row[3] is String or String(row[3]).is_empty()):
			return "兵の兵種（troop_ranks の4つ目）は兵種IDの文字列で書いてください。"
	return ""


# 兵1人ずつの伸ばした分の誤り（正しければ空）。項目は hp・atk・def・speed だけ、範囲は battle_bonuses と同じ。
static func rank_bonus_problem(bonus: Variant) -> String:
	if not bonus is Dictionary:
		return "能力補正の形式を確認してください。"
	for stat: Variant in bonus:
		if not stat is String or not STATS.has(UnitStats.internal_name(stat)):
			return "能力補正「%s」の項目か値を確認してください（兵ごとは hp・atk・def・speed（attack・defense・move）だけ）。" % str(stat)
	return Equipment.bonuses_problem(bonus)


# troop_ranks の1件から、その兵だけの伸ばした分 {hp, atk, def, speed} を返す（無ければ全部 0）。
static func rank_bonus(row: Variant) -> Dictionary:
	var out := {"hp": 0.0, "atk": 0.0, "def": 0.0, "speed": 0.0}
	if row is Array and row.size() >= 3 and row[2] is Dictionary and rank_bonus_problem(row[2]).is_empty():
		var bonus := UnitStats.stat_table(row[2])
		for stat: String in bonus:
			out[stat] = float(bonus[stat])
	return out


# troop_ranks の1件の兵種ID（4つ目が無ければ base＝人材の troop）。
static func rank_troop(row: Variant, base: String) -> String:
	if row is Array and row.size() == 4 and row[3] is String and not String(row[3]).is_empty():
		return row[3]
	return base


# troop_ranks の1件の兵種を unit にした組を返す（base と同じなら4つ目を外す）。
static func with_rank_troop(row: Array, unit: String, base: String) -> Array:
	var out: Array = row.slice(0, mini(row.size(), 3))
	if unit.is_empty() or unit == base:
		if out.size() == 3 and (not out[2] is Dictionary or (out[2] as Dictionary).is_empty()):
			out.resize(2)
		return out
	if out.size() < 3:
		out.append({})
	out.append(unit)
	return out


# troop_ranks を兵の人数にそろえる。無い・短い → [1, 0] で埋める、長い → 後ろから切る。
# 形の崩れた組は [1, 0] に、レベルは 1〜上限に、経験値は 0 以上に直す。
#   unit_defs（兵種の表）を渡すと4つ目の兵種を確かめる：無い兵種や base と同じ兵種なら4つ目を外し、
#   レベルの上限はその兵の兵種の上限（rules を重ねる）で丸める。渡さないときは4つ目の文字列をそのまま残す。
static func normalize_ranks(ranks: Variant, count: int, level_max: int = 99, unit_defs: Variant = null,
		base: String = "", rules: Dictionary = {}) -> Array:
	var out: Array = []
	if ranks is Array:
		for row: Variant in ranks:
			if out.size() >= maxi(0, count):
				break
			out.append(_clean_rank(row, level_max, unit_defs, base, rules))
	return resize_ranks(out, count, 1)


# 人数を変えたときに troop_ranks を合わせる。増えた分は後ろに [fill_level, 0]、減る分は後ろ（新しい兵）から消す。
static func resize_ranks(ranks: Array, count: int, fill_level: int = 1) -> Array:
	var out: Array = ranks.slice(0, mini(ranks.size(), maxi(0, count)))
	while out.size() < count:
		out.append([maxi(1, fill_level), 0])
	return out


# 1件の [レベル, 経験値]（または伸ばした分・兵種つき）を正しい形にする。
#   伸ばした分は正しい項目だけ残し、0 の項目は省く。何も残らず兵種も無ければ2つの組にする。
static func _clean_rank(row: Variant, level_max: int, unit_defs: Variant = null, base: String = "",
		rules: Dictionary = {}) -> Array:
	if not row is Array or row.size() < 2 or row.size() > 4 or not _finite(row[0]) or not _finite(row[1]):
		return [1, 0]
	var unit := ""
	if row.size() == 4 and row[3] is String and not String(row[3]).is_empty():
		unit = row[3]
		if unit_defs is Dictionary:
			if unit == base or not unit_defs.get(unit) is Dictionary:
				unit = ""
			else:
				level_max = level_cap(unit_defs[unit], rules)
	var out: Array = [clampi(int(row[0]), 1, maxi(1, level_max)), _tidy(maxf(0.0, float(row[1])))]
	var kept := {}
	if row.size() >= 3 and row[2] is Dictionary:
		for stat: Variant in row[2]:
			var value: Variant = row[2][stat]
			if stat is String and STATS.has(UnitStats.internal_name(stat)) and rank_bonus_problem({stat: value}).is_empty() and float(value) != 0.0:
				kept[stat] = value
	if not kept.is_empty() or not unit.is_empty():
		out.append(kept)
	if not unit.is_empty():
		out.append(unit)
	return out


# 兵種の change のうち、レベルが届いていて兵種の表にある転職先（書いた順）。unit_defs が null なら有無を見ない。
static func change_targets(unit_def: Dictionary, level: int, unit_defs: Variant = null) -> Array:
	var targets: Array = []
	var list: Variant = unit_def.get("change", [])
	if not list is Array:
		return targets
	for entry: Variant in list:
		if not entry is Dictionary or not entry.get("unit") is String or String(entry.unit).is_empty():
			continue
		var need: Variant = entry.get("level", 1)
		if not _finite(need) or level < int(need):
			continue
		if unit_defs is Dictionary and not unit_defs.get(entry.unit) is Dictionary:
			continue
		if not targets.has(entry.unit):
			targets.append(entry.unit)
	return targets


# 兵の自動転職の行き先：今の兵種の change で届いた先頭へ移り、移った先にもさらに届く転職があれば続ける。
#   同じ兵種へ戻る並び（輪）は1回で止める。転職しないなら unit をそのまま返す。
static func auto_change_unit(unit: String, level: int, unit_defs: Dictionary) -> String:
	var seen := {unit: true}
	var now := unit
	while unit_defs.get(now) is Dictionary:
		var targets := change_targets(unit_defs[now], level, unit_defs)
		if targets.is_empty() or seen.has(targets[0]):
			break
		now = targets[0]
		seen[now] = true
	return now


# 保存から読んだ経験値を 0 以上の数にする（数でなければ 0）。
static func clean_exp(value: Variant) -> Variant:
	return _tidy(maxf(0.0, float(value))) if _finite(value) else 0


# 人材の上書きを項目ごとに重ねた表（growth・growth_pct・growth_max）。
static func _table(unit_def: Dictionary, person: Dictionary, key: String) -> Dictionary:
	var out := {}
	var vt := UnitStats.is_vt(unit_def)
	var own: Variant = unit_def.get(key, {})
	if own is Dictionary:
		out.merge(UnitStats.stat_table(own, vt), true)
	var over: Variant = person.get(key, {})
	if over is Dictionary:
		out.merge(UnitStats.stat_table(over, vt), true)
	return out


# 兵種の値を優先し、無ければ全体の決まり、それも無ければ既定値。
static func _pick(unit_def: Dictionary, rules: Dictionary, key: String) -> float:
	for source: Dictionary in [unit_def, rules, DEFAULTS]:
		if _finite(source.get(key)):
			return float(source[key])
	return 0.0


# 数として読めればその値、読めなければ 0。
static func _number(value: Variant) -> float:
	return float(value) if _finite(value) else 0.0


# 有限の数（int か float）か（ほかの部品から使う名前）。
static func is_number(value: Variant) -> bool:
	return _finite(value)


# 有限の数（int か float）か。
static func _finite(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


# 整数として扱える数か（JSON から読むと小数型になるため）。
static func _whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and floorf(value) == value)


# 整数で表せる経験値は int にして保存を読みやすくする。
static func _tidy(value: float) -> Variant:
	return int(value) if floorf(value) == value and absf(value) < 9.0e15 else value
