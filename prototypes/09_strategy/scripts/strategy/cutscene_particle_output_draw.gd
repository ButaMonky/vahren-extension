# パーティクル出力・パーティクル出力(カメラ制御)（AviUtl2 の物）を描く。
# 物の絵（図形）を、粒の数だけ大きさ・向き・不透明度を変えて並べる。粒は持ち越さず、毎コマ「今の時刻」から全部を決める
# （巻き戻しても飛ばしても同じ絵になる）。考え方は AviUtl2 2.1.21a の静的解析（aviutl2-spec/particle-output.md）から自分で書いた。
# ・採時（cutscene_sample.gd）が placement で、物のフィルタの並びの先頭に配置の段（TITLE）を足す
# ・その段（cutscene_object_filter_chain.gd）が pieces で、図形の絵を粒の置き場所に一度にまとめて描く
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
# 物のフィルタの並びに足す、配置の段の名前（メニューには出ない内部の名前）。
const TITLE := "パーティクル出力(配置)"
# 新しい方から見る粒の番号の数（AviUtl2 と同じ。消えた粒も数える）。
const MAX_SCAN := 10000
# 奥行きの基準（AviUtl2 のカメラの距離）。
const DISTANCE := 1024.0

# 粒ごとの乱数（AviUtl2 の obj.rand と同じしくみの 64 ビットの混ぜ合わせ）。
const MIX_A := 0x21295
const MIX_B := 0x17D11
const STEP_A := 0x17D13
const XOR_1 := 0x137BD137BD137BD1
const XOR_2 := 0x37BD137BD137BD13
const XOR_3 := 0x7BD137BD137BD137
# 0xBD137BD137BD137B（符号付き 64 ビットでは負の数）。
const XOR_4 := -0x42EC842EC842EC85
const UNIT := 4294967296.0


# 物の値と設定から、配置の段（フィルタの並びに足す項目）を作る。
# age は物の開始からの秒、length は物の長さ（秒）、fps はシーンのフレームレート、seed は物ごとの乱数の種、start は物の開始コマ。
static func placement(output: Dictionary, age: float, length: float, fps: float, seed: int, start: int) -> Dictionary:
	return {"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "properties": {}, "filter_options": {},
		"values": output.get("values", {}), "camera": bool(output.get("camera", false)),
		"age": age, "length": length, "fps": fps, "seed": seed, "start": start}


# 物の図形（種類と角）。
static func figure_of(output: Dictionary) -> Dictionary:
	var values: Dictionary = output.get("values", {})
	return {"type": String(values.get("図形の種類", "円")), "rounded": bool(values.get("角を丸くする", false))}


# 物の値に重ねる図形の大きさ（サイズ・縦横比・ライン幅）。
static func figure_pose(output: Dictionary) -> Dictionary:
	var values: Dictionary = output.get("values", {})
	return {"figure_size": float(values.get("サイズ", 100.0)), "figure_ratio": float(values.get("縦横比", 0.0)),
		"figure_line": float(values.get("ライン幅", 4000.0))}


# 合成モード（「通常」なら物の合成モードのまま）。
static func blend_of(output: Dictionary, names: Dictionary, fallback: String) -> String:
	var picked := String(output.get("values", {}).get("合成モード", "通常"))
	if picked == "通常":
		return fallback
	for key: String in names:
		if names[key] == picked:
			return key
	return fallback


# ---- 乱数 ----

# 符号なしとして見た 64 ビットの h を、小さい正の数 d で割った商（切り捨て）。
static func _udiv(h: int, d: int) -> int:
	if h >= 0:
		return h / d
	# 上の1ビットを落として割り、残り（2d より小さい）を足し直す。
	var q := ((h >> 1) & 0x7FFFFFFFFFFFFFFF) / d * 2
	if h - q * d >= d:
		q += 1
		if h - q * d >= d:
			q += 1
	return q


# 物の種 s と粒の番号 n から、乱数の状態を作る（>> は符号なしのずらしにするため上を消す）。
static func _seed(s: int, n: int) -> int:
	var h := s * MIX_A + n * MIX_B
	h = (h ^ (h << 17) ^ XOR_1) + s
	h = (h ^ ((h >> 19) & 0x1FFFFFFFFFFF) ^ XOR_2) + n
	h = (h ^ (h << 41) ^ XOR_3) + s
	return (h ^ ((h >> 47) & 0x1FFFF) ^ XOR_4) + n


