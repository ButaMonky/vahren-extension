# 原作式の技 段階6：func status（能力を上げる技。リーダースキル・個人・部隊・アシスト、#1584）。
# 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.7。戦闘の始めに、効く人の兵種の値を変えた写しを作る（戦闘中は変わらない。仮）。
# 兵種（または部隊の隊長）の欄 classic_status に、status の部品（辞書）を並べる：
#   type   0＝リーダー（部下に効く、既定）、1＝個人（自分だけ）、2＝部隊（隊長のときの自分と部下）、3＝アシスト（自分の隊長に効く）
#   attr   上げる能力（hp・mp・attack・defense・magic・magdef・speed・dext・move・hprec・mprec）、
#          状態・属性の耐性（poi・para・ill・conf・sil・stone・fear・ユーザー属性）、summon_max
#   add2   attr のほかに上げる能力（カンマ区切りか配列）
#   time   能力は上げる %（10 なら 110%、−100 なら 0。公開の説明は「125 なら 125%」だが、作者のデータが上げる % で書かれているのでこちら。仮）、
#          direct が on なら足す数。耐性・summon_max は足す数（耐性は 100 で 10、−100 で 0）
#   yorozu add2 で並べた能力ごとの値（"attack*120, magic*130" か辞書）。書いた能力は time の代わりにこれを使う
# まだ扱わないもの：training・movetype（と add）・value（意味が分からない）。読み飛ばす。
# 兵種の欄 classic_move_scale（#2061）：作品の移動力 1 が、Ex の移動の速さ（マス/秒）のいくつか。direct で移動力を
#   足すときだけ、この数を掛けてから足す（作品の数の「+20」を Ex の速さの単位に直す）。書いていなければ 1。
extends RefCounted

const ClassicSkill := preload("res://scripts/classic_skill.gd")

const LEADER := 0
const SELF := 1
const SQUAD := 2
const ASSIST := 3
const CONSTI_MAX := 10
const CONSTI_DEFAULT := 5
# 原作の能力の名前 → 兵種の欄（UnitStats でそろえた後の名前）。新方式の speed は行動の速さ、move は移動の速さ。
const STATS_VT := {"hp": "hp", "mp": "mp", "attack": "atk", "defense": "def", "magic": "magic", "magdef": "magdef",
	"speed": "action_speed", "dext": "dext", "move": "speed", "hprec": "hprec", "mprec": "mprec"}
const STATS_OLD := {"hp": "hp", "attack": "atk", "defense": "def", "move": "speed"}
const SKIPPED := ["training", "movetype"]
const PARTS_MAX := 32


# 兵種の欄 classic_status（と extra）から、status の部品の一覧を取り出す（形の誤りは捨てる）。
static func parts_of(definition: Dictionary, extra: Variant = null) -> Array:
	var out: Array = []
	for source: Variant in [definition.get("classic_status"), extra]:
		if not source is Array:
			continue
		for part: Variant in source:
			if part is Dictionary and out.size() < PARTS_MAX:
				out.append(part)
	return out


static func kind_of(part: Dictionary) -> int:
	var value: Variant = part.get("type", LEADER)
	return clampi(int(value), LEADER, ASSIST) if value is int or value is float else LEADER


# 召喚先には初期部隊の隊長・部下用の型作成が走らない。指定した兵種は登録前に
# 個人分だけを全プロフィールに共通の能力へ移す。隊長として直接編成しても二重に足さない。
# 元の作品データ、リーダー・部隊・アシストの適用対象と有効順は変えない。
static func personal_bases(definitions: Dictionary) -> Dictionary:
	var result := definitions.duplicate()
	for id in definitions:
		var def: Variant = definitions[id]
		if not def is Dictionary or not is_same(def.get("classic_personal_base"), true):
			continue
		var parts := parts_of(def)
		var own := parts.filter(func(part: Dictionary) -> bool: return kind_of(part) == SELF)
		if own.is_empty():
			continue
		var adjusted := apply(def, own)
		adjusted["classic_status"] = parts.filter(func(part: Dictionary) -> bool: return kind_of(part) != SELF)
		result[id] = adjusted
	return result


