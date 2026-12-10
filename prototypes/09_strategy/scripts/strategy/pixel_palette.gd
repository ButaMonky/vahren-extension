# ドット絵化の共通部品：色を減らす（パレットを作る・当てはめる）、縮小、ディザ、縁取り。
# 演出のフィルタ（cutscene_filters.gd の pixelate）と、後で作るユニット制作ツールの両方から使う。
# 色の近さは Oklab（人の目の感じ方に近い色の物差し）で測る。RGB で測るより、暗い色や肌色がつぶれにくい。
extends RefCounted

const MAX_COLORS := 64

# よく使うパレット（色の値だけ。名前は呼び名）。
const PRESETS := {
	"pico8": ["#000000", "#1d2b53", "#7e2553", "#008751", "#ab5236", "#5f574f", "#c2c3c7", "#fff1e8",
		"#ff004d", "#ffa300", "#ffec27", "#00e436", "#29adff", "#83769c", "#ff77a8", "#ffccaa"],
	"gameboy": ["#0f380f", "#306230", "#8bac0f", "#9bbc0f"],
	"mono": ["#000000", "#ffffff"],
	"sepia": ["#2b1d14", "#5a3d2b", "#8a6446", "#b9906a", "#e3c9a0", "#fbf0d9"],
}

# ディザの並び（4×4 と 8×8 のベイヤー行列。0〜1 に直して使う）。
const BAYER4 := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


static func to_oklab(c: Color) -> Vector3:
	var r := _lin(c.r)
	var g := _lin(c.g)
	var b := _lin(c.b)
	var l := pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1.0 / 3.0)
	var m := pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1.0 / 3.0)
	var s := pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1.0 / 3.0)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