# 状態を1つ進める。
static func _next(h: int) -> int:
	h = h * STEP_A - _udiv(h, MIX_A) * MIX_A
	h = h ^ (h << 17) ^ XOR_1
	h = h ^ ((h >> 19) & 0x1FFFFFFFFFFF) ^ XOR_2
	h = h ^ (h << 41) ^ XOR_3
	return h ^ ((h >> 47) & 0x1FFFF) ^ XOR_4


# 状態から 0〜1 の数（単精度に丸めてから使う）。
static func _unit(h: int, rounder: PackedFloat32Array) -> float:
	rounder[0] = float(h - _udiv(h, 0x100000001) * 0x100000001)
	rounder[0] = rounder[0] / UNIT
	return rounder[0]


# 物の種（AviUtl2 と同じく、物の番号を 16 ビットずらしたものと開始コマを混ぜ、32 ビットの符号付きとして広げる）。
static func object_seed(seed: int, start: int) -> int:
	var s := (((seed & 0xFFFF) << 16) ^ start) & 0xFFFFFFFF
	return s - 0x100000000 if s >= 0x80000000 else s


# ---- 粒 ----

# 1つの粒が並びの中で使う数の個数：物の中心からの位置 x・y・z、絵の横の向き（x・y）、縦の向き（x・y）、不透明度。
const STRIDE := 8


# 粒の並びを辞書にしたもの（確かめ用）。{"at": Vector3, "x": Vector2, "y": Vector2, "alpha": float}。
static func particles(item: Dictionary) -> Array:
	var packed := pack(item)
	var result := []
	for k in range(0, packed.size(), STRIDE):
		result.append({"at": Vector3(packed[k], packed[k + 1], packed[k + 2]), "x": Vector2(packed[k + 3], packed[k + 4]),
			"y": Vector2(packed[k + 5], packed[k + 6]), "alpha": packed[k + 7]})
	return result


