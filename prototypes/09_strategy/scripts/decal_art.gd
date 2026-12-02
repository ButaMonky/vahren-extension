# 地面に描く物（デカール）：道路・横断歩道・「止まれ」の文字・石畳など、地面の表面に貼る絵。
#   地形の模様に混ぜて描くので、斜面に沿って傾き、ユニットや物より下、雪（かぶせる地形）の下になる。
#   絵は「真上から見た正方形」で作る：1 マス＝ TOP×TOP ドット（TOP=16。地形のひし形 32×16 と同じ細かさ）。
#   物の定義に "decal": true を書く。絵は次のどちらか：
#     "image": 真上から見た PNG（足元のマス cells の広さ × 16 ドット）
#     "paint": その場で作る模様 {"kind": "road" | "plaza" | "crosswalk" | "line", 色など}
#   向き dir（0〜3）で 90 度ずつ回す。つながる物（connect）は、つながり方 link で絵を変える（道路の角・T字・十字）
extends RefCounted

const TOP := 16

static var _cache := {}


static func clear_cache() -> void:
	_cache.clear()


# 物全体の、真上から見た絵（足元の広さ × TOP）。向きで回し、つながり方で模様を変える
static func top_image(def: Dictionary, link := 0, dir := 0) -> Image:
	var key := "%s|%d|%d|%s" % [String(def.get("name", "")), link, dir, str(def.get("paint", def.get("image", "")))]
	if _cache.has(key):
		return _cache[key]
	var size := footprint(def)
	var img: Image
	if def.has("paint"):
		img = _paint(def["paint"], size, link)
	elif def.has("_img"):
		img = (def["_img"] as Image).duplicate()
	elif def.has("image"):
		img = preload("res://scripts/tileset.gd").load_png(String(def["image"]))
	if img == null:
		img = Image.create_empty(size.x * TOP, size.y * TOP, false, Image.FORMAT_RGBA8)
	img = img.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_size() != size * TOP:
		img.resize(size.x * TOP, size.y * TOP, Image.INTERPOLATE_NEAREST)
	for k in posmod(dir, 4):
		img.rotate_90(CLOCKWISE)
	_cache[key] = img
	return img


# 足元の広さ（マス）。cells の外接四角
static func footprint(def: Dictionary) -> Vector2i:
	var w := 1
	var h := 1
	for c in def.get("cells", [[0, 0]]):
		w = maxi(w, int(c[0]) + 1)
		h = maxi(h, int(c[1]) + 1)
	return Vector2i(w, h)


# 斜めの画面用の下見の絵：[絵, 足元]。足元は置いたマス（左上のマス）の中心
static func preview(def: Dictionary, link := 0, dir := 0, hw := 16, hh := 8) -> Array:
	var key := "pv|%s|%d|%d|%s" % [String(def.get("name", "")), link, dir, str(def.get("paint", def.get("image", "")))]
	if _cache.has(key):
		return _cache[key]
	var top := top_image(def, link, dir)
	var cw := top.get_width() / TOP
	var ch := top.get_height() / TOP
	var w := (cw + ch) * hw
	var h := (cw + ch) * hh
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var ox := ch * hw   # 地図の (0,0) の角が絵のどこか
	for y in h:
		for x in w:
			# 画面の点 → 地図の (u, v)（マス単位）
			var a := (x + 0.5 - ox) / float(hw)
			var b := (y + 0.5) / float(hh)
			var u := (a + b) * 0.5
			var v := (b - a) * 0.5
			if u < 0.0 or v < 0.0 or u >= cw or v >= ch:
				continue
			var c := top.get_pixel(clampi(int(u * TOP), 0, top.get_width() - 1), clampi(int(v * TOP), 0, top.get_height() - 1))
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	var foot := Vector2(ox, hh)   # (0.5, 0.5) の点
	var out := [img, foot]
	_cache[key] = out
	return out


# ---------- その場で作る模様 ----------
static func _paint(p: Dictionary, size: Vector2i, link: int) -> Image:
	match String(p.get("kind", "road")):
		"road": return _road(p, link)
		"plaza": return _plaza(p, size)
		"crosswalk": return _crosswalk(p, size)
		"line": return _line(p, size)
	return Image.create_empty(size.x * TOP, size.y * TOP, false, Image.FORMAT_RGBA8)


