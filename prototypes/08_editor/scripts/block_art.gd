# 高さに合わせて「箱の物」（城壁・塔・階段・足場・橋）の絵をその場で作る。
# 定義の block に、上の面の色（top）・横の面の色（side）・模様（pattern：brick 石積み / planks 板 / steps 階段 / plain 無地）、
# 胸壁（crenel：城壁の上のでこぼこ）、脚（legs：足場の柱）を書く。ユーザーが自分の絵を使うときは、絵を持つ普通の物にすればよい。
# 戻り値：[絵, 足元の点]。足元の点は土台のひし形の中心
extends RefCounted

const HW := 16
const HH := 8
const PX := 2          # 高さ1単位の画面のピクセル

static var _cache := {}


static func make(def: Dictionary, h: int, dir: int) -> Array:
	var key := "%s|%d|%d" % [String(def.get("name", "")), h, dir]
	if _cache.has(key):
		return _cache[key]
	var b: Dictionary = def["block"]
	var top := Color(String(b.get("top", "#aaaaaa")))
	var side := Color(String(b.get("side", "#888888")))
	var pattern := String(b.get("pattern", "plain"))
	var crenel := bool(b.get("crenel", false))
	var legs := bool(b.get("legs", false))
	var zt := maxi(1, h) * PX                 # 上の面の高さ（ピクセル）
	var extra := 6 if crenel else 0
	var W := HW * 2 + 2
	var Hh := HH * 2 + zt + extra + 2
	var img := Image.create_empty(W, Hh, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ox := HW + 1
	var oy := zt + extra + 1
	# 地図の座標 (x, y, z) → 絵の中の位置
	var P := func(x: float, y: float, z: float) -> Vector2:
		return Vector2(ox + (x - y) * HW, oy + (x + y) * HH - z)
	var left := side.darkened(0.1)
	var right := side.darkened(0.32)
	if legs:
		# 足場：4本の柱と、上の板
		for c in [[0.12, 0.88], [0.88, 0.88], [0.88, 0.12]]:
			_box(img, P, c[0] - 0.06, c[1] - 0.06, c[0] + 0.06, c[1] + 0.06, 0, zt - 3, side.lightened(0.1), left, right, "plain")
		_box(img, P, 0, 0, 1, 1, zt - 4, zt, top, left, right, pattern)
	elif pattern == "steps":
		# 階段：dir は「上る向き」（0:+x 東 1:+y 南 2:-x 西 3:-y 北）。上る向きの側ほど高い4段。奥の段から順に描く
		var n := 4
		var boxes: Array = []
		for k in n:
			var a := float(k) / n
			var bb := float(k + 1) / n
			var z := zt * float(k + 1) / n
			match dir % 4:
				0: boxes.append([a, 0.0, bb, 1.0, z])
				1: boxes.append([0.0, a, 1.0, bb, z])
				2: boxes.append([1.0 - bb, 0.0, 1.0 - a, 1.0, z])
				3: boxes.append([0.0, 1.0 - bb, 1.0, 1.0 - a, z])
		boxes.sort_custom(func(p, q): return p[0] + p[1] < q[0] + q[1])
		for bx in boxes:
			_box(img, P, bx[0], bx[1], bx[2], bx[3], 0, bx[4], top, left, right, "plain")
	else:
		_box(img, P, 0, 0, 1, 1, 0, zt, top, left, right, pattern)
	if crenel:
		# 胸壁：上の面のふちに小さな出っ張り
		for t in [0.0, 0.5]:
			_box(img, P, 0.0 + t, 0.85, 0.25 + t, 1.0, zt, zt + 5, top.lightened(0.05), left, right, "plain")
			_box(img, P, 0.85, 0.0 + t, 1.0, 0.25 + t, zt, zt + 5, top.lightened(0.05), left, right, "plain")
		_box(img, P, 0.0, 0.0, 0.25, 0.15, zt, zt + 5, top.lightened(0.05), left, right, "plain")
		_box(img, P, 0.0, 0.5, 0.15, 0.75, zt, zt + 5, top.lightened(0.05), left, right, "plain")
	_outline(img)
	var foot: Vector2 = P.call(0.5, 0.5, 0.0)
	var out := [img, Vector2(foot.x, foot.y)]
	_cache[key] = out
	return out


static func _box(img: Image, P: Callable, x0: float, y0: float, x1: float, y1: float, z0: float, z1: float, top: Color, left: Color, right: Color, pattern: String) -> void:
	# 手前左の面（y = y1）・手前右の面（x = x1）・上の面
	var lf := [P.call(x0, y1, z0), P.call(x1, y1, z0), P.call(x1, y1, z1), P.call(x0, y1, z1)]
	var rf := [P.call(x1, y0, z0), P.call(x1, y1, z0), P.call(x1, y1, z1), P.call(x1, y0, z1)]
	var tf := [P.call(x0, y0, z1), P.call(x1, y0, z1), P.call(x1, y1, z1), P.call(x0, y1, z1)]
	_fill(img, lf, left, pattern, z1, true)
	_fill(img, rf, right, pattern, z1, false)
	_fill(img, tf, top, "top_" + pattern, z1, false)


static func _fill(img: Image, poly: Array, col: Color, pattern: String, ztop: float, is_left: bool) -> void:
	var pts := PackedVector2Array(poly)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	for y in range(floori(r.position.y), ceili(r.end.y) + 1):
		for x in range(floori(r.position.x), ceili(r.end.x) + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				continue
			var c := col
			# 模様（面の上の線）。上のふちからの深さで段を決める
			var top_y := pts[3].y + (x + 0.5 - pts[3].x) * (pts[2].y - pts[3].y) / maxf(0.001, pts[2].x - pts[3].x)
			var depth := (y + 0.5) - top_y
			match pattern:
				"brick":
					var row := int(depth) / 4
					if int(depth) % 4 == 0 or (x + row * 4) % 8 == 0:
						c = col.darkened(0.25)
					elif (x * 7 + y * 13) % 11 == 0:
						c = col.lightened(0.08)
				"planks":
					if x % 4 == 0:
						c = col.darkened(0.25)
				"top_brick":
					if (x / 4 + y / 2) % 2 == 0:
						c = col.lightened(0.06)
				"top_planks":
					if (x + 2 * y) % 6 == 0:
						c = col.darkened(0.22)
				"top_steps", "top_plain", "plain", "steps":
					if (x * 5 + y * 3) % 13 == 0:
						c = col.darkened(0.08)
			img.set_pixel(x, y, c)


static func _outline(img: Image) -> void:
	var src := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and src.get_pixel(n.x, n.y).a > 0.5:
					img.set_pixel(x, y, Color(0.12, 0.09, 0.07, 1))
					break


# ---------- 傷・燃える・壊れた の絵 ----------
# img（もとの絵）から状態ごとの絵を作る。壊れた絵は、燃える物なら焦げた残り、そうでなければ瓦礫の山
static func state_image(img: Image, foot: Vector2, state: String, def: Dictionary) -> Array:
	var key := "st|%s|%s|%d|%d" % [String(def.get("name", "")), state, img.get_width(), img.get_height()]
	if _cache.has(key):
		return _cache[key]
	var out: Image = img.duplicate()
	var w := out.get_width()
	var h := out.get_height()
	match state:
		"damaged", "burning":
			var dark := 0.12 if state == "damaged" else 0.35
			for y in h:
				for x in w:
					var c := out.get_pixel(x, y)
					if c.a <= 0.0:
						continue
					c = c.darkened(dark)
					# ひび（決まった模様の斜めの線）
					var hsh := (x * 73856093) ^ (y * 19349663)
					if (x + y * 2) % 11 == 0 and hsh % 5 < 2:
						c = c.darkened(0.5)
					if state == "burning" and hsh % 23 == 0:
						c = Color(0.1, 0.08, 0.06, c.a)
					out.set_pixel(x, y, c)
		"broken":
			var burnt := bool(def.get("burnable", false))
			out.fill(Color(0, 0, 0, 0))
			var cells: Array = def.get("cells", [[0, 0]])
			var cw := 1
			var ch := 1
			for c in cells:
				cw = maxi(cw, int(c[0]) + 1)
				ch = maxi(ch, int(c[1]) + 1)
			# 土台のひし形の中に、低い山を描く
			var top_px := 6 + 2 * (cw + ch)
			for y in h:
				for x in w:
					var dx := (x + 0.5 - foot.x) / (HW * (cw + ch) * 0.5)
					var dy := (y + 0.5 - foot.y) / (HH * (cw + ch) * 0.5)
					var d := absf(dx) + absf(dy + 0.0)
					var lift := (foot.y - y) / float(top_px)
					var inside := absf(dx) + absf((y + 0.5 - foot.y + top_px * (1.0 - absf(dx))) / (HH * (cw + ch) * 0.5)) < 1.0
					if not inside or d > 1.15:
						continue
					var hsh := (x * 73856093) ^ (y * 19349663)
					var c: Color
					if burnt:
						c = Color(0.16, 0.13, 0.11) if hsh % 7 else Color(0.85, 0.35, 0.1)
					else:
						c = Color(String(def.get("rubble_color", "#8c8780"))).darkened(float(hsh % 5) * 0.08)
					if lift > 0.6 and hsh % 3 == 0:
						continue
					out.set_pixel(x, y, c)
	var res := [out, foot]
	_cache[key] = res
	return res