# 粒の並び（STRIDE 個ずつ）。位置は物の中心からの物の画素（z は奥行き）、向きは拡大を含んだ絵の横・縦の向き。
# 新しい粒から古い粒の順（AviUtl2 と同じく、古い粒が上に重なる）。毎コマ呼ぶので、粒ごとに辞書や行列を作らない。
static func pack(item: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var v: Dictionary = item.get("values", {})
	var f := float(v.get("出力頻度", 0.0))
	var t := float(item.get("age", 0.0))
	var zoom0 := float(v.get("拡大率", 100.0))
	var clear0 := float(v.get("透過率", 0.0))
	if f <= 0.0 or t < 0.0 or zoom0 <= 0.0 or clear0 >= 100.0:
		return out
	var camera := bool(item.get("camera", false))
	var speed := float(v.get("出力速度", 0.0))
	var accel := float(v.get("加速度", 0.0))
	var spread := float(v.get("拡散角度", 0.0))
	var clear_rate := float(v.get("透過速度", 0.0))
	var zoom_rate := float(v.get("拡大速度", 0.0))
	var gravity := float(v.get("重力", 0.0))
	var life := float(v.get("生存時間", 0.0))
	var ox := float(v.get("X", 0.0))
	var oy := float(v.get("Y", 0.0))
	var oz := float(v.get("Z", 0.0))
	var random_place := bool(v.get("移動範囲の座標からランダムに出力", false))
	# 縮みと消え始めを遅らせる時刻（生存時間があるとき、ちょうど寿命の終わりで 0 になるように）。
	var shrink_from := 0.0
	if life > 0.0 and zoom_rate < 0.0:
		shrink_from = maxf(life - zoom0 / -zoom_rate, 0.0)
	var fade_from := 0.0
	if life > 0.0 and clear_rate > 0.0:
		fade_from = maxf(life - (100.0 - clear0) / clear_rate, 0.0)
	# 生きていられる一番長い年齢。これより古い番号は数えるだけで計算しない（項目は動かないので粒ごとに同じ）。
	var oldest := life if life > 0.0 else INF
	if zoom_rate < 0.0:
		oldest = minf(oldest, shrink_from + zoom0 / -zoom_rate)
	if clear_rate > 0.0:
		oldest = minf(oldest, fade_from + (100.0 - clear0) / clear_rate)
	var newest := floori(t * f + 1e-9)
	# 出力終了調整：物の終わりからこの秒数だけ前より後に出る番号の粒は作らない（出た粒は物の終わりまで動く）。
	var last := floori((float(item.get("length", 0.0)) - float(v.get("出力終了調整", 0.0))) * f + 1e-9)
	var lowest := maxi(newest - MAX_SCAN + 1, 0)
	if oldest < INF:
		lowest = maxi(lowest, ceili((t - oldest) * f - 1e-9))
	var highest := mini(newest, last)
	if highest < lowest:
		return out
	var s := object_seed(int(item.get("seed", 0)), int(item.get("start", 0)))
	var rounder := PackedFloat32Array([0.0])
	var mode := _mode(v, camera)
	var direction := float(v.get("出力方向", 0.0))
	var aim := Vector3.ZERO
	var cone := 0.0
	if camera:
		var raw := Vector3(float(v.get("出力方向X", 0.0)), float(v.get("出力方向Y", 0.0)), float(v.get("出力方向Z", 0.0)))
		aim = raw.normalized() if raw.length_squared() > 0.0 else Vector3.ZERO
		cone = 1.0 - cos(deg_to_rad(spread) * 0.5)
	var aim_basis := _toward(aim)
	var spin0 := float(v.get("回転角", 0.0))
	var spin_rate := float(v.get("回転速度", 0.0))
	var turns0 := Vector3(float(v.get("X軸回転", 0.0)), float(v.get("Y軸回転", 0.0)), float(v.get("Z軸回転", 0.0)))
	var turn_rates := Vector3(float(v.get("X軸回転速度", 0.0)), float(v.get("Y軸回転速度", 0.0)), float(v.get("Z軸回転速度", 0.0)))
	var fastest := (turn_rates.x + turn_rates.y + turn_rates.z) if camera else spin_rate
	var lean := not camera and bool(v.get("回転角の基準を出力方向にする", false))
	var rad := PI / 180.0
	out.resize((highest - lowest + 1) * STRIDE)
	var w := 0
	for i in range(highest, lowest - 1, -1):
		var a := t - float(i) / f
		if a < 0.0 or a > oldest:
			continue
		var size := zoom0 + zoom_rate * maxf(a - shrink_from, 0.0)
		var clear := clear0 + clear_rate * maxf(a - fade_from, 0.0)
		if size <= 0.0 or clear >= 100.0:
			continue
		var h := _next(_seed(s, i))
		var r1 := _unit(h, rounder)
		var d := speed * a + 0.5 * accel * a * a
		var px := ox
		var py := oy + 0.5 * gravity * a * a
		var pz := oz
		var heading := 0.0
		var move := Vector3.ZERO
		if camera:
			h = _next(h)
			move = _cone(aim_basis, aim, cone, r1, _unit(h, rounder)) * d
			px += move.x
			py += move.y
			pz += move.z
		else:
			heading = (direction + spread * (r1 - 0.5)) * rad
			px -= sin(heading) * d
			py += cos(heading) * d
		if random_place:
			# 移動範囲のどこかから出す。今は X・Y・Z が動かないので位置は同じ（乱数の順番だけ保つ）。
			h = _next(h)
		var grow := size * 0.01
		var xx := grow
		var xy := 0.0
		var yx := 0.0
		var yy := grow
		match mode:
			"random":
				h = _next(h)
				var r_start := _unit(h, rounder)
				h = _next(h)
				var r_speed := _unit(h, rounder)
				h = _next(h)
				var z := 2.0 * _unit(h, rounder) - 1.0
				h = _next(h)
				var phi := (2.0 * _unit(h, rounder) - 1.0) * PI
				var rho := sqrt(maxf(1.0 - z * z, 0.0))
				var axes := Basis(Vector3(rho * cos(phi), rho * sin(phi), z).normalized(), (r_speed * fastest * a + r_start) * TAU)
				if lean:
					axes = Basis(Vector3.BACK, heading) * axes
				xx = axes.x.x * grow
				xy = axes.x.y * grow
				yx = axes.y.x * grow
				yy = axes.y.y * grow
			"standard", "heading", "camera_facing":
				if camera and mode != "camera_facing":
					var axes := Basis.from_euler((turns0 + turn_rates * (360.0 * a)) * rad, EULER_ORDER_XYZ)
					if mode == "heading":
						# 絵の下側（+Y）を進む向きにそろえ、面はカメラの方を向いたままにする（X軸に 90° 足してから向ける）。
						axes = _toward(move) * Basis(Vector3.RIGHT, PI * 0.5) * axes
					xx = axes.x.x * grow
					xy = axes.x.y * grow
					yx = axes.y.x * grow
					yy = axes.y.y * grow
				else:
					var angle := (turns0.z + turn_rates.z * 360.0 * a) * rad if camera \
						else (spin0 + spin_rate * 360.0 * a) * rad + (heading if lean else 0.0)
					var c := cos(angle) * grow
					var sn := sin(angle) * grow
					xx = c
					xy = sn
					yx = -sn
					yy = c
		out[w] = px
		out[w + 1] = py
		out[w + 2] = pz
		out[w + 3] = xx
		out[w + 4] = xy
		out[w + 5] = yx
		out[w + 6] = yy
		out[w + 7] = clampf(1.0 - clear * 0.01, 0.0, 1.0)
		w += STRIDE
	out.resize(w)
	return out


# 向きの決め方。標準／カメラ方向／出力方向／3Dランダム。
static func _mode(v: Dictionary, camera: bool) -> String:
	if camera:
		match String(v.get("回転角の基準", "回転角の基準を出力方向にする")):
			"標準": return "standard"
			"回転角の基準をカメラ方向にする": return "camera_facing"
			"3Dランダム回転": return "random"
		return "heading"
	if bool(v.get("3Dランダム回転", false)):
		return "random"
	return "heading" if bool(v.get("回転角の基準を出力方向にする", false)) else "standard"


# 開きが cone（1−cos(半分の角)）の円すいの中の一様な向き。円すいの中心は aim（to_aim は +Z を aim に重ねる回転）。
static func _cone(to_aim: Basis, aim: Vector3, cone: float, r1: float, r2: float) -> Vector3:
	if aim == Vector3.ZERO:
		return Vector3.ZERO
	var z := 1.0 - r1 * cone
	var rho := sqrt(maxf(1.0 - z * z, 0.0))
	var phi := r2 * TAU
	return to_aim * Vector3(rho * cos(phi), rho * sin(phi), z)


# +Z を aim に重ねる回転（画像の向きをそろえるのにも使う）。
static func _toward(aim: Vector3) -> Basis:
	var to := aim.normalized() if aim.length_squared() > 0.0 else Vector3.BACK
	var from := Vector3.BACK
	var axis := from.cross(to)
	var dot := clampf(from.dot(to), -1.0, 1.0)
	if axis.length_squared() < 1e-12:
		return Basis.IDENTITY if dot > 0.0 else Basis(Vector3.RIGHT, PI)
	return Basis(axis.normalized(), acos(dot))


# 図形の絵（rect：物の画素での絵の四角、物の中心が rect の中心）を粒の置き場所に貼る。
# basis は物の画素→描画面の画素、surface は描画面の大きさ。粒は全部で1つの三角形の並びにまとめる（描く命令は1回）。
# 描画面の絵は透過を掛けた色なので、粒の色も透過を掛けた形で渡す（段の描き手は透過を掛けた色の重ね方で描く）。
static func pieces(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	if not rect.has_area() or surface.x <= 0.0 or surface.y <= 0.0:
		return []
	var spots := pack(item)
	var total := spots.size() / STRIDE
	if total == 0:
		return []
	var middle := rect.get_center()
	var half := rect.size * 0.5
	var image := PackedVector2Array([basis * rect.position / surface, basis * Vector2(rect.end.x, rect.position.y) / surface,
		basis * rect.end / surface, basis * Vector2(rect.position.x, rect.end.y) / surface])
	# 物の画素→描画面の画素の向きと原点。
	var bx := basis.x
	var by := basis.y
	var bo := basis * middle
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	points.resize(total * 4)
	uvs.resize(total * 4)
	colors.resize(total * 4)
	indices.resize(total * 6)
	var count := 0
	for k in range(0, spots.size(), STRIDE):
		var depth := DISTANCE + spots[k + 2]
		if depth <= 1.0:
			continue
		var near := DISTANCE / depth
		# 粒の中心と、絵の横半分・縦半分の向き（描画面の画素）。
		var center := bo + bx * (spots[k] * near) + by * (spots[k + 1] * near)
		var across := (bx * spots[k + 3] + by * spots[k + 4]) * (half.x * near)
		var down := (bx * spots[k + 5] + by * spots[k + 6]) * (half.y * near)
		var fade := spots[k + 7]
		var shade := Color(fade, fade, fade, fade)
		var p := count * 4
		points[p] = center - across - down
		points[p + 1] = center + across - down
		points[p + 2] = center + across + down
		points[p + 3] = center - across + down
		for c in 4:
			uvs[p + c] = image[c]
			colors[p + c] = shade
		var q := count * 6
		indices[q] = p
		indices[q + 1] = p + 1
		indices[q + 2] = p + 2
		indices[q + 3] = p
		indices[q + 4] = p + 2
		indices[q + 5] = p + 3
		count += 1
	if count == 0:
		return []
	points.resize(count * 4)
	uvs.resize(count * 4)
	colors.resize(count * 4)
	indices.resize(count * 6)
	return [{"source": "after", "points": points, "uvs": uvs, "colors": colors, "indices": indices}]
