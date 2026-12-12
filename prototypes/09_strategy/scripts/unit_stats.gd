# 兵種・人材・成長・装備の能力の名前を、原作ヴァーレントゥーガと同じ名前でも読めるようにそろえる部品。
#   仕様：docs/codex/tasks/BATTLE-VT-COMBAT.md §1・§6（段階①「土台」#1482）。計算はまだ今の名前で行う。
#   読み替え：attack → atk、defense → def、move（数）→ speed（移動の速さ）。新しい名前があればそちらを優先。
#   動き方（foot・fly など）は今どおり "move" の文字列。原作の名前 movetype でも書ける（数の move と併用するとき）。
#   作品が新方式（"combat": "vt"）なら speed は「行動の速さ」の意味なので移動には使わず action_speed に移し、
#   移動の速さは move（無ければ既定 DEFAULT_MOVE）を使う。
#   新しい欄（mp・magic・magdef・dext・hprec・mprec・brave・consti・summon_max・custom）は消さずにそのまま残す。
#   元の辞書は書き換えない。直す所が無ければ同じ辞書をそのまま返す（今の作品の動きと照合値を変えない）。
extends RefCounted

# 新しい名前 → 今の計算で使う名前。
const ALIASES := {"attack": "atk", "defense": "def", "move": "speed"}
# 段階①では読み込み・保存で残すだけの欄（計算にはまだ使わない）。
const VT_FIELDS: Array[String] = ["mp", "magic", "magdef", "dext", "hprec", "mprec", "brave", "consti", "summon_max", "custom"]
# 新方式で move を省いたときの移動の速さ（BattleNative.add_unit_type の speed の既定と同じ）。
const DEFAULT_MOVE := 1.0
# 新方式の作品の speed（行動の速さ）を、そろえた後に入れておく欄。
const ACTION_SPEED := "action_speed"
# そろえ済みの印（値は新方式か）。2回通しても結果が変わらないようにする。
const MARK := "_stats_vt"
const GROWTH_TABLES: Array[String] = ["growth", "growth_pct", "growth_max"]


# 作品（シナリオ・ステージ・rules）が新方式か。"combat": "vt" を本体か rules の中に書く。
static func vt_combat(source: Variant) -> bool:
	if not source is Dictionary:
		return false
	if source.get("combat") == "vt":
		return true
	var rules: Variant = source.get("rules")
	return rules is Dictionary and rules.get("combat") == "vt"


# 兵種の表をまとめてそろえる（並び順は保つ）。
static func units(defs: Dictionary, vt := false) -> Dictionary:
	var out := {}
	for id: Variant in defs:
		var definition: Variant = defs[id]
		out[id] = unit_def(definition, vt) if definition is Dictionary else definition
	return out


# 1つの兵種を、計算で使う名前（atk・def・speed・move＝動き方）にそろえた複製を返す。
static func unit_def(definition: Dictionary, vt := false) -> Dictionary:
	if definition.has(MARK) or not _needs_change(definition, vt):
		return definition
	var out := definition.duplicate()
	if definition.has("attack"):
		out["atk"] = definition.attack
	if definition.has("defense"):
		out["def"] = definition.defense
	var move: Variant = definition.get("move")
	if _number(move):
		out["speed"] = move
	if vt:
		if definition.has("speed") and not definition.has(ACTION_SPEED):
			out[ACTION_SPEED] = definition.speed
		if not _number(move):
			out["speed"] = DEFAULT_MOVE
	# 動き方：movetype を優先。数の move しか無いときは歩き。
	if definition.get("movetype") is String:
		out["move"] = definition.movetype
	elif not move is String:
		out["move"] = "foot"
	for key: String in GROWTH_TABLES:
		if definition.get(key) is Dictionary:
			out[key] = stat_table(definition[key], vt)
	out[MARK] = vt
	return out


# 新方式の印の付いた兵種か（そろえた後の兵種で、成長の表の speed を移動として読まないため）。
static func is_vt(definition: Dictionary) -> bool:
	return bool(definition.get(MARK, false))


# 成長・能力補正の表 {能力名: 数} の名前をそろえる。新しい名前を優先。直す所が無ければ同じ辞書を返す。
#   vt が真なら speed は行動の速さとして action_speed に移す（移動の速さは move）。
static func stat_table(table: Dictionary, vt := false) -> Dictionary:
	var changed := vt and table.has("speed")
	for key: Variant in ALIASES:
		changed = changed or table.has(key)
	if not changed:
		return table
	var out := {}
	for key: Variant in table:
		if ALIASES.has(key):
			continue
		if vt and key == "speed":
			out[ACTION_SPEED] = table[key]
		else:
			out[key] = table[key]
	for key: String in ALIASES:
		if table.has(key):
			out[ALIASES[key]] = table[key]
	return out


# 表の1つの名前を計算で使う名前にする（新しい名前でなければそのまま）。
static func internal_name(key: String) -> String:
	return ALIASES.get(key, key)


# 制作画面で値を書き戻す欄の名前。作者が新しい名前で書いた兵種なら新しい名前へ書く（古い名前を増やさない）。
#   新方式の作品の移動の速さは常に move。
static func authored_key(definition: Dictionary, key: String, vt := false) -> String:
	for alias: String in ALIASES:
		if ALIASES[alias] == key and (definition.has(alias) or (key == "speed" and vt)):
			if alias == "move" and definition.get("move") is String:
				continue
			return alias
	return key


# 制作画面で動き方（foot・fly など）を書き戻す欄の名前。数の move を持つ兵種なら movetype。
static func move_type_key(definition: Dictionary) -> String:
	return "movetype" if definition.has("movetype") or _number(definition.get("move")) else "move"


static func _needs_change(definition: Dictionary, vt: bool) -> bool:
	if vt or definition.has("attack") or definition.has("defense") or definition.has("movetype") or _number(definition.get("move")):
		return true
	for key: String in GROWTH_TABLES:
		var table: Variant = definition.get(key)
		if table is Dictionary and not is_same(stat_table(table), table):
			return true
	return false


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
