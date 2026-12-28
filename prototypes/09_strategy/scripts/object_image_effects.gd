# 物の絵にかける「重ねがけのエフェクト」（定義の image_effects）。上から順に、絵を読み込むときに一度だけかける。
#   戦闘は地図の物をまとめて一度に描く（SpriteBatcher）ので、物ごとのシェーダーは使わず、絵そのものを作り直す。
#   そのため戦闘の重さは変わらない。動くエフェクト（点滅・揺れ）はここでは扱わない。
#   形はイベントの画面のフィルタ効果（cutscene_filter_fields.gd の名前・項目・範囲・初期値）と同じ：
#     "image_effects": [{"filter_name": "色調補正", "enabled": true, "properties": {"filter_00_01": 110, ...}, "filter_options": {...}}]
#   扱う種類は SUPPORTED。動きや合成先が要る種類（マスク・シーンチェンジなど）は物には使わない。
#   ぼかし・発光・縁取り・ドロップシャドウは絵の外へ広がるので、絵を広げて足元の点をその分ずらす（offset）。
extends RefCounted

const Fields := preload("res://scripts/strategy/cutscene_filter_fields.gd")

const SUPPORTED := ["色調補正", "単色化", "反転", "ぼかし", "発光", "モザイク", "縁取り", "ドロップシャドウ"]
const MAX_PAD := 64            # 広げる余白の上限（px。大きな影・ぼかしで絵が重くなりすぎないように）
const MAX_PIXELS := 1024 * 1024   # これより大きな絵にはかけない（読み込みを遅くしない）

static var _cache := {}        # 絵とエフェクトの組 → [Image, offset]