# 隊長に効く部品：自分の個人・部隊の部品と、部下のアシストの部品。
static func leader_parts(own: Array, troop_parts: Array) -> Array:
	return own.filter(func(p: Dictionary) -> bool: return kind_of(p) in [SELF, SQUAD]) + \
		troop_parts.filter(func(p: Dictionary) -> bool: return kind_of(p) == ASSIST)


# 部下に効く部品：隊長のリーダー・部隊の部品と、自分の個人の部品。
static func troop_parts(leader_own: Array, own: Array) -> Array:
	return leader_own.filter(func(p: Dictionary) -> bool: return kind_of(p) in [LEADER, SQUAD]) + \
		own.filter(func(p: Dictionary) -> bool: return kind_of(p) == SELF)


# 兵種の値に部品を順に当てた写しを返す（部品が無ければ同じ辞書）。% は掛け合わせ、足す数は足し合わせる。
static func apply(definition: Dictionary, parts: Array, vt := true) -> Dictionary:
	if parts.is_empty():
		return definition
	var out := definition.duplicate(true)
	var stats: Dictionary = STATS_VT if vt else STATS_OLD
	var original_units := vt and definition.has("classic_move_scale")
	for part: Dictionary in parts:
		var direct := _on(part.get("direct", false))
		var time: float = float(part.get("time", 0)) if _number(part.get("time")) else 0.0
		var each := ClassicSkill.yorozu_values(part.get("yorozu"))
		for attr: String in attrs_of(part, original_units):
			if attr in SKIPPED:
				continue
			var value: float = float(each.get(attr, time))
			if stats.has(attr):
				var key: String = stats[attr]
				if direct and attr == "move":
					value *= move_scale(definition)
				if not _number(out.get(key)):
					if not direct:
						continue
					out[key] = 0.0
				if direct:
					out[key] = float(out[key]) + value
				elif original_units:
					# §56.4。増分だけを +0.5 後にゼロ方向へ切り捨ててから加算。
					# 歩行速度は一度作品の整数へ戻す。端数を次の補正に持ち越さない。
					var scale := move_scale(definition) if attr == "move" else 1.0
					var current := roundi(float(out[key]) / scale)
					var delta := int(current * value * 0.01 + 0.5)
					out[key] = maxi(0, current + delta) * scale
				else:
					out[key] = maxf(0.0, float(out[key]) * (100.0 + value) / 100.0)
			elif attr == "summon_max":
				out["summon_max"] = maxi(0, int(out.get("summon_max", 0)) + int(value))
			elif not STATS_VT.has(attr):
				var consti: Dictionary = (out.get("consti") as Dictionary).duplicate() if out.get("consti") is Dictionary else {}
				var level := float(consti.get(attr, CONSTI_DEFAULT))
				# 原作（0x55E642・0x5744D9、#1976）：direct ならその数、無ければ今の強さに足す。
				# 100 以上は最大、−100 以下は 0、ほかは 1〜最大−1 に収める。
				# もう最大で、下げない数なら変えない（原作 0x55E62F）。
				var sum := value if direct else level + value
				if level >= CONSTI_MAX and value >= 0.0:
					pass
				elif sum >= 100.0:
					level = CONSTI_MAX
				elif sum <= -100.0:
					level = 0
				else:
					level = clampf(sum, 1, CONSTI_MAX - 1)
				consti[attr] = level
				out["consti"] = consti
	return out


# 作品の移動力 1 → Ex の移動の速さ（兵種の欄 classic_move_scale、正の数でなければ 1）。
static func move_scale(definition: Dictionary) -> float:
	var v: Variant = definition.get("classic_move_scale")
	return float(v) if (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0 else 1.0


static func attrs_of(part: Dictionary, original_units := false) -> Array[String]:
	var out: Array[String] = []
	var first := String(part.get("attr", "")).strip_edges() if part.get("attr") is String else ""
	if not first.is_empty():
		out.append(first)
	var more: Variant = part.get("add2")
	var items: Array = more if more is Array else (Array(String(more).split(",", false)) if more is String else [])
	# 0x574247。原作の add2 は attr の代わりに順次適用し、同じ能力の再指定も残す。
	if original_units and not items.is_empty():
		out.clear()
	for item: Variant in items:
		var name := String(item).strip_edges()
		if not name.is_empty() and (original_units or not name in out):
			out.append(name)
	return out


static func _on(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return value is String and String(value) == "on"


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
