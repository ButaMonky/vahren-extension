# 地形タイルの 16 枚形式（ひし形・デュアルグリッド）を調べる・見本を描く・模様から作る。
#   並べ方：番号 = 地図の左上×1 + 右上×2 + 左下×4 + 右下×8 を、左上から横に 0,1,2,3 / 4,5,6,7 …（4×4 枚）
#   1 枚はマスの「角」を中心に描き、番号のビットが立っている角のマスがその地形になる。
#   画面も Godot のノードも使わない（試験で画面なしに確かめられる）。
extends RefCounted


# ひし形の中の点か（タイルの中心＝マスの角からの地図の向きの座標 a, b が -0.5〜0.5）
static func cell_coords(px: int, py: int, tw: int = 32, th: int = 16) -> Vector2:
	var sx := (px + 0.5 - tw / 2.0) / (tw / 2.0)
	var sy := (py + 0.5 - th / 2.0) / (th / 2.0)
	return Vector2((sx + sy) / 2.0, (sy - sx) / 2.0)


static func inside(px: int, py: int, tw: int = 32, th: int = 16) -> bool:
	var ab := cell_coords(px, py, tw, th)
	return absf(ab.x) <= 0.5 and absf(ab.y) <= 0.5


# 16 枚に切り分ける（番号の順）
static func split(sheet: Image, tw: int = 32, th: int = 16) -> Array[Image]:
	var out: Array[Image] = []
	for bits in 16:
		out.append(sheet.get_region(Rect2i((bits % 4) * tw, (bits / 4) * th, tw, th)))
	return out


# 間違いの一覧（空なら問題なし）。大きさが違うときはそれだけを返す
static func check(sheet: Image, tw: int = 32, th: int = 16) -> Array[String]:
	var out: Array[String] = []
	if sheet == null or sheet.is_empty():
		out.append("画像が読めません")
		return out
	if sheet.get_width() != tw * 4 or sheet.get_height() != th * 4:
		out.append("大きさが違います（%d×%d のはず。この画像は %d×%d）" % [tw * 4, th * 4, sheet.get_width(), sheet.get_height()])
		return out
	var img := sheet.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var outside := 0
	var holes := 0
	var empty: Array[int] = []
	for bits in 16:
		var ox := (bits % 4) * tw
		var oy := (bits / 4) * th
		var filled := 0
		for py in th:
			for px in tw:
				var a := img.get_pixel(ox + px, oy + py).a
				if not inside(px, py, tw, th):
					if a > 0.05:
						outside += 1
				else:
					if a > 0.05:
						filled += 1
					elif bits == 15:
						holes += 1
		if bits == 0 and filled > 0:
			out.append("0 番（どの角も無い）は空のはずですが、%d 点に色があります" % filled)
		elif bits != 0 and filled == 0:
			empty.append(bits)
	if outside > 0:
		out.append("ひし形の外に色があります（%d 点）。外は透明にしてください" % outside)
	if holes > 0:
		out.append("15 番（全部の角）に透明な穴があります（%d 点）" % holes)
	if not empty.is_empty():
		out.append("空の番号があります：%s" % ", ".join(PackedStringArray(empty.map(func(b): return str(b)))))
	return out


# 角 (cx, cy) の番号。cells(x, y) はそのマスがこの地形なら true（地図の外は false）
static func corner_bits(cells: Callable, cx: int, cy: int) -> int:
	var b := 0
	if cells.call(cx - 1, cy - 1): b |= 1
	if cells.call(cx, cy - 1): b |= 2
	if cells.call(cx - 1, cy): b |= 4
	if cells.call(cx, cy): b |= 8
	return b


# 見本：n×n マスの平らな地図に、下の地形（under の 15 番）を敷き、その上に新しい地形を丸く置いて境目を描く。
#   under が空なら下は敷かない。返す絵の大きさは (n+1)*tw × (n+1)*th
static func preview(sheet: Image, under: Image = null, n: int = 6, tw: int = 32, th: int = 16) -> Image:
	var tiles := split(sheet, tw, th)
	var under_full: Image = null
	if under != null and not under.is_empty():
		under_full = split(under, tw, th)[15]
	var out := Image.create_empty((n + 1) * tw, (n + 1) * th, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var c := (n - 1) / 2.0
	var on := func(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= n or y >= n:
			return false
		return Vector2(x - c, y - c).length() <= n * 0.3
	var full := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < n and y < n
	# 角は (0..n, 0..n)。画面の位置 = ((cx - cy) * tw/2, (cx + cy) * th/2) を、左端が 0 になるようにずらす
	for layer in 2:
		for cy in n + 1:
			for cx in n + 1:
				var img: Image
				if layer == 0:
					if under_full == null:
						continue
					if corner_bits(full, cx, cy) == 0:
						continue
					img = under_full
					# 下の地形は地図の中だけ（端の角は欠ける）
					var b := corner_bits(full, cx, cy)
					if b != 15:
						img = _masked(under_full, b, tw, th)
				else:
					var b := corner_bits(on, cx, cy)
					if b == 0:
						continue
					img = tiles[b]
				var sx := (cx - cy) * tw / 2 + n * tw / 2
				var sy := (cx + cy) * th / 2
				out.blend_rect(img, Rect2i(0, 0, tw, th), Vector2i(sx, sy))
	return out


# 15 番の絵から、番号 bits の角だけを残した絵（まっすぐの型紙）を作る。見本の地図の端に使う
static func _masked(full: Image, bits: int, tw: int, th: int) -> Image:
	var img := Image.create_empty(tw, th, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for py in th:
		for px in tw:
			if inside(px, py, tw, th) and stencil_on("straight", bits, px, py, tw, th):
				img.set_pixel(px, py, full.get_pixel(px, py))
	return img


# 番号 bits のタイルの点 (px, py) が、いちばん近い角の地形になるか（境目がまっすぐ）
static func stencil_on(stencil: String, bits: int, px: int, py: int, tw: int = 32, th: int = 16) -> bool:
	if bits == 0:
		return false
	if bits == 15:
		return true
	var ab := cell_coords(px, py, tw, th)
	var u := ab.x + 0.5
	var v := ab.y + 0.5
	if u < 0.5:
		return ((bits & 1) if v < 0.5 else (bits & 4)) != 0
	return ((bits & 2) if v < 0.5 else (bits & 8)) != 0


# 段を落ちるときの色（上・下）を、絵の 15 番の平均の色から作る
static func fall_colors(sheet: Image, tw: int = 32, th: int = 16) -> Array:
	var full := split(sheet, tw, th)[15]
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for py in th:
		for px in tw:
			if inside(px, py, tw, th):
				var c := full.get_pixel(px, py)
				sum += Color(c.r, c.g, c.b, 1)
				count += 1
	var avg := Color(sum.r / maxi(1, count), sum.g / maxi(1, count), sum.b / maxi(1, count))
	return ["#" + avg.lightened(0.15).to_html(false), "#" + avg.darkened(0.2).to_html(false)]