# 定義の image_effects を、使える種類だけ、初期値を埋めた形で返す
static func effects_of(def: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = def.get("image_effects")
	if not raw is Array: return out
	for v in raw:
		if not v is Dictionary: continue
		var name := String(v.get("filter_name", ""))
		if not name in SUPPORTED: continue
		var e := {"filter_name": name, "enabled": bool(v.get("enabled", true)), "properties": defaults(name), "filter_options": (Fields.OPTIONS.get(name, {}) as Dictionary).duplicate()}
		var props: Variant = v.get("properties")
		if props is Dictionary:
			for key: String in e.properties:
				var val: Variant = props.get(key)
				if (val is int or val is float) and is_finite(float(val)):
					var spec: Array = Fields.NUMBERS[key]
					e.properties[key] = clampf(float(val), float(spec[1]), float(spec[2]))
		var opts: Variant = v.get("filter_options")
		if opts is Dictionary:
			for key: String in e.filter_options:
				if opts.has(key) and typeof(opts[key]) == typeof(e.filter_options[key]): e.filter_options[key] = opts[key]
		out.append(e)
	return out


# 種類の初期値（イベントの画面と同じ）
static func defaults(name: String) -> Dictionary:
	var out := {}
	for key: String in Fields.ROWS.get(name, []):
		if Fields.NUMBERS.has(key): out[key] = float(Fields.NUMBERS[key][4])
	return out


# 新しく足すエフェクト（初期値）
static func make(name: String) -> Dictionary:
	return {"filter_name": name, "enabled": true, "properties": defaults(name), "filter_options": (Fields.OPTIONS.get(name, {}) as Dictionary).duplicate()}


# 項目の名前・下限・上限・刻み（欄に出す数の項目だけ）
static func number_fields(name: String) -> Array:
	var out: Array = []
	for key: String in Fields.ROWS.get(name, []):
		if Fields.NUMBERS.has(key): out.append([key] + (Fields.NUMBERS[key] as Array))
	return out


static func has_effects(def: Dictionary) -> bool:
	return effects_of(def).any(func(e: Dictionary) -> bool: return e.enabled)


# 定義の絵（_img）と、状態・見た目・向きの絵にエフェクトをかけ、足元の点を広げた分だけずらす。
# 読み込みの写し（Library.prepare_def の後）に使う。台帳のファイルは変えない。
static func apply_def(def: Dictionary, loader := Callable()) -> void:
	var list := effects_of(def)
	if not list.any(func(e: Dictionary) -> bool: return e.enabled): return
	if not def.has("_img") and def.has("image") and not def.has("block") and not bool(def.get("decal", false)):
		var path := String(def.image)
		if FileAccess.file_exists(path):
			var loaded: Image = loader.call(path) if loader.is_valid() else Image.load_from_file(path)
			if loaded != null and not loaded.is_empty(): def["_img"] = loaded
	if def.get("_img") is Image:
		var r := apply(def._img, list)
		def["_img"] = r[0]
		def["foot"] = _shift(def.get("foot", [0, 0]), r[1])
	for field in ["states", "dirs", "looks"]:
		var group: Variant = def.get(field)
		if not group is Dictionary: continue
		for k in group:
			var e: Variant = group[k]
			if not e is Dictionary: continue
			_apply_entry(e, def, list)
			if field == "looks" and (e as Dictionary).get("broken") is Dictionary: _apply_entry(e.broken, def, list)


static func _apply_entry(e: Dictionary, def: Dictionary, list: Array) -> void:
	if not e.get("_img") is Image: return
	var r := apply(e._img, list)
	e["_img"] = r[0]
	e["foot"] = _shift(e.get("foot", def.get("foot", [0, 0])), r[1])


static func _shift(foot: Variant, offset: Vector2i) -> Array:
	var f: Array = foot if foot is Array and (foot as Array).size() >= 2 else [0, 0]
	return [float(f[0]) + offset.x, float(f[1]) + offset.y]


# 絵にエフェクトを上から順にかける。戻り値 [新しい絵, 左上へ広げた量（足元の点に足す）]
static func apply(src: Image, list: Array) -> Array:
	if src == null or src.is_empty() or src.get_width() * src.get_height() > MAX_PIXELS: return [src, Vector2i.ZERO]
	var key := "%d|%d|%d|%s" % [hash(src.get_data()), src.get_width(), src.get_height(), str(list)]
	if _cache.has(key): return _cache[key]
	var img: Image = src.duplicate()
	if img.get_format() != Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
	var offset := Vector2i.ZERO
	for e: Dictionary in list:
		if not bool(e.get("enabled", true)): continue
		var p: Dictionary = e.properties
		var o: Dictionary = e.get("filter_options", {})
		match String(e.filter_name):
			"色調補正": _color_correct(img, p)
			"単色化": _monochrome(img, p, o)
			"反転": _invert(img, o)
			"モザイク": _mosaic(img, maxi(1, int(p.get("filter_31_01", 12.0))))
			"ぼかし":
				var r := mini(MAX_PAD, int(p.get("filter_11_01", 5.0)))
				var grown := _grow(img, Rect2i(-r, -r, img.get_width() + r * 2, img.get_height() + r * 2))
				img = grown
				offset += Vector2i(r, r)
				var aspect := float(p.get("filter_11_02", 0.0)) / 100.0
				_blur(img, maxi(0, int(round(r * (1.0 - maxf(0.0, aspect))))), maxi(0, int(round(r * (1.0 + minf(0.0, aspect))))))
			"発光":
				var r := mini(MAX_PAD, int(float(p.get("filter_17_02", 250.0)) / 10.0))
				img = _grow(img, Rect2i(-r, -r, img.get_width() + r * 2, img.get_height() + r * 2))
				offset += Vector2i(r, r)
				_glow(img, r, float(p.get("filter_17_01", 100.0)) / 100.0, float(p.get("filter_17_03", 80.0)) / 200.0, String(o.get("光色", "")))
			"縁取り":
				var size := mini(MAX_PAD, int(p.get("effect_23_01", 5.0)))
				var soft := mini(MAX_PAD - size, int(p.get("effect_23_02", 5.0)) / 10)
				var pad := size + soft
				img = _grow(img, Rect2i(-pad, -pad, img.get_width() + pad * 2, img.get_height() + pad * 2))
				offset += Vector2i(pad, pad)
				_border(img, size, soft, _color(String(o.get("縁色", "ffffff")), Color.WHITE))
			"ドロップシャドウ":
				var dx := clampi(int(p.get("effect_25_01", -40.0)), -MAX_PAD, MAX_PAD)
				var dy := clampi(int(p.get("effect_25_02", 24.0)), -MAX_PAD, MAX_PAD)
				var soft := mini(MAX_PAD, int(p.get("effect_25_04", 10.0)) / 2)
				var left := maxi(0, -dx) + soft
				var top := maxi(0, -dy) + soft
				var rect := Rect2i(-left, -top, img.get_width() + left + maxi(0, dx) + soft, img.get_height() + top + maxi(0, dy) + soft)
				img = _grow(img, rect)
				offset += Vector2i(left, top)
				_shadow(img, dx, dy, soft, float(p.get("effect_25_03", 40.0)) / 100.0, _color(String(o.get("影色", "000000")), Color.BLACK))
	var out := [img, offset]
	if _cache.size() > 512: _cache.clear()
	_cache[key] = out
	return out


static func _color(text: String, fallback: Color) -> Color:
	if text == "": return fallback
	return Color.from_string(text if text.begins_with("#") else "#" + text, fallback)


# 絵を広げる（rect は元の絵に対する新しい四角。外は透明）
static func _grow(img: Image, rect: Rect2i) -> Image:
	if rect.position == Vector2i.ZERO and rect.size == img.get_size(): return img
	var out := Image.create_empty(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), -rect.position)
	return out


