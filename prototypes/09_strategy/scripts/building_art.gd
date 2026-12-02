# 建物の絵をその場で作る（民家・商店・ビル・塔など）。物の定義の block に "building" を書く。
#   "block": {"building": {
#       "wall": 壁の色, "roof": 屋根の色, "roof_kind": "gable"（切妻）| "flat"（平ら）| "hip"（寄棟）,
#       "window": 窓の色, "trim": 縁取り・ドアの色, "floor_h": 1 階の高さ（高さの単位。1 単位＝2 ドット）,
#       "door": true, "awning": 日よけの色（無ければ付けない）, "chimney": true, "rooftop": true（屋上の機械）}}
#   足元の広さは定義の cells（横 W × 奥 D マス）。壁の高さは物の高さ h（置くときに変えられる）。階の数＝ h ÷ floor_h
#   光は左上から：屋根の上（奥向きの面）がいちばん明るく、手前左の壁が中くらい、手前右の壁がいちばん暗い。
# 戻り値：[絵, 足元の点]。足元の点は定義の anchor（無ければ足元の真ん中）
extends RefCounted

const HW := 16
const HH := 8
const PX := 2

static var _cache := {}


static func make(def: Dictionary, h: int) -> Array:
	var b: Dictionary = def["block"]["building"]
	var key := "bld|%s|%d|%s" % [String(def.get("name", "")), h, str(b)]
	if _cache.has(key):
		return _cache[key]
	var W := 1
	var D := 1
	for c in def.get("cells", [[0, 0]]):
		W = maxi(W, int(c[0]) + 1)
		D = maxi(D, int(c[1]) + 1)
	var wall := Color(String(b.get("wall", "#e4d8c0")))
	var roof := Color(String(b.get("roof", "#c4503c")))
	var glass := Color(String(b.get("window", "#4f6f9c")))
	var trim := Color(String(b.get("trim", "#7a5a3c")))
	var kind := String(b.get("roof_kind", "gable"))
	var fh := maxi(4, int(b.get("floor_h", 7)))
	var zt := maxi(fh, h) * PX                          # 壁の高さ（ドット）
	var floors := maxi(1, int(round(float(zt) / (fh * PX))))
	var rise := 0
	if kind == "gable" or kind == "hip":
		rise = int(min(W, D) * HH * 1.1)               # 屋根の高さ（ドット）
	var extra := rise + (8 if bool(b.get("chimney", false)) or bool(b.get("rooftop", false)) else 2)
	var w := (W + D) * HW + 4
	var hgt := (W + D) * HH + zt + extra + 4
	var img := Image.create_empty(w, hgt, false, Image.FORMAT_RGBA8)
	var ox := D * HW + 2
	var oy := zt + extra + 2
	var P := func(x: float, y: float, z: float) -> Vector2:
		return Vector2(ox + (x - y) * HW, oy + (x + y) * HH - z)
	var lwall := wall.darkened(0.08)
	var rwall := wall.darkened(0.3)
	# ---- 壁（手前左 y=D、手前右 x=W）と窓
	_face(img, [P.call(0, D, 0), P.call(W, D, 0), P.call(W, D, zt), P.call(0, D, zt)], func(sx: float, sy: float) -> Color:
		var x := (sx - ox) / HW + D
		var z := oy + (x + D) * HH - sy
		return _wall_pixel(x, z, W, floors, fh, zt, lwall, glass, trim, b, true))
	_face(img, [P.call(W, 0, 0), P.call(W, D, 0), P.call(W, D, zt), P.call(W, 0, zt)], func(sx: float, sy: float) -> Color:
		var y := W - (sx - ox) / HW
		var z := oy + (W + y) * HH - sy
		return _wall_pixel(y, z, D, floors, fh, zt, rwall, glass.darkened(0.15), trim.darkened(0.2), b, false))
	# 1 階と 2 階の間などに細い帯（各階の床）
	for f in range(1, floors):
		var zz := float(f * fh * PX)
		_line(img, P.call(0, D, zz), P.call(W, D, zz), lwall.darkened(0.12))
		_line(img, P.call(W, D, zz), P.call(W, 0, zz), rwall.darkened(0.12))
	# ---- 屋根
	var rtop := roof.lightened(0.08)
	var rfront := roof
	var rside := roof.darkened(0.28)
	var e := 0.12   # 軒の出
	match kind:
		"flat":
			_face(img, [P.call(0, 0, zt), P.call(W, 0, zt), P.call(W, D, zt), P.call(0, D, zt)], func(sx, sy): return rtop)
			# 屋上のふち（手すり壁）
			_face(img, [P.call(0, D - 0.08, zt), P.call(W, D - 0.08, zt), P.call(W, D, zt + 3), P.call(0, D, zt + 3)], func(sx, sy): return lwall.lightened(0.05))
			_face(img, [P.call(W - 0.08, 0, zt), P.call(W, 0, zt + 3), P.call(W, D, zt + 3), P.call(W - 0.08, D, zt)], func(sx, sy): return rwall)
			if bool(b.get("rooftop", false)):
				var cx := W * 0.35
				var cy := D * 0.35
				_box(img, P, cx, cy, cx + 0.45, cy + 0.35, zt, zt + 6, Color("#9aa0a6"), Color("#7d838a"), Color("#5f656c"))
		"hip", "gable":
			var along_x := W >= D
			if along_x:
				var my := D * 0.5
				var x0 := 0.0 if kind == "gable" else D * 0.5
				var x1 := float(W) if kind == "gable" else W - D * 0.5
				# 奥の面 → 煙突 → 右の妻（三角） → 手前の面。切妻は妻の側に軒を出さない
				var ex := 0.0 if kind == "gable" else e
				_face(img, [P.call(-ex, -ex, zt), P.call(W + ex, -ex, zt), P.call(x1, my, zt + rise), P.call(x0, my, zt + rise)], _tiles_fn(rtop, ox, oy, 0))
				if bool(b.get("chimney", false)):
					_box(img, P, W * 0.7, D * 0.22, W * 0.7 + 0.25, D * 0.22 + 0.25, zt, zt + rise * 0.8 + 6, wall.lightened(0.05), lwall.darkened(0.1), rwall.darkened(0.1))
				if kind == "gable":
					_face(img, [P.call(W, 0, zt), P.call(W, D, zt), P.call(W, my, zt + rise)], func(sx, sy): return rwall)
				else:
					_face(img, [P.call(W + e, -e, zt), P.call(W + e, D + e, zt), P.call(x1, my, zt + rise)], _tiles_fn(rside, ox, oy, 1))
				_face(img, [P.call(-ex, D + e, zt), P.call(W + ex, D + e, zt), P.call(x1, my, zt + rise), P.call(x0, my, zt + rise)], _tiles_fn(rfront, ox, oy, 0))
			else:
				var mx := W * 0.5
				var y0 := 0.0 if kind == "gable" else W * 0.5
				var y1 := float(D) if kind == "gable" else D - W * 0.5
				var ey := 0.0 if kind == "gable" else e
				_face(img, [P.call(-ey, -ey, zt), P.call(-ey, D + ey, zt), P.call(mx, y1, zt + rise), P.call(mx, y0, zt + rise)], _tiles_fn(rtop, ox, oy, 1))
				if kind == "gable":
					_face(img, [P.call(0, D, zt), P.call(W, D, zt), P.call(mx, D, zt + rise)], func(sx, sy): return lwall)
				else:
					_face(img, [P.call(-e, D + e, zt), P.call(W + e, D + e, zt), P.call(mx, y1, zt + rise)], _tiles_fn(rfront, ox, oy, 0))
				_face(img, [P.call(W + e, -ey, zt), P.call(W + e, D + ey, zt), P.call(mx, y1, zt + rise), P.call(mx, y0, zt + rise)], _tiles_fn(rside, ox, oy, 1))
	BlockArt._outline(img)
	var anchor: Array = def.get("anchor", [W * 0.5, D * 0.5])
	var foot: Vector2 = P.call(float(anchor[0]), float(anchor[1]), 0.0)
	var out := [img, foot]
	_cache[key] = out
	return out


