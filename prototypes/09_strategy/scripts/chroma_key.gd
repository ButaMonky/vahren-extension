# 決まった色を透明にする（クロマキー、#2020）。台詞の窓の顔の絵に使う。
#
# 原作は context の face_colorkey（例 0, 255, 131）の色と「ちょうど同じ色」の点だけを透明にする
# （TransparentBlt、0x4257F0）。それだと、絵の縁で背景の色と混ざった点が緑の縁取りとして残る。
# ここでは原作と同じく、ちょうど同じ色（とほぼ同じ色）の点はどこにあっても透明にしたうえで、
# 透明にした所のそばの点だけを、色の近さに応じて半分透明にし、混ざっていた背景の色を抜く。
# 背景から離れた所の点（服の緑など）は変えない。
extends RefCounted

const HARD := 0.06     # 色の差がこれより小さい点は透明（ほぼ同じ色。圧縮で少しずれた点も含める）
const SOFT := 0.34     # 背景のそばの点は、色の差が HARD〜SOFT の間で薄さを変える
const REACH := 2       # 背景から何 px までの点を「背景のそば」とみなすか


# 色の差（明るさを除いた色みの差を主に、明るさの差も少し見る）。0〜約1。
static func distance(a: Color, b: Color) -> float:
	var ya := 0.299 * a.r + 0.587 * a.g + 0.114 * a.b
	var yb := 0.299 * b.r + 0.587 * b.g + 0.114 * b.b
	var chroma := Vector2((a.b - ya) * 0.564 - (b.b - yb) * 0.564, (a.r - ya) * 0.713 - (b.r - yb) * 0.713).length()
	return maxf(chroma, absf(ya - yb) * 0.5)


# image（どの形式でもよい）の key の色を透明にする。image は RGBA8 に変わる。
static func apply(image: Image, key: Color) -> void:
	if image == null or image.is_empty():
		return
	image.convert(Image.FORMAT_RGBA8)
	var w := image.get_width()
	var h := image.get_height()
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	# 1. ちょうど同じ色・ほぼ同じ色の点を透明にする（原作と同じ。つながっていない所も）。
	var near := PackedInt32Array()   # 背景からの距離（px）。背景は 0、遠い所は REACH + 1
	near.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			var c := image.get_pixel(x, y)
			dist[i] = distance(c, key)
			near[i] = 0 if dist[i] < HARD or c.a <= 0.0 else REACH + 1
	# 2. 背景からの距離を REACH px まで広げる（8 方向）。
	for step in REACH:
		var next := near.duplicate()
		for y in h:
			for x in w:
				var i := y * w + x
				if near[i] <= step:
					continue
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var nx := x + dx
						var ny := y + dy
						if nx >= 0 and ny >= 0 and nx < w and ny < h and near[ny * w + nx] == step:
							next[i] = mini(next[i], step + 1)
		near = next
	# 3. 背景を透明にし、そばの点は濃さ a を決めて背景の色を抜く（c = a・前景 + (1 − a)・key を前景について解く）。
	# 書き換える前の色で調べるため、写しから読む。
	var source := image.duplicate() as Image
	for y in h:
		for x in w:
			var i := y * w + x
			var c := source.get_pixel(x, y)
			if near[i] == 0:
				image.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
				continue
			if near[i] > REACH:
				continue
			var a := _alpha(source, near, x, y, c, key, dist[i])
			if a >= 0.97:
				continue
			if a < 0.05:
				image.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
				continue
			var fg := Color(
				clampf((c.r - (1.0 - a) * key.r) / a, 0.0, 1.0),
				clampf((c.g - (1.0 - a) * key.g) / a, 0.0, 1.0),
				clampf((c.b - (1.0 - a) * key.b) / a, 0.0, 1.0), c.a * a)
			image.set_pixel(x, y, fg)
	# 4. 透明な点の色を、となりの見える点の色で埋める（縮めたときに背景の色がにじまないように）。
	image.fix_alpha_edges()


# 背景のそばの点の濃さ。近くの「背景から離れた点」の色の平均を前景の色 F とみなし、
# c ≈ a・F + (1 − a)・key になる a を求める（F が key に近くて求められなければ、色の差から決める）。
static func _alpha(image: Image, near: PackedInt32Array, x: int, y: int, c: Color, key: Color, d: float) -> float:
	var w := image.get_width()
	var h := image.get_height()
	var sum := Vector3.ZERO
	var count := 0
	for dy in range(-REACH - 1, REACH + 2):
		for dx in range(-REACH - 1, REACH + 2):
			var nx := x + dx
			var ny := y + dy
			if nx >= 0 and ny >= 0 and nx < w and ny < h and near[ny * w + nx] > REACH:
				var f := image.get_pixel(nx, ny)
				sum += Vector3(f.r, f.g, f.b)
				count += 1
	var k := Vector3(key.r, key.g, key.b)
	if count > 0:
		var fk := sum / count - k
		if fk.length_squared() > 0.04:
			return clampf((Vector3(c.r, c.g, c.b) - k).dot(fk) / fk.length_squared(), 0.0, 1.0)
	return clampf((d - HARD) / (SOFT - HARD), 0.0, 1.0)


# 原作の書き方（"0, 255, 131"・[0, 255, 131]・Color）を色にする。読めなければ null。
static func parse(value: Variant) -> Variant:
	if value is Color:
		return value
	var parts: Array = []
	if value is Array or value is PackedInt32Array or value is PackedFloat32Array:
		parts = Array(value)
	elif value is String:
		for s: String in String(value).split(",", false):
			parts.append(s.strip_edges())
	if parts.size() < 3:
		return null
	var rgb: Array[float] = []
	for k in 3:
		var p: Variant = parts[k]
		if not (p is int or p is float or (p is String and String(p).is_valid_float())):
			return null
		rgb.append(clampf(float(p), 0.0, 255.0) / 255.0)
	return Color(rgb[0], rgb[1], rgb[2])
