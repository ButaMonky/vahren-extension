# カスタムオブジェクト（AviUtl2 の 集中線・星・雪・雨 など）を描く。
# AviUtl2 では、図形を読み込み、フィルタ効果を掛け、その絵をたくさん置いて描く台本になっている。
# ここでは同じ考え方を、今ある部品の組み合わせで作る（台本は写していない）：
# ・採時（cutscene_sample.gd）が prepare で、物を「図形」にし、図形に掛けるフィルタ効果を物のフィルタの並びの先頭に足す
# ・並びの最後の「配置の段」（TITLE）で、フィルタ効果を掛けた絵（obj.w・obj.h はその大きさ）を、
#   instances の置き場所に一枚ずつ描く（cutscene_object_filter_chain.gd の物の写しの段と同じ描き方）
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_custom_fields.gd")
# 物のフィルタの並びに足す、配置の段の名前（メニューには出ない内部の名前）。
const TITLE := "カスタムオブジェクト(配置)"
const TYPES := ["custom_rays", "custom_stars", "custom_snow", "custom_rain"]
const SCREEN := Vector2(1920.0, 1080.0)
const FPS := 60.0
# 奥行きの基準（AviUtl2 のカメラの距離）。
const DISTANCE := 1024.0


static func handles(track: Dictionary) -> bool:
	var source: Variant = track.get("frame_source")
	return source is Dictionary and str(source.get("type")) in TYPES


