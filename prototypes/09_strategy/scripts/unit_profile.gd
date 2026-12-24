# ユニットの情報パネルの中身を作る部品。画面には触らない（unit_profile_panel.gd が並べる）。
#   兵種の定義（unit_defs の1つ）と、戦闘中なら今の値を受け取り、パネルに出す物を辞書（model）で返す。
#   並べ方は原作の詳細パネルにならう（#2064）：見出し（名前・種族・Lv・クラス・性別）、能力の表（今 / 元）、
#   技のアイコン、耐性（1つずつ「〇〇に段階」、段階ごとの色）、顔。
#   出す物を足すときは model() に欄を足し、unit_profile_panel.gd で並べる。
#
#   兵種の定義の欄 profile（任意。作品の書き出しが付ける表示だけの文。戦闘の計算には使わない）：
#     {"race": 種族, "sex": 性別, "class": クラス, "level": Lv, "movetype": 移動型の名前,
#      "skills": [技の名前...], "skill_icons": [[アイコンの絵のパス（重ねる順）]...], "leader_skills": [...], "assist_skills": [...],
#      "stats": {"hp", "mp", "attack", "defense", "magic", "magdef", "speed", "dext", "hprec", "mprec", "move",
#                "summon_max", "finance": 作品の元の数}}
#   能力は profile.stats があればその数（作品の元の数）。無ければ兵種の欄の数（Ex の単位）。
#   耐性は兵種の consti（{属性の id: 段階}）を、属性の一覧（attributes.json か stage の _attributes）の
#   name と order（並び順）で文にする。panel_hidden の属性は出さない。段階の名前・色・「普通」の段階は rules.json の
#   unit_resist_levels・unit_resist_colors・unit_resist_normal。
extends RefCounted

# 能力の行：[欄の名前（1つ目が profile.stats の名前。兵種の欄はどれか1つあれば使う）, 表に出す名前]。原作の詳細パネルの順。
const STAT_ROWS := [
	[["hp"], "HP"], [["mp"], "MP"], [["attack", "atk"], "攻撃"], [["defense", "def"], "防御"],
	[["magic"], "魔力"], [["magdef"], "魔抵抗"], [["speed"], "素早さ"], [["dext"], "技術"],
	[["hprec"], "HP回復"], [["mprec"], "MP回復"], [["move"], "移動力"], [["summon_max"], "召喚"], [["finance"], "財政力"]]

# rules.json に無いときの段階の名前と色（原作の詳細パネル：0 が一番弱い 11 段階。色は 0〜3 緑・4〜6 白・7〜10 黄）。
const DEFAULT_RESIST_LEVELS := ["致死", "凄く弱い", "弱い", "少し弱い", "微弱", "普通", "微強", "少し強い", "強い", "凄く強い", "無敵"]
const DEFAULT_RESIST_COLORS := ["#40ff40", "#40ff40", "#40ff40", "#40ff40", "#ffffff", "#ffffff", "#ffffff",
	"#ffff00", "#ffff00", "#ffff00", "#ffff00"]
const DEFAULT_RESIST_NORMAL := 5

# 状態異常の耐性の id（Ex の状態の名前）→ 出す名前。属性の一覧に無い id だけ、ここで引く。
const STATUS_NAMES := {"poison": "毒", "paralysis": "麻痺", "silence": "沈黙", "confusion": "混乱",
	"illusion": "幻覚", "stone": "石化", "fear": "恐怖"}