static func _lin(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


# パレットの名前か色の一覧から、Color の配列を作る。
static func palette_from(spec: Variant) -> Array[Color]:
	var out: Array[Color] = []
	var list: Array = PRESETS.get(spec, []) if spec is String else spec
	for value: Variant in list:
		if value is Color:
			out.append(value)
		elif value is String and Color.html_is_valid(value):
			out.append(Color(value))
		if out.size() >= MAX_COLORS:
			break
	return out


# 絵の色から count 色のパレットを作る（半透明より濃い所だけを見る）。
# 同じ絵なら必ず同じパレットになる（乱数を使わない：明るさで分けた初期値から k-means を数回）。
static func make_palette(image: Image, count: int, alpha_threshold := 0.5) -> Array[Color]:
	count = clampi(count, 1, MAX_COLORS)
	var src := image.duplicate() as Image
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var total := src.get_width() * src.get_height()
	var stride := maxi(1, int(ceil(sqrt(float(total) / 12000.0))))
	var samples: Array[Vector3] = []
	var colors: Array[Color] = []
	for y in range(0, src.get_height(), stride):
		for x in range(0, src.get_width(), stride):
			var c := src.get_pixel(x, y)
			if c.a >= alpha_threshold:
				samples.append(to_oklab(c))
				colors.append(c)
	var result: Array[Color] = []
	if samples.is_empty():
		return result
	# 初期値：明るさの順に並べて、等分した所の色。
	var order := range(samples.size())
	order.sort_custom(func(a: int, b: int) -> bool: return samples[a].x < samples[b].x)
	var centers: Array[Vector3] = []
	for i in count:
		centers.append(samples[order[int((i + 0.5) * samples.size() / count)]])
	var sums: Array[Vector3] = []
	var rgb_sums: Array[Vector4] = []
	for _iteration in 10:
		sums.clear()
		rgb_sums.clear()
		for i in count:
			sums.append(Vector3.ZERO)
			rgb_sums.append(Vector4.ZERO)
		for s in samples.size():
			var best := _nearest(centers, samples[s])
			sums[best] += samples[s]
			var c: Color = colors[s]
			rgb_sums[best] += Vector4(c.r, c.g, c.b, 1.0)
		for i in count:
			if rgb_sums[i].w > 0.0:
				centers[i] = sums[i] / rgb_sums[i].w
	for i in count:
		if rgb_sums[i].w > 0.0:
			var sum := rgb_sums[i] / rgb_sums[i].w
			var c := Color(sum.x, sum.y, sum.z)
			if not result.any(func(o: Color) -> bool: return o.is_equal_approx(c)):
				result.append(c)
	return result


static func _nearest(centers: Array, v: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in centers.size():
		var d: float = (centers[i] - v).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


# 絵をドット絵にする（CPU で計算。ユニット制作ツールで1枚の絵を作り直すとき用）。
# options：match（color か brightness）・pixel_size（縮小の倍率）・palette（Color の配列）・dither（0〜1、ベイヤー）・error_diffusion（誤差を広げるディザ）・
#          outline（Color か null）・alpha_threshold・keep_size（true なら元の大きさに拡大して返す）。
static func convert_image(image: Image, options: Dictionary) -> Image:
	var size := maxi(1, int(options.get("pixel_size", 4)))
	var palette: Array = options.get("palette", [])
	var threshold := float(options.get("alpha_threshold", 0.5))
	var src := image.duplicate() as Image
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var w := maxi(1, src.get_width() / size)
	var h := maxi(1, src.get_height() / size)
	# 縮小：升ごとに、濃い画素の平均の色。透明か不透明かは、濃い画素の割合で決める。
	var small := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for by in h:
		for bx in w:
			var sum := Vector4.ZERO
			var n := 0
			for y in range(by * size, mini((by + 1) * size, src.get_height())):
				for x in range(bx * size, mini((bx + 1) * size, src.get_width())):
					var c := src.get_pixel(x, y)
					n += 1
					if c.a >= threshold:
						sum += Vector4(c.r, c.g, c.b, 1.0)
			if n > 0 and sum.w / n >= 0.5:
				small.set_pixel(bx, by, Color(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, 1.0))
			else:
				small.set_pixel(bx, by, Color(0, 0, 0, 0))
	if not palette.is_empty():
		var labs: Array[Vector3] = []
		for c: Color in palette:
			labs.append(to_oklab(c))
		var dither := float(options.get("dither", 0.0))
		var diffuse := bool(options.get("error_diffusion", false))
		var by_brightness := String(options.get("match", "color")) == "brightness"
		if by_brightness:
			for i in labs.size():
				labs[i] = Vector3(labs[i].x, 0, 0)
		var errors := {}
		for y in h:
			for x in w:
				var c := small.get_pixel(x, y)
				if c.a <= 0.0:
					continue
				var want := Vector3(c.r, c.g, c.b)
				if diffuse:
					want += errors.get(Vector2i(x, y), Vector3.ZERO)
				elif dither > 0.0:
					want += Vector3.ONE * (float(BAYER4[(y % 4) * 4 + (x % 4)]) / 16.0 - 0.5) * dither * 0.25
				var lab := to_oklab(Color(clampf(want.x, 0, 1), clampf(want.y, 0, 1), clampf(want.z, 0, 1)))
				if by_brightness:
					lab = Vector3(lab.x, 0, 0)
				var pick: Color = palette[_nearest(labs, lab)]
				if diffuse:
					# フロイド・スタインバーグ：残った差を右と下の画素へ分ける。
					var err := (want - Vector3(pick.r, pick.g, pick.b)) * clampf(dither if dither > 0.0 else 1.0, 0.0, 1.0)
					for spread: Array in [[1, 0, 7.0], [-1, 1, 3.0], [0, 1, 5.0], [1, 1, 1.0]]:
						var key := Vector2i(x + spread[0], y + spread[1])
						errors[key] = errors.get(key, Vector3.ZERO) + err * spread[2] / 16.0
				small.set_pixel(x, y, Color(pick.r, pick.g, pick.b, 1.0))
	var outline: Variant = options.get("outline", null)
	if outline is Color:
		var lined := small.duplicate() as Image
		for y in h:
			for x in w:
				if small.get_pixel(x, y).a > 0.0:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and small.get_pixelv(q).a > 0.0:
						lined.set_pixel(x, y, outline)
						break
		small = lined
	if bool(options.get("keep_size", false)):
		small.resize(w * size, h * size, Image.INTERPOLATE_NEAREST)
	return small


# 絵に使われている色の数（透明は数えない）。
static func count_colors(image: Image) -> int:
	var seen := {}
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.0:
				seen[c.to_rgba32()] = true
	return seen.size()
