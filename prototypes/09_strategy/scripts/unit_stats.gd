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


# ---- 新方式のダメージの式（段階②a、BATTLE-VT-COMBAT.md §3・§3.1・§3.2）----
# 属性の一覧（形式 vahren-attributes 版1）。{"attributes": {id: {"name": 表示名, "color": 色}}}。
const ATTRIBUTES_PATH := "res://data/attributes.json"
const ATTRIBUTES_FORMAT := "vahren-attributes"
# 威力の元の種類 → C++ の番号（battle_core.h の VtStrType）。fix は fixed の別名。
const STR_TYPES := {"attack": 0, "magic": 1, "attack_magic": 2, "attack_dext": 3, "magic_dext": 4, "fixed": 5, "fix": 5}
const STR_NONE := -1
const CONSTI_DEFAULT := 5
const CONSTI_MAX := 10
# 技から兵種の型へ写す欄（技が持たなければ消す：新方式では attack×100% として読む）。
const SKILL_DAMAGE_FIELDS: Array[String] = ["str", "str_ratio", "attr", "damage_range_adjust", "add", "add_per"]
# 技の消費魔力を型に置く名前（§4、段階③）。兵種の mp は魔力の最大なので、技の mp はこの名前で写す。
#   兵種に直接書くと、その兵種の普段の攻撃の消費になる。0・-1（原作の「魔力なしでも撃てる」）は消費なし。
const SKILL_MP := "skill_mp"
# 状態異常（§5、段階④）：技の add に書く状態の ID（属性の一覧の ID・表示名、原作の名前も可）→ C++ の種類の番号
#   （battle_core.h の VtStatusKind）。0〜6 は受け手ごとに値を持つ状態、7〜9 は命中のときだけ働く。
const STATUS_KINDS := {"poison": 0, "paralysis": 1, "silence": 2, "confusion": 3, "illusion": 4, "stone": 5, "fear": 6,
	"drain_hp": 7, "drain_mp": 8, "death": 9}
const STATUS_ALIASES := {"poi": "poison", "para": "paralysis", "sil": "silence", "conf": "confusion", "ill": "illusion",
	"suck": "drain_hp", "magsuck": "drain_mp"}
# 値を持つ状態の並び（C++ の 0〜6）と、掛かっている間にかける Ex の効果の既定（rules.vt.status_effects で変える）。
#   7種とも effects.json に見た目の効果がある（無いものは「掛かった印」だけ。麻痺・石化は止まる、沈黙は魔力の技を撃てない）。
const VT_STATUS_IDS: Array[String] = ["poison", "paralysis", "silence", "confusion", "illusion", "stone", "fear"]
# 7 種それぞれの見た目の効果（data/effects.json）。働き（動けない・撃てないなど）は C++ が状態の値で決めるので、
#   ここの効果は「掛かっている間の見た目の印」。別の見た目にしたいときは rules.vt.status_effects で差し替える。
const DEFAULT_STATUS_EFFECTS := {"poison": "poison", "paralysis": "paralysis", "silence": "silence", "confusion": "confusion",
	"illusion": "illusion", "stone": "stone", "fear": "fear"}