# パネルに出す物。live：戦闘中の今の値 {"stats": {能力の名前（profile.stats と同じ）: 今の数か [今, 最大]}, "team": "味方" など}。
static func model(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> Dictionary:
	var profile := _profile(def)
	var title := String(def.get("name", "?"))
	if not String(profile.get("race", "")).is_empty():
		title += "（%s）" % String(profile.race)
	if live.has("team"):
		title += "　[%s]" % String(live.team)
	var sub := PackedStringArray()
	if profile.get("level") != null:
		sub.append("Lv%d" % int(profile.level))
	# 兵種名を消す移植元の記号は、レベルを切り替えた後も表示しない。
	if String(profile.get("class", "")) not in ["", "@"]:
		sub.append(String(profile["class"]))
	var subtitle := " ".join(sub)
	if not String(profile.get("sex", "")).is_empty():
		subtitle += "（%s）" % String(profile.sex)
	return {"title": title, "subtitle": subtitle, "movetype": String(profile.get("movetype", "")),
		"stats": stat_rows(def, live), "skills": skill_list(def),
		"leader_skills": profile.get("leader_skills", []), "assist_skills": profile.get("assist_skills", []),
		"resist": resist_rows(def, attributes, rules), "face": String(def.get("face", ""))}


# 能力の行 [{"label", "now", "base"}]（数は文字）。戦闘中でなければ now は base と同じ。
static func stat_rows(def: Dictionary, live := {}) -> Array:
	var stats: Variant = _profile(def).get("stats")
	var source: Dictionary = stats if stats is Dictionary and not (stats as Dictionary).is_empty() else def
	var now: Dictionary = live.get("stats", {}) if live.get("stats") is Dictionary else {}
	var out := []
	for entry: Array in STAT_ROWS:
		var base: Variant = null
		for key: String in entry[0]:
			if source.get(key) is int or source.get(key) is float:
				base = source[key]
				break
		if base == null:
			continue
		var current: Variant = now.get(entry[0][0], base)
		if current is Array and (current as Array).size() == 2:   # [今, 最大]（HP・MP）
			base = current[1]
			current = current[0]
		# 原作の詳細パネルは整数で出す（技で % 上げた端数は丸める）。
		out.append({"label": String(entry[1]), "now": str(roundi(float(current))), "base": str(roundi(float(base)))})
	return out


# profile.skills、skill_icons、任意の skill_details は同じ位置で対応する。
# 同名でも別の技があるので表示名でまとめない。画像は下から上へパスまたは {path, alpha}。
# alpha は原作の * 整数。0 は元画像のまま、非0 は下位8ビットを使う（#2302）。
static func skill_list(def: Dictionary) -> Array:
	var profile := _profile(def)
	var names: Array = profile.get("skills", []) if profile.get("skills") is Array else []
	var icons: Array = profile.get("skill_icons", []) if profile.get("skill_icons") is Array else []
	var details: Array = profile.get("skill_details", []) if profile.get("skill_details") is Array else []
	var out := []
	for i in names.size():
		var icon: Array = icons[i] if i < icons.size() and icons[i] is Array else []
		var row := {"name": String(names[i]), "icon": icon}
		if i < details.size() and details[i] is Dictionary:
			row["detail"] = details[i]
			row["tooltip"] = _skill_tooltip(row.name, details[i])
			# 内部処理用の無名の技が空のマスにならないよう、表示する情報がない場合だけ省く。
			if icon.is_empty() and row.tooltip.is_empty():
				continue
		out.append(row)
	return out


# rows（skill_list の結果）から gone（[{"id", "name"}]）の技を外す（#2786）。
#   技の ID がある行は ID（"__" より前）で、無い行は名前で比べる。
static func remove_skills(rows: Array, gone: Array) -> void:
	for skill: Dictionary in gone:
		var base := String(skill.id).get_slice("__", 0)
		for i in range(rows.size() - 1, -1, -1):
			var id := String(rows[i].get("detail", {}).get("id", ""))
			if (id.get_slice("__", 0) == base) if not id.is_empty() else rows[i].name == skill.name:
				rows.remove_at(i)


# 0.67 0x5A0450 の通常6種。hide_help=on は自動の数値説明を省くが、作者の本文は残す。
# 未指定の技や旧形式は名前だけ。技の計算式や使用者ごとの補正値はここでは推定しない。
static func _skill_tooltip(title: String, detail: Dictionary) -> String:
	if detail.get("func") not in ["missile", "sword", "charge", "heal", "status", "summon"]:
		return title
	var lines := PackedStringArray()
	if not title.is_empty():
		lines.append(title)
	if detail.get("hide_help") != "on":
		var stats := PackedStringArray()
		for key: String in ["range", "mp"]:
			var value := str(detail.get(key, ""))
			if value.is_valid_int() and int(value) != 0:
				stats.append(("射程 " if key == "range" else "消費MP ") + value)
		if not stats.is_empty():
			lines.append("　".join(stats))
	var body: Variant = detail.get("help")
	if body is String:
		var text := String(body).replace("$", "\n").strip_edges()
		if not text.is_empty():
			lines.append(text)
	return "\n".join(lines)


# 耐性の行 [{"id", "name", "level", "text": 「〇〇に段階」, "color"}]。普通は入れない。属性の並び順（同じなら id 順）。
static func resist_rows(def: Dictionary, attributes: Dictionary, rules: Dictionary) -> Array:
	var consti: Variant = def.get("consti")
	var out := []
	if not consti is Dictionary:
		return out
	var levels: Array = resist_levels(rules)
	var colors: Array = resist_colors(rules, levels.size())
	var normal := resist_normal(rules, levels.size())
	for id: Variant in consti:
		var v: Variant = consti[id]
		if not (v is int or v is float):
			continue
		var level := clampi(int(v), 0, levels.size() - 1)
		if level == normal or _attribute_hidden(attributes, String(id)):
			continue
		var name := attribute_name(attributes, String(id))
		out.append({"id": String(id), "name": name, "level": level, "order": _attribute_order(attributes, String(id)),
			"text": "%sに%s" % [name, String(levels[level])], "color": String(colors[level])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order if a.order != b.order else a.id < b.id)
	return out


# 文だけで見たいとき・試験用。
static func text(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> String:
	var m := model(def, attributes, rules, live)
	var lines := PackedStringArray([m.title])
	if not String(m.subtitle).is_empty():
		lines.append(m.subtitle)
	if not String(m.movetype).is_empty():
		lines.append("移動型：" + String(m.movetype))
	for row: Dictionary in m.stats:
		lines.append("%s %s" % [row.label, row.now if row.now == row.base else "%s/%s" % [row.now, row.base]])
	for skill: Dictionary in m.skills:
		lines.append("・" + String(skill.name))
	if not (m.leader_skills as Array).is_empty():
		lines.append("リーダースキル：" + "、".join(PackedStringArray(m.leader_skills)))
	if not (m.assist_skills as Array).is_empty():
		lines.append("アシストスキル：" + "、".join(PackedStringArray(m.assist_skills)))
	for row: Dictionary in m.resist:
		lines.append(String(row.text))
	return "\n".join(lines)


static func resist_levels(rules: Dictionary) -> Array:
	var levels: Variant = rules.get("unit_resist_levels")
	if levels is Array and (levels as Array).size() >= 2 and (levels as Array).all(func(x: Variant) -> bool: return x is String):
		return levels
	return DEFAULT_RESIST_LEVELS


static func resist_colors(rules: Dictionary, count: int) -> Array:
	var colors: Variant = rules.get("unit_resist_colors")
	if colors is Array and (colors as Array).size() == count and (colors as Array).all(func(x: Variant) -> bool: return x is String and Color.html_is_valid(x)):
		return colors
	if count == DEFAULT_RESIST_COLORS.size():
		return DEFAULT_RESIST_COLORS
	var white := []
	white.resize(count)
	white.fill("#ffffff")
	return white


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


# 属性の一覧で panel_hidden の属性は情報パネルに出さない（#2084。原作で表示名を空白で枠の外へ押し出して隠している属性など）。
static func _attribute_hidden(attributes: Dictionary, id: String) -> bool:
	var entry: Variant = attributes.get(id)
	return entry is Dictionary and bool(entry.get("panel_hidden", false))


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