# 明るさ・コントラスト（100 で変えない）、ガンマ（0 で変えない）、色相（度）、輝度・彩度（100 で変えない）
static func _color_correct(img: Image, p: Dictionary) -> void:
	var bright := float(p.get("filter_00_01", 100.0)) / 100.0
	var contrast := float(p.get("filter_00_02", 100.0)) / 100.0
	var gamma := float(p.get("filter_00_03", 0.0))
	var hue := float(p.get("filter_00_04", 0.0)) / 360.0
	var luma := float(p.get("filter_00_05", 100.0)) / 100.0
	var sat := float(p.get("filter_00_06", 100.0)) / 100.0
	var g := pow(2.0, -gamma / 100.0)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0: continue
			var rgb := Vector3(c.r, c.g, c.b) * bright
			rgb = (rgb - Vector3(0.5, 0.5, 0.5)) * contrast + Vector3(0.5, 0.5, 0.5)
			rgb = rgb.clamp(Vector3.ZERO, Vector3.ONE)
			if g != 1.0: rgb = Vector3(pow(rgb.x, g), pow(rgb.y, g), pow(rgb.z, g))
			var n := Color(rgb.x, rgb.y, rgb.z, c.a)
			if hue != 0.0 or sat != 1.0 or luma != 1.0:
				n = Color.from_hsv(fposmod(n.h + hue, 1.0), clampf(n.s * sat, 0.0, 1.0), clampf(n.v * luma, 0.0, 1.0), c.a)
			img.set_pixel(x, y, n)


static func _monochrome(img: Image, p: Dictionary, o: Dictionary) -> void:
	var k := clampf(float(p.get("filter_03_01", 100.0)) / 100.0, 0.0, 1.0)
	var tone := _color(String(o.get("色", "ffffff")), Color.WHITE)
	var keep := bool(o.get("輝度を保持する", true))
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0: continue
			var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var m := Color(tone.r * l, tone.g * l, tone.b * l) if keep else tone
			img.set_pixel(x, y, Color(lerpf(c.r, m.r, k), lerpf(c.g, m.g, k), lerpf(c.b, m.b, k), c.a))


# 反転：輝度反転・色相反転・透明度反転（上下・左右の反転は足元の点と占めるマスがずれるので、物には使わない）
static func _invert(img: Image, o: Dictionary) -> void:
	var luma := bool(o.get("輝度反転", false))
	var hue := bool(o.get("色相反転", false))
	var alpha := bool(o.get("透明度反転", false))
	if not (luma or hue or alpha): return
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0 and not alpha: continue
			if luma: c = Color(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, c.a)
			if hue: c = Color.from_hsv(fposmod(c.h + 0.5, 1.0), c.s, c.v, c.a)
			if alpha: c.a = 1.0 - c.a
			img.set_pixel(x, y, c)


static func _mosaic(img: Image, size: int) -> void:
	if size <= 1: return
	var w := img.get_width()
	var h := img.get_height()
	for by in range(0, h, size):
		for bx in range(0, w, size):
			var sum := Color(0, 0, 0, 0)
			var n := 0
			var weight := 0.0
			for y in range(by, mini(by + size, h)):
				for x in range(bx, mini(bx + size, w)):
					var c := img.get_pixel(x, y)
					sum += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
					weight += c.a
					n += 1
			var avg := Color(sum.r / weight, sum.g / weight, sum.b / weight, sum.a / n) if weight > 0.0 else Color(0, 0, 0, 0)
			for y in range(by, mini(by + size, h)):
				for x in range(bx, mini(bx + size, w)):
					img.set_pixel(x, y, avg)