# 物を図形にして、図形に掛けるフィルタ効果と配置の段を物のフィルタの並びの先頭に足す。図形（frame.figure）を返す。
# age・length は秒、seed は物ごとの乱数の種。
static func prepare(track: Dictionary, pose: Dictionary, age: float, length: float, seed: int) -> Dictionary:
	var source: Dictionary = track.frame_source
	var type := String(source.type)
	var options: Dictionary = source.get("options", {}) if source.get("options") is Dictionary else {}
	var values := {}
	for key: String in Fields.ORDER.get(type, []):
		if Fields.NUMBERS.has(key):
			var spec: Array = Fields.NUMBERS[key]
			var value: Variant = pose.get(key, spec[4])
			values[key] = clampf(float(value), float(spec[1]), float(spec[2])) if value is float or value is int else float(spec[4])
	var tint := _color(pose.get("color"), Fields.COLORS.get(type, {}).get("color", ["", "#ffffffff"])[1])
	var shape := String(options.get("形状", "円"))
	var figure := {"type": shape if shape in ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"] else "円", "rounded": false}
	var before: Array = []
	var size := 100.0
	match type:
		"custom_rays":
			# 画面の短い辺の大きさの四角に、縦に流れるノイズで線を作り、上下を切ってぼかし、極座標変換で放射状にする。
			var short := minf(SCREEN.x, SCREEN.y)
			var half := floorf(minf(_v(values, "custom_rays_center"), short / 2.0) / 2.0)
			figure.type = "四角形"
			size = short
			before.append(_filter("ノイズ", {"filter_30_03": -_v(values, "custom_rays_speed"), "filter_30_05": 20.0, "filter_30_06": 0.1,
				"filter_30_08": 100.0 - _v(values, "custom_rays_density")}))
			if half > 0.0:
				before.append(_filter("クリッピング", {"filter_07_01": half, "filter_07_02": half}))
				before.append(_filter("ぼかし", {"filter_11_01": half, "filter_11_02": -100.0}))
			before.append(_filter("極座標変換", {"effect_33_01": half * 2.0}))
		"custom_stars":
			size = _v(values, "custom_stars_size")
			before.append(_filter("ぼかし", {"filter_11_01": size / 3.0}))
		"custom_snow":
			size = _v(values, "custom_snow_size")
			before.append(_filter("ぼかし", {"filter_11_01": size / 3.0}))
		"custom_rain":
			# 細長い棒（四角を右から切る）をぼかし、上下の端を境界ぼかしで薄くする。長さは速さで伸びる。
			figure.type = "四角形"
			size = _v(values, "custom_rain_length") * (SCREEN.y * absf(_v(values, "custom_rain_speed")) / FPS + 1.0)
			before.append(_filter("クリッピング", {"filter_07_04": maxf(size - 2.0, 0.0)}))
			before.append(_filter("ぼかし", {"filter_11_01": 3.0}))
			before.append(_filter("境界ぼかし", {"effect_16_01": size / 2.0, "effect_16_02": -100.0}))
	pose.figure_size = size
	pose.figure_ratio = 0.0
	pose.figure_line = 4000.0
	pose.color = tint
	before.append({"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "properties": {}, "filter_options": {},
		"custom": type, "values": values, "age": age, "length": length, "seed": seed})
	var rest: Variant = pose.get("object_effects", track.get("attached_effects", []))
	if rest is Array:
		before.append_array(rest)
	pose.object_effects = before
	return figure


# 配置の段：絵（rect は物の画素の範囲、obj.w・obj.h はその大きさ）を置く場所の並び。
# 1つは {"at": Vector3（物の中心からの画素、z は奥）, "zoom", "alpha", "angle"（度）}。
static func instances(item: Dictionary, rect: Rect2) -> Array:
	var values: Dictionary = item.get("values", {})
	var time := float(item.get("age", 0.0))
	var size := rect.size
	var result := []
	match String(item.get("custom", "")):
		"custom_rays":
			# 放射の輪が画面の角まで届くように広げる。
			var diagonal := SCREEN.length()
			var half := floorf(minf(_v(values, "custom_rays_center"), minf(SCREEN.x, SCREEN.y) / 2.0) / 2.0)
			var reach := size.x * (diagonal - half * 2.0) / diagonal
			var zoom := diagonal / reach if reach > 0.0 and diagonal > reach else 1.0
			result.append({"at": Vector3.ZERO, "zoom": zoom, "alpha": 1.0, "angle": 0.0})
		"custom_stars":
			# 奥から手前へ流れる星。1つずつ時刻をずらし、手前へ来たら別の場所から出直す。
			var count := int(_v(values, "custom_stars_count"))
			var speed: float = _v(values, "custom_stars_speed")
			var spread: float = _v(values, "custom_stars_spread")
			var depth: float = _v(values, "custom_stars_depth")
			var fade_in: float = _v(values, "custom_stars_fade_in")
			var fade_out: float = _v(values, "custom_stars_fade_out")
			if depth != 0.0:
				speed /= depth
			if speed != 0.0:
				fade_in *= speed
				fade_out *= speed
			var run := speed * time
			for i in range(1, count + 1):
				var t := run + float(i) / count
				var lap := floori(t)
				t -= lap
				var alpha := 1.0
				if t < fade_in:
					alpha *= t / fade_in
				if 1.0 - t < fade_out:
					alpha *= (1.0 - t) / fade_out
				var at := Vector3(rand(-SCREEN.x / 2.0, SCREEN.x / 2.0, i, lap) * spread,
					rand(-SCREEN.y / 2.0, SCREEN.y / 2.0, i + count, lap) * spread, (1.0 - t) * depth * DISTANCE - DISTANCE / 2.0)
				result.append({"at": at, "zoom": 1.0, "alpha": alpha, "angle": 0.0})
		"custom_snow":
			# 上から下へ落ちる粒。奥の粒ほど小さく遅い。横に揺れ、方向で斜めに流れる。
			var count := int(_v(values, "custom_snow_count"))
			var half := SCREEN * 0.5 + size
			var drift := _v(values, "custom_snow_direction") * size.x
			var sway := _v(values, "custom_snow_sway") * size.x
			var run := _v(values, "custom_snow_speed") / 10.0 * time
			var phase := _v(values, "custom_snow_sway_speed") * time * TAU / 10.0
			var span := _span(half.x, drift)
			for i in range(1, count + 1):
				var near := 1.0 / (1.0 + _v(values, "custom_snow_depth") * i / count)
				var t := run * near + rand(0, 1000, i, 1000) / 1000.0
				var lap := floori(t)
				t -= lap
				var swing := phase + TAU * rand(0, 1000, i, 1001) / 1000.0
				var x := rand(span.x, span.y, i, lap) + (sin(swing) * sway + t * drift) * near
				result.append({"at": Vector3(x, t * half.y * 2.0 - half.y, 0.0), "zoom": near, "alpha": 1.0, "angle": 0.0})
		"custom_rain":
			# 斜めに落ちる雨粒。落ちる向きに傾けて描く。拡散で1粒ずつ向きがばらける。
			var count := int(_v(values, "custom_rain_count"))
			var drift := _v(values, "custom_rain_direction") * size.x
			var scatter := _v(values, "custom_rain_spread") * size.x
			var run := _v(values, "custom_rain_speed") * time
			var half := SCREEN * 0.5 + size + Vector2(scatter, 0.0)
			var span := _span(half.x, drift)
			for i in range(1, count + 1):
				var near := 1.0 / (1.0 + _v(values, "custom_rain_depth") * i / count)
				var t := run * near + rand(0, 1000, i, 1000) / 1000.0
				var lap := floori(t)
				t -= lap
				var lean := drift + scatter * rand(-1000, 1000, i, 1001) / 1000.0
				var x := rand(span.x, span.y, i, lap) + t * lean
				var angle := rad_to_deg(atan2(lean, -half.y * 2.0))
				result.append({"at": Vector3(x, t * half.y * 2.0 - half.y, 0.0), "zoom": near, "alpha": 1.0, "angle": angle})
	return result


# 配置の段の描き方（物の写しの段と同じ形の {"source", "points", "uvs", "color"}）。
static func pieces(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	if not rect.has_area():
		return []
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var uvs := PackedVector2Array()
	for corner: Vector2 in corners:
		uvs.append(basis * corner / surface)
	var middle := rect.get_center()
	var result := []
	for spot: Dictionary in instances(item, rect):
		var alpha := clampf(float(spot.alpha), 0.0, 1.0)
		var at: Vector3 = spot.at
		if alpha <= 0.0 or DISTANCE + at.z <= 1.0:
			continue
		var depth := DISTANCE / (DISTANCE + at.z)
		var turn := Transform2D(deg_to_rad(float(spot.angle)), Vector2.ONE * float(spot.zoom) * depth, 0.0,
			Vector2(at.x, at.y) * depth + middle)
		var points := PackedVector2Array()
		for corner: Vector2 in corners:
			points.append(basis * (turn * (corner - middle)))
		result.append({"source": "after", "points": points, "uvs": uvs, "color": Color(1, 1, 1, alpha)})
	return result


static func _v(values: Dictionary, key: String) -> float:
	return float(values.get(key, 0.0))


# 決まった乱数（low〜high の整数）。同じ種と同じ番号なら同じ値。
static func rand(low: float, high: float, seed: int, frame: int) -> float:
	var a := floori(minf(low, high))
	var b := floori(maxf(low, high))
	return float(a + posmod(hash([seed, frame, 2531011]), b - a + 1))


# 横に流れる物の、出す範囲（流れる向きの逆側へ広げる）。
static func _span(half: float, drift: float) -> Vector2:
	return Vector2(-half, half - drift) if drift < 0.0 else Vector2(-half - drift, half)


static func _filter(title: String, properties: Dictionary) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	return item


static func _color(value: Variant, fallback: String) -> Color:
	if value is Color:
		return value
	var text := str(value) if value != null else fallback
	return Color.html(text) if Color.html_is_valid(text) else Color.html(fallback)
