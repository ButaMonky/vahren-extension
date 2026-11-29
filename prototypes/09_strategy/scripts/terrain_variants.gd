# 上面・崖面の絵を、地図の種と座標から選ぶ。
# 抽選表は地形定義を読み直したときだけ作り、どの順で描いても同じ絵を返す。
extends RefCounted

const FACES := ["top","cliff"]
var _rules := {}


# 下書きや地図の地形を同じ方法で読み込み、正の重みを累積確率へ変換する。
func setup(definitions: Dictionary) -> void:
	_rules.clear()
	for id: String in definitions:
		var definition: Dictionary = definitions[id]
		for face: String in FACES:
			var entries = definition.get(face+"_variants")
			if not entries is Array or entries.is_empty(): continue
			var rule := _compile(entries)
			if rule.is_empty(): continue
			rule.avoid = bool(definition.get("variant_avoid_repeat",false))
			rule.salt = (id+"|"+face).hash()
			if not _rules.has(id): _rules[id] = {}
			_rules[id][face] = rule


# 同じ素材が複数行にある場合は、重みを足して一つの候補にする。
func _compile(entries: Array) -> Dictionary:
	var largest := 0.0
	for entry in entries:
		largest = maxf(largest,_weight(entry))
	if largest <= 0: return {}
	var weights := {}
	for entry in entries:
		var weight := _weight(entry)
		if weight <= 0: continue
		weights[entry.tile] = float(weights.get(entry.tile,0.0)) + weight/largest
	var ids := PackedStringArray()
	var cumulative := PackedFloat64Array()
	var total := 0.0
	for id: String in weights:
		total += float(weights[id])
		ids.append(id)
		cumulative.append(total)
	return {"ids":ids,"cumulative":cumulative,"total":total}


# 作者が書いた定義に空行や数値以外がある場合は、他の候補を引き続き使う。
static func _weight(entry: Variant) -> float:
	if not entry is Dictionary or not entry.get("tile") is String or entry.tile.is_empty(): return 0.0
	var value = entry.get("weight",1.0)
	if typeof(value) not in [TYPE_INT,TYPE_FLOAT]: return 0.0
	var weight := float(value)
	return weight if weight > 0 and is_finite(weight) else 0.0


# 地形に候補が一つもない地図は、従来の描画だけで済む。
func is_empty() -> bool:
	return _rules.is_empty()


# 重複と重み0を除いた候補数。通常の絵一枚だけなら、従来の配色表示を保つ。
func choice_count(id: String, face: String) -> int:
	if not _rules.has(id) or not _rules[id].has(face): return 0
	return _rules[id][face].ids.size()


# 種・座標・地形ごとの値を32ビットの範囲で混ぜ、0以上1未満の値にする。
static func _unit(cell: Vector2i, seed_value: int, salt: int) -> float:
	var value := (cell.x*73856093 ^ cell.y*19349663 ^ seed_value ^ (seed_value >> 32)*83492791 ^ salt) & 0xffffffff
	value = ((value ^ (value >> 16))*0x45d9f3b) & 0xffffffff
	value = ((value ^ (value >> 16))*0x45d9f3b) & 0xffffffff
	return float(value ^ (value >> 16))/4294967296.0


# 連続を抑える設定では、2×2内の隣を半周ずらした値で引く。
# 元の値は一様なので、大きな重みを持つ絵も指定の割合を保てる。
func choose(id: String, cell: Vector2i, face: String, seed_value: int, fallback := "") -> String:
	if not _rules.has(id) or not _rules[id].has(face): return fallback
	var rule: Dictionary = _rules[id][face]
	var ids: PackedStringArray = rule.ids
	if ids.size() == 1: return ids[0]
	var value: float
	if rule.avoid:
		var block := Vector2i(cell.x >> 1,cell.y >> 1)
		var phase := .5 * ((cell.x+cell.y) & 1)
		var jitter := .125 * _unit(cell,seed_value,int(rule.salt) ^ 0x36ad59b1)
		value = fposmod(_unit(block,seed_value,rule.salt) + phase + jitter, 1.0)
	else:
		value = _unit(cell,seed_value,rule.salt)
	var cumulative: PackedFloat64Array = rule.cumulative
	return ids[mini(ids.size()-1,cumulative.bsearch(value*float(rule.total),false))]


# 保存時と編集時の固定指定を同じ形で扱う。座標外や不完全な行は読み飛ばす。
static func decode_pins(raw: Variant, count: int, aliases: Dictionary) -> Dictionary:
	var pins := {}
	if not raw is Array: return pins
	for row in raw:
		if not row is Array or row.size()!=2 or typeof(row[0]) not in [TYPE_FLOAT,TYPE_INT] or not row[1] is Dictionary: continue
		var i := int(row[0])
		if i!=row[0] or i<0 or i>=count: continue
		var facets := {}
		for face: String in FACES:
			var pin = row[1].get(face)
			if not pin is Dictionary or not pin.get("terrain") is String or not pin.get("tile") is String: continue
			if pin.terrain.is_empty() or pin.tile.is_empty(): continue
			facets[face] = {"terrain":aliases.get(pin.terrain,pin.terrain), "tile":pin.tile}
		if not facets.is_empty(): pins[i] = facets
	return pins


# 地形IDの変更では固定の対象だけを読み替え、素材IDはそのまま残す。
static func rename_pin_terrain(facets: Dictionary, old_id: String, new_id: String) -> int:
	var count := 0
	for face: String in FACES:
		var pin = facets.get(face)
		if pin is Dictionary and pin.get("terrain")==old_id:
			pin.terrain = new_id
			count += 1
	return count