# 箱型のぼかし（横・縦の順。半径 rx・ry px）。色は透明度で重みを付ける
static func _blur(img: Image, rx: int, ry: int) -> void:
	if rx > 0: _blur_pass(img, rx, true)
	if ry > 0: _blur_pass(img, ry, false)


static func _blur_pass(img: Image, r: int, horizontal: bool) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var lines := h if horizontal else w
	var length := w if horizontal else h
	var span := float(r * 2 + 1)
	for line in lines:
		var row: Array[Color] = []
		row.resize(length)
		for i in length:
			var c := img.get_pixel(i, line) if horizontal else img.get_pixel(line, i)
			row[i] = Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
		var sum := Color(0, 0, 0, 0)
		for i in range(-r, r + 1):
			if i >= 0 and i < length: sum += row[i]
		for i in length:
			var a := sum.a / span
			var c := Color(sum.r / sum.a, sum.g / sum.a, sum.b / sum.a, a) if sum.a > 0.0 else Color(0, 0, 0, 0)
			if horizontal: img.set_pixel(i, line, c)
			else: img.set_pixel(line, i, c)
			var drop := i - r
			var add := i + r + 1
			if drop >= 0: sum -= row[drop]
			if add < length: sum += row[add]


# 発光：しきい値より明るい所を広げ、足し算で重ねる
static func _glow(img: Image, r: int, strength: float, threshold: float, tint_text: String) -> void:
	var light := Image.create_empty(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	var tint := _color(tint_text, Color(0, 0, 0, 0))
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			if c.a <= 0.0 or l < threshold: continue
			var base := tint if tint.a > 0.0 else c
			light.set_pixel(x, y, Color(base.r, base.g, base.b, c.a))
	_blur(light, r, r)
	for y in img.get_height():
		for x in img.get_width():
			var g := light.get_pixel(x, y)
			if g.a <= 0.0: continue
			var c := img.get_pixel(x, y)
			var k := g.a * strength
			var rgb := Color(minf(1.0, c.r * c.a + g.r * k), minf(1.0, c.g * c.a + g.g * k), minf(1.0, c.b * c.a + g.b * k))
			var a := minf(1.0, c.a + k)
			img.set_pixel(x, y, Color(rgb.r / a, rgb.g / a, rgb.b / a, a) if a > 0.0 else Color(0, 0, 0, 0))


# 透明度の形を太らせた影絵（d px。横と縦に分けて最大を取る＝四角に太らせる。軽さを優先）。後ろに敷く縁取りに使う
static func _silhouette(img: Image, d: int, color: Color) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var a := PackedFloat32Array()
	a.resize(w * h)
	for y in h:
		for x in w: a[y * w + x] = img.get_pixel(x, y).a
	if d > 0:
		var t := PackedFloat32Array()
		t.resize(w * h)
		for y in h:
			for x in w:
				var m := 0.0
				for k in range(maxi(0, x - d), mini(w, x + d + 1)): m = maxf(m, a[y * w + k])
				t[y * w + x] = m
		for y in h:
			for x in w:
				var m := 0.0
				for k in range(maxi(0, y - d), mini(h, y + d + 1)): m = maxf(m, t[k * w + x])
				a[y * w + x] = m
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if a[y * w + x] > 0.0: out.set_pixel(x, y, Color(color.r, color.g, color.b, a[y * w + x]))
	return out


static func _under(img: Image, back: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var b := back.get_pixel(x, y)
			if b.a <= 0.0: continue
			var c := img.get_pixel(x, y)
			var a := c.a + b.a * (1.0 - c.a)
			if a <= 0.0: continue
			img.set_pixel(x, y, Color((c.r * c.a + b.r * b.a * (1.0 - c.a)) / a, (c.g * c.a + b.g * b.a * (1.0 - c.a)) / a, (c.b * c.a + b.b * b.a * (1.0 - c.a)) / a, a))


static func _border(img: Image, size: int, soft: int, color: Color) -> void:
	var back := _silhouette(img, size, color)
	if soft > 0: _blur(back, soft, soft)
	_under(img, back)


static func _shadow(img: Image, dx: int, dy: int, soft: int, density: float, color: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var back := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var a := img.get_pixel(x, y).a
			if a <= 0.0: continue
			var px := x + dx
			var py := y + dy
			if px < 0 or py < 0 or px >= w or py >= h: continue
			back.set_pixel(px, py, Color(color.r, color.g, color.b, a * density))
	if soft > 0: _blur(back, soft, soft)
	_under(img, back)
