# ユニットの情報パネルの中身（文）を作る部品。画面には触らない（unit_profile_panel.gd が出す）。
#   兵種の定義（unit_defs の1つ）と、戦闘中なら今の体力・魔力を受け取り、見出しごとの段（section）に分けて返す。
#   段は SECTIONS の順に並ぶ。段を足す・外すときは SECTIONS と sections() の match、_section_〇〇 関数を足し引きする。
#
#   兵種の定義の欄 profile（任意。作品の書き出しが付ける表示だけの文。戦闘の計算には使わない）：
#     {"race": 種族, "sex": 性別, "class": クラス, "level": Lv, "movetype": 移動型の名前,
#      "skills": [技の名前...], "leader_skills": [...], "assist_skills": [...],
#      "stats": {"hp", "mp", "attack", "defense", "magic", "magdef", "speed", "dext", "hprec", "mprec", "move": 作品の元の数}}
#   能力は profile.stats があればその数（作品の元の数）を出す。無ければ兵種の欄の数（Ex の単位）を出す。
#   耐性は兵種の consti（{属性の id: 段階}）を、属性の一覧（attributes.json か stage の _attributes）の
#   name と order（並び順）で文にする。段階の名前と「普通」の段階は rules.json の unit_resist_levels・unit_resist_normal。
extends RefCounted

const SECTIONS := ["header", "stats", "skills", "resist"]

# 能力の行：[欄の名前（1つ目が profile.stats の名前。兵種の欄はどれか1つあれば使う）, 表に出す名前]。原作の情報パネルの順。
const STAT_ROWS := [
	[["hp"], "HP"], [["mp"], "MP"], [["attack", "atk"], "攻撃"], [["defense", "def"], "防御"],
	[["magic"], "魔力"], [["magdef"], "魔抵抗"], [["speed"], "素早さ"], [["dext"], "技術"],
	[["hprec"], "HP回復"], [["mprec"], "MP回復"], [["move"], "移動力"]]

# rules.json に無いときの段階の名前（原作の情報パネルの 11 段階、0 が一番弱い）。
const DEFAULT_RESIST_LEVELS := ["致死", "凄く弱い", "弱い", "少し弱い", "微弱", "普通", "微強", "少し強い", "強い", "凄く強い", "無敵"]
const DEFAULT_RESIST_NORMAL := 5

# 状態異常の耐性の id（Ex の状態の名前）→ 出す名前。属性の一覧に無い id だけ、ここで引く。
const STATUS_NAMES := {"poison": "毒", "paralysis": "麻痺", "silence": "沈黙", "confusion": "混乱",
	"illusion": "幻覚", "stone": "石化", "fear": "恐怖"}