static func _col(p: Dictionary, k: String, d: String) -> Color:
	return Color(String(p.get(k, d)))


# 道路：アスファルト、仲間（道路）のいない辺に縁石と歩道、まっすぐな所に中央の点線。
#   link：1 東(+x) 2 南(+y) 4 西(-x) 8 北(-y)。真上の絵では +x が右、+y が下
static func _road(p: Dictionary, link: int) -> Image:
	var img := Image.create_empty(TOP, TOP, false, Image.FORMAT_RGBA8)
	var base := _col(p, "base", "#5a5d63")
	var dark := base.darkened(0.06)
	var walk := _col(p, "sidewalk", "#b9b3a6")
	var curb := _col(p, "curb", "#8a8478")
	var line := _col(p, "line", "#f0e6c8")
	var sw := int(p.get("sidewalk_width", 3))
	for y in TOP:
		for x in TOP:
			var c := base
			# アスファルトのまだら（2×2 のまとまりを、目立たない間隔で）
			var hsh := ((x / 2) * 73 + (y / 2) * 151 + (x / 2) * (y / 2) * 11) % 23
			if hsh < 3:
				c = dark
			img.set_pixel(x, y, c)
	# 縁石と歩道：つながっていない辺
	var sides := [[1, "e"], [2, "s"], [4, "w"], [8, "n"]]
	for s in sides:
		if link & int(s[0]):
			continue
		for i in TOP:
			for d in sw + 1:
				var col := walk if d < sw else curb
				match String(s[1]):
					"e": img.set_pixel(TOP - 1 - d, i, col)
					"w": img.set_pixel(d, i, col)
					"s": img.set_pixel(i, TOP - 1 - d, col)
					"n": img.set_pixel(i, d, col)
	# 角の内側（両隣はつながるが、斜めの角に歩道が要るか）は省く。中央の点線：まっすぐ（東西か南北だけ）
	if link == 5 or link == 1 or link == 4:
		for x in TOP:
			if (x / 3) % 2 == 0:
				img.set_pixel(x, TOP / 2 - 1, line)
	elif link == 10 or link == 2 or link == 8:
		for y in TOP:
			if (y / 3) % 2 == 0:
				img.set_pixel(TOP / 2 - 1, y, line)
	return img


# 石畳（広場）：レンガの目地
static func _plaza(p: Dictionary, size: Vector2i) -> Image:
	var img := Image.create_empty(size.x * TOP, size.y * TOP, false, Image.FORMAT_RGBA8)
	var a := _col(p, "base", "#c9bfa8")
	var b := a.darkened(0.08)
	var joint := a.darkened(0.25)
	for y in img.get_height():
		for x in img.get_width():
			var row := y / 4
			var c := a if ((x + row * 3) / 6 + row) % 2 == 0 else b
			if y % 4 == 3 or (x + row * 3) % 6 == 5:
				c = joint
			img.set_pixel(x, y, c)
	return img


# 横断歩道：白い帯（帯は +y の向きに並ぶ。向き dir で回す）
static func _crosswalk(p: Dictionary, size: Vector2i) -> Image:
	var img := Image.create_empty(size.x * TOP, size.y * TOP, false, Image.FORMAT_RGBA8)
	var white := _col(p, "color", "#ece8dc")
	for y in img.get_height():
		if (y / 3) % 2 == 1:
			continue
		for x in range(2, img.get_width() - 2):
			img.set_pixel(x, y, white)
	return img


# 停止線などの線
static func _line(p: Dictionary, size: Vector2i) -> Image:
	var img := Image.create_empty(size.x * TOP, size.y * TOP, false, Image.FORMAT_RGBA8)
	var c := _col(p, "color", "#ece8dc")
	var t := int(p.get("width", 2))
	for y in range(img.get_height() - t, img.get_height()):
		for x in img.get_width():
			img.set_pixel(x, y, c)
	return img
