extends RefCounted
# 物を置ける場所の決まり（物の定義の place_on・max_slope）。エディターで置くときと、地図の検査で使う。
#   place_on：  "land"（水の上には置けない）／"water"（水の上だけ）／無いか "any"（どこでも）
#   max_slope： 占めるマスの地面の高さの差がこれより大きいと置けない（無ければ調べない）
# 水かどうか：地形の定義に water があればそれ、無ければ印（tags）の「水」か、分類「川・湖・水路」。

const PLACES := ["any", "land", "water"]


static func is_water(td: Dictionary) -> bool:
	if td.has("water"): return bool(td["water"])
	if (td.get("tags", []) as Array).has("水"): return true
	return String(td.get("category", "")) == "川・湖・水路"


# 定義に置き場所の決まりがあるか（無い物は調べない。軽くするため）
static func has_rules(def: Dictionary) -> bool:
	return String(def.get("place_on", "any")) != "any" or def.has("max_slope")


# 置けないときの理由。置けるなら空
static func reason(map, def: Dictionary, cells: Array) -> String:
	if not has_rules(def): return ""
	var place := String(def.get("place_on", "any"))
	var lo := 1 << 30
	var hi := -(1 << 30)
	for c: Vector2i in cells:
		if not map.in_bounds(c): continue
		if place != "any":
			var wet := is_water(map.terrain_def(c))
			if place == "land" and wet: return "水の上には置けない物"
			if place == "water" and not wet: return "水の上にしか置けない物"
		var h: int = map.h_at(c)
		lo = mini(lo, h)
		hi = maxi(hi, h)
	if def.has("max_slope") and lo <= hi and hi - lo > int(def["max_slope"]):
		return "地面の傾きが大きすぎる（%d まで）" % int(def["max_slope"])
	return ""
