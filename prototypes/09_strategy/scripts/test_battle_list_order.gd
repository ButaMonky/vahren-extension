# テスト編成の候補一覧。検索と並べ替えは表示用の行だけに行う。
# 戦場の兵種辞書や、戦闘で技を選ぶ順番には触れない。
extends RefCounted

const Profile := preload("res://scripts/unit_profile.gd")
const STAT_START := 3


# 能力名を詳細パネルと揃える。先頭の ID 昇順が従来の並び。
static func labels() -> Array[String]:
	var out: Array[String] = ["ID（初期順）", "名前", "Lv"]
	for entry: Array in Profile.STAT_ROWS:
		out.append(entry[1])
	return out


# 値は一行ごとに一度だけ読む。詳細パネルと同じく作品の表示値を優先する。
static func _number(def: Dictionary, field: int) -> Variant:
	var profile: Dictionary = def.profile if def.get("profile") is Dictionary else {}
	var stats: Variant = profile.get("stats")
	var source: Dictionary = stats if stats is Dictionary and not stats.is_empty() else def
	if field == 2:
		var level: Variant = profile.get("level", def.get("level"))
		return int(level) if (level is float or level is int) and is_finite(level) else null
	for key: String in Profile.STAT_ROWS[field - STAT_START][0]:
		var value: Variant = source.get(key)
		if (value is float or value is int) and is_finite(value):
			return roundi(value)
	return null


# 欠けている数値は常に末尾。同じ値のときは昇順・降順とも ID 順で固定する。
static func _before(a: Dictionary, b: Dictionary, descending: bool) -> bool:
	if a.value == b.value:
		return a.id < b.id
	if a.value == null or b.value == null:
		return b.value == null
	return a.value > b.value if descending else a.value < b.value


# 名前と ID の部分一致。数値で並べたときはその値を名前の前に表示する。
static func rows(units: Dictionary, search: String, field: int, descending: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var needle := search.strip_edges().to_lower()
	var titles := labels()
	if field < 0 or field >= titles.size():
		field = 0
	for id: String in units:
		var def: Dictionary = units[id]
		var title := String(def.get("name", id))
		if not needle.is_empty() and needle not in title.to_lower() and needle not in id.to_lower():
			continue
		var value: Variant = id if field == 0 else title.to_lower()
		var prefix := ""
		if field >= 2:
			value = _number(def, field)
			prefix = "%s %s　" % [titles[field], str(value) if value != null else "—"]
		out.append({"id": id, "value": value, "text": "%s%s　（%s）" % [prefix, title, id]})
	out.sort_custom(_before.bind(descending))
	return out