# 属性の一覧を読む。読めなければ空。
static func load_attributes(path := ATTRIBUTES_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("format") != ATTRIBUTES_FORMAT or not data.get("attributes") is Dictionary:
		push_warning("属性の一覧（%s）の形式が違います" % path)
		return {}
	return data.attributes


# 属性の ID と表示名 → 番号（一覧に書いた順）。耐性・技の属性はどちらの名前でも書ける。
static func attribute_index(attributes: Dictionary) -> Dictionary:
	var out := {}
	var n := 0
	for id: Variant in attributes:
		out[String(id)] = n
		var entry: Variant = attributes[id]
		if entry is Dictionary and entry.get("name") is String and not out.has(entry.name):
			out[entry.name] = n
		n += 1
	return out


# 威力の元 str を読む。{"type": "attack", "pct": 100} か "attack*100"（"*数" を省くと 100%）。
#   読めなければ {}（新方式では attack×100% として扱う）。返す形は {"type": 番号, "pct": 数, "ratio"?: 数}。
static func parse_str(value: Variant) -> Dictionary:
	var kind := ""
	var pct: Variant = 100.0
	var out := {}
	if value is Dictionary:
		kind = String(value.get("type", ""))
		pct = value.get("pct", 100.0)
		if _number(value.get("ratio")):
			out["ratio"] = float(value.ratio)
	elif value is String:
		var parts: PackedStringArray = (value as String).replace(" ", "").split("*")
		kind = parts[0]
		if parts.size() > 1:
			pct = float(parts[1]) if parts[1].is_valid_float() else NAN
	else:
		return {}
	if not STR_TYPES.has(kind) or not _number(pct):
		return {}
	out["type"] = STR_TYPES[kind]
	out["pct"] = maxf(0.0, float(pct))
	return out


# 技の威力の元・属性などを、技を当てた兵種の型へ写す（CombatSkill.apply の後に、新方式のときだけ）。
static func with_skill_damage(definition: Dictionary, skill: Dictionary) -> Dictionary:
	var out := definition.duplicate()
	for key: String in SKILL_DAMAGE_FIELDS:
		out.erase(key)
		if skill.has(key):
			out[key] = skill[key]
	out.erase(SKILL_MP)
	if _number(skill.get("mp")):
		out[SKILL_MP] = skill.mp
	return out


# C++ の BattleNative.set_unit_type_vt に渡す辞書を作る（兵種・物の能力と、型に付いた技の欄）。
static func vt_native(definition: Dictionary, attr_index: Dictionary) -> Dictionary:
	var count: int = (attr_index.values().max() + 1) if not attr_index.is_empty() else 0
	var consti := PackedInt32Array()
	consti.resize(count)
	consti.fill(CONSTI_DEFAULT)
	var table: Variant = definition.get("consti")
	if table is Dictionary:
		for key: Variant in table:
			var index: Variant = attr_index.get(String(key))
			if index is int and _number(table[key]):
				consti[index] = clampi(roundi(float(table[key])), 0, CONSTI_MAX)
	var strength := parse_str(definition.get("str"))
	var ratio: Variant = definition.get("str_ratio", strength.get("ratio", -1.0))
	var attr: Variant = definition.get("attr", "")
	var adjust: Variant = definition.get("damage_range_adjust", 0.0)
	return {
		"magic": _stat(definition, "magic"), "magdef": _stat(definition, "magdef"), "dext": _stat(definition, "dext"),
		"consti": consti,
		"str_type": int(strength.get("type", STR_NONE)),
		"str_pct": float(strength.get("pct", 100.0)),
		"str_ratio": float(ratio) if _number(ratio) else -1.0,
		"attr": int(attr_index.get(String(attr), -1)) if attr is String and not attr.is_empty() else -1,
		"range_adjust": maxf(0.0, float(adjust)) if _number(adjust) else 0.0,
		# 行動の速さ（§2、段階②b）。書いていなければ -1（C++ が今の cooldown と同じ間隔の値を使う）。
		"action_speed": maxf(0.0, float(definition[ACTION_SPEED])) if _number(definition.get(ACTION_SPEED)) else -1.0,
		# 魔力と回復（§4、段階③）。mp = 魔力の最大、skill_mp = 技の消費（負は使うと MP が増える、#2092）。
		"mp": maxf(0.0, _stat(definition, "mp")), "hprec": _stat(definition, "hprec"),
		"mprec": _stat(definition, "mprec"), SKILL_MP: _stat(definition, SKILL_MP),   # hprec・mprec は負も残す（行動の回ごとに減る、#2108）
		"no_knock": no_knock(definition.get("no_knock")),
		"heal_max": float(definition.get("heal_max")) if _number(definition.get("heal_max")) else 0.0,
		"stat_max": stat_max(definition),
		"classic_move_scale": _stat(definition, "classic_move_scale"),
		# 勇敢さ（原作 brave、接敵したての先制の確率 %、#2425）。書いていなければ 50（原作の既定）。
		"brave": float(definition["brave"]) if _number(definition.get("brave")) else 50.0,
	}.merged(status_native(definition, attr_index))


# 戦闘中に上げ下げできる幅（#2037、原作の attack_max など、%）。C++ の UnitStat の順（STAT_NAMES）。書いていなければ 0（上げ下げしない）。
const STAT_NAMES := ["hp", "mp", "attack", "defense", "magic", "magdef", "speed", "dext", "move", "hprec", "mprec"]


static func stat_max(definition: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(STAT_NAMES.size())
	for i in STAT_NAMES.size():
		var value: Variant = definition.get(STAT_NAMES[i] + "_max")
		if _number(value):
			out[i] = clampi(roundi(float(value)), -1000, 10000)
	return out


# 吹き飛ばしの耐性（#1892、原作 no_knock）。数はそのまま、on は 1000000（原作 0x57255E）、無い・読めないは 0。
static func no_knock(value: Variant) -> int:
	if _number(value):
		return clampi(roundi(float(value)), -1000000, 1000000)
	return 1000000 if str(value) == "on" else 0


# 技の add・add_per（§5、段階④）を C++ の形に：{"add_kind": 種類の番号, "add_attr": 耐性を見る属性の番号, "add_per": %}。
#   読めない状態の名前は捨てる。同じ状態を2回書いたら1回にする。add_per が無ければ 100。
static func status_native(definition: Dictionary, attr_index: Dictionary) -> Dictionary:
	var kinds := PackedInt32Array()
	var attrs := PackedInt32Array()
	var list: Variant = definition.get("add", [])
	if list is String:
		list = [list]
	if list is Array:
		for entry: Variant in list:
			var id := status_id(entry, attr_index)
			if id.is_empty() or kinds.has(int(STATUS_KINDS[id])):
				continue
			kinds.append(int(STATUS_KINDS[id]))
			attrs.append(int(attr_index.get(id, -1)))
	var per: Variant = definition.get("add_per", 100.0)
	return {"add_kind": kinds, "add_attr": attrs, "add_per": clampf(float(per), 0.0, 100.0) if _number(per) else 100.0}


# 状態の名前（ID・原作の名前・属性の表示名）→ STATUS_KINDS の ID。読めなければ ""。
static func status_id(value: Variant, attr_index: Dictionary) -> String:
	if not value is String:
		return ""
	var name: String = STATUS_ALIASES.get(value, value)
	if STATUS_KINDS.has(name):
		return name
	var index: Variant = attr_index.get(name)
	if index is int:
		for id: String in STATUS_KINDS:
			if attr_index.get(id) == index:
				return id
	return ""


# 状態 → 効果の番号の並び（VT_STATUS_IDS の順、-1 = 印だけ）。rules.vt.status_effects（{状態: 効果の ID}）が
#   既定 DEFAULT_STATUS_EFFECTS を上書きする（"" で効果なし）。効果の一覧に無い ID は -1。
static func status_effect_index(rules: Dictionary, effect_ids: Array) -> Array:
	var table := DEFAULT_STATUS_EFFECTS.duplicate()
	var vt: Variant = rules.get("vt")
	if vt is Dictionary and vt.get("status_effects") is Dictionary:
		for key: Variant in vt.status_effects:
			var id: String = STATUS_ALIASES.get(String(key), String(key))
			var effect: Variant = vt.status_effects[key]
			if VT_STATUS_IDS.has(id) and effect is String:
				table[id] = effect
	var out := []
	for id: String in VT_STATUS_IDS:
		out.append(effect_ids.find(String(table.get(id, ""))) if not String(table.get(id, "")).is_empty() else -1)
	return out


static func _stat(definition: Dictionary, key: String) -> float:
	var value: Variant = definition.get(key, 0.0)
	return float(value) if _number(value) else 0.0