# 段の一覧 [{"title": 見出し, "lines": [文...]}]。中身が無い段は入れない。
#   live：戦闘中の今の値 {"hp": [今, 最大], "mp": [今, 最大], "team": "味方" など}。編成画面では {}。
static func sections(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> Array:
	var out := []
	for key: String in SECTIONS:
		var section := {}
		match key:
			"header": section = _section_header(def, attributes, rules, live)
			"stats": section = _section_stats(def, attributes, rules, live)
			"skills": section = _section_skills(def, attributes, rules, live)
			"resist": section = _section_resist(def, attributes, rules, live)
		if not (section.get("lines", []) as Array).is_empty():
			out.append(section)
	return out


# 見出しと行を1つの文にする（試験と、文だけで見たいとき用）。
static func text(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> String:
	var parts := PackedStringArray()
	for section: Dictionary in sections(def, attributes, rules, live):
		if not String(section.title).is_empty():
			parts.append("【%s】" % section.title)
		parts.append("\n".join(PackedStringArray(section.lines)))
	return "\n".join(parts)


static func _section_header(def: Dictionary, _attributes: Dictionary, _rules: Dictionary, live: Dictionary) -> Dictionary:
	var profile: Dictionary = _profile(def)
	var lines := PackedStringArray()
	var name := String(def.get("name", "?"))
	if live.has("team"):
		name += "　（%s）" % String(live.team)
	lines.append(name)
	var who := PackedStringArray()
	for key: String in ["race", "sex"]:
		if not String(profile.get(key, "")).is_empty():
			who.append(String(profile[key]))
	if not who.is_empty():
		lines.append("・".join(who))
	var klass := String(profile.get("class", ""))
	var level: Variant = profile.get("level")
	if not klass.is_empty() or level != null:
		lines.append(("%s　" % klass if not klass.is_empty() else "") + ("Lv %d" % int(level) if level != null else ""))
	if not String(profile.get("movetype", "")).is_empty():
		lines.append("移動型：" + String(profile.movetype))
	return {"title": "", "lines": lines}


static func _section_stats(def: Dictionary, _attributes: Dictionary, _rules: Dictionary, live: Dictionary) -> Dictionary:
	var lines := PackedStringArray()
	var row := PackedStringArray()
	var stats: Variant = _profile(def).get("stats")
	var source: Dictionary = stats if stats is Dictionary and not (stats as Dictionary).is_empty() else def
	for entry: Array in STAT_ROWS:
		var label := String(entry[1])
		var shown := ""
		if label in ["HP", "MP"] and live.get(label.to_lower()) is Array:
			var pair: Array = live[label.to_lower()]
			shown = "%s / %s" % [_number(float(pair[0])), _number(float(pair[1]))]
		else:
			for key: String in entry[0]:
				var v: Variant = source.get(key)
				if v is int or v is float:
					shown = _number(float(v))
					break
		if shown.is_empty():
			continue
		row.append("%s %s" % [label, shown])
		if row.size() == 3:
			lines.append("　".join(row))
			row.clear()
	if not row.is_empty():
		lines.append("　".join(row))
	return {"title": "能力", "lines": lines}


static func _section_skills(def: Dictionary, _attributes: Dictionary, _rules: Dictionary, _live: Dictionary) -> Dictionary:
	var profile: Dictionary = _profile(def)
	var lines := PackedStringArray()
	for name: Variant in profile.get("skills", []):
		lines.append("・" + String(name))
	var leader: Array = profile.get("leader_skills", [])
	if not leader.is_empty():
		lines.append("リーダースキル：" + "、".join(PackedStringArray(leader)))
	var assist: Array = profile.get("assist_skills", [])
	if not assist.is_empty():
		lines.append("アシストスキル：" + "、".join(PackedStringArray(assist)))
	return {"title": "技", "lines": lines}


# 耐性：普通でない物だけ、段階ごとに1行（例「凄く弱い：雷、光」）。段階は弱い順、名前は属性の並び順。
static func _section_resist(def: Dictionary, attributes: Dictionary, rules: Dictionary, _live: Dictionary) -> Dictionary:
	var consti: Variant = def.get("consti")
	var lines := PackedStringArray()
	if not consti is Dictionary:
		return {"title": "耐性", "lines": lines}
	var levels: Array = resist_levels(rules)
	var normal := resist_normal(rules, levels.size())
	var groups := {}
	for id: Variant in consti:
		var v: Variant = consti[id]
		if not (v is int or v is float):
			continue
		var level := clampi(int(v), 0, levels.size() - 1)
		if level == normal:
			continue
		if not groups.has(level):
			groups[level] = []
		(groups[level] as Array).append(String(id))
	var keys := groups.keys()
	keys.sort()
	for level: int in keys:
		var ids: Array = groups[level]
		ids.sort_custom(func(a: String, b: String) -> bool:
			var oa := _attribute_order(attributes, a)
			var ob := _attribute_order(attributes, b)
			return oa < ob if oa != ob else a < b)
		var names := PackedStringArray()
		for id: String in ids:
			names.append(attribute_name(attributes, id))
		lines.append("%s：%s" % [String(levels[level]), "、".join(names)])
	return {"title": "耐性", "lines": lines}


static func resist_levels(rules: Dictionary) -> Array:
	var levels: Variant = rules.get("unit_resist_levels")
	if levels is Array and (levels as Array).size() >= 2 and (levels as Array).all(func(x: Variant) -> bool: return x is String):
		return levels
	return DEFAULT_RESIST_LEVELS


static func resist_normal(rules: Dictionary, count: int) -> int:
	var v: Variant = rules.get("unit_resist_normal")
	if (v is int or v is float) and int(v) >= 0 and int(v) < count:
		return int(v)
	return mini(DEFAULT_RESIST_NORMAL, count - 1)


# 属性の名前：属性の一覧の name（無ければ状態異常の名前、それも無ければ id のまま）。
static func attribute_name(attributes: Dictionary, id: String) -> String:
	var entry: Variant = attributes.get(id)
	var name := _trim(String(entry.get("name", ""))) if entry is Dictionary else ""
	return name if not name.is_empty() else String(STATUS_NAMES.get(id, id))


# 前後の空白（全角の空白も）を外す。作品によっては表示名を全角の空白で詰めて並べている。
static func _trim(s: String) -> String:
	var out := s.strip_edges()
	while out.begins_with("　") or out.ends_with("　"):
		out = out.trim_prefix("　").trim_suffix("　").strip_edges()
	return out


static func _attribute_order(attributes: Dictionary, id: String) -> float:
	var entry: Variant = attributes.get(id)
	if entry is Dictionary and (entry.get("order") is int or entry.get("order") is float):
		return float(entry.order)
	return 1e9


static func _profile(def: Dictionary) -> Dictionary:
	var p: Variant = def.get("profile")
	return p if p is Dictionary else {}


static func _number(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