const BlockArt := preload("res://scripts/block_art.gd")


# 壁の 1 点の色：窓・ドア・日よけ。along はマス単位の横の位置、z はドットの高さ
static func _wall_pixel(along: float, z: float, span: int, floors: int, fh: int, zt: int, wall: Color, glass: Color, trim: Color, b: Dictionary, front: bool) -> Color:
	var fpx := fh * PX
	var f := int(z / fpx)
	var zin := z - f * fpx
	var cell := int(floor(along))
	var u := along - cell
	# ドア（手前左の壁、1 階、真ん中のマス）
	if front and bool(b.get("door", true)) and f == 0 and cell == span / 2 and u > 0.38 and u < 0.62 and zin < fpx - 3:
		return trim if u > 0.42 else trim.darkened(0.3)
	# 日よけ（1 階の上）
	if front and b.has("awning") and f == 0 and zin >= fpx - 4 and zin < fpx - 1:
		var aw := Color(String(b.awning))
		return aw if int(along * 8) % 2 == 0 else Color("#ece6d8")
	# 窓：各マスに 2 つ、各階の中ほど
	if f < floors and zin > 2.5 and zin < fpx - 2.5 and ((u > 0.18 and u < 0.40) or (u > 0.60 and u < 0.82)):
		var edge_top := zin > fpx - 4
		return glass.lightened(0.25) if edge_top else glass
	return wall


static func _tiles_fn(c: Color, ox: float, oy: float, axis: int) -> Callable:
	# 屋根瓦の段（棟と平行な線）
	return func(sx: float, sy: float) -> Color:
		var row := int(sy) if axis == 0 else int(sy + (sx - ox) * 0.5)
		return c.darkened(0.12) if row % 3 == 0 else c


static func _face(img: Image, poly: Array, color_fn: Callable) -> void:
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
			img.set_pixel(x, y, color_fn.call(x + 0.5, y + 0.5))


static func _line(img: Image, a: Vector2, b: Vector2, c: Color) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(1, n))
		var x := int(p.x)
		var y := int(p.y)
		if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0:
			img.set_pixel(x, y, c)


static func _box(img: Image, P: Callable, x0: float, y0: float, x1: float, y1: float, z0: float, z1: float, top: Color, left: Color, right: Color) -> void:
	_face(img, [P.call(x0, y1, z0), P.call(x1, y1, z0), P.call(x1, y1, z1), P.call(x0, y1, z1)], func(sx, sy): return left)
	_face(img, [P.call(x1, y0, z0), P.call(x1, y1, z0), P.call(x1, y1, z1), P.call(x1, y0, z1)], func(sx, sy): return right)
	_face(img, [P.call(x0, y0, z1), P.call(x1, y0, z1), P.call(x1, y1, z1), P.call(x0, y1, z1)], func(sx, sy): return top)
