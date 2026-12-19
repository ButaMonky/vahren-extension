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
const TYPES := ["custom_rays", "custom_stars", "custom_snow", "custom_rain", "custom_sector", "custom_polygon", "custom_cloud",
	"custom_water"]
const SCREEN := Vector2(1920.0, 1080.0)
const FPS := 60.0
# 奥行きの基準（AviUtl2 のカメラの距離）。
const DISTANCE := 1024.0
# 雲・水面の板を分ける升の数（横・奥）。
const PLANE_COLUMNS := 8
const PLANE_ROWS := 48


static func handles(track: Dictionary) -> bool:
	var source: Variant = track.get("frame_source")
	return source is Dictionary and str(source.get("type")) in TYPES


# 物を図形にして、図形に掛けるフィルタ効果と配置の段を物のフィルタの並びの先頭に足す。
# 返すのは描く層の並び {"figure", "pose"（物の値に重ねる値）, "effects"（フィルタの並び）}。1つ目は物そのものに使い、
# 2つ目からは（雲・水面の重ねた層）採時が同じ物の写しとして後ろに足す。age・length は秒、seed は物ごとの乱数の種。
static func prepare(track: Dictionary, pose: Dictionary, age: float, length: float, seed: int) -> Array:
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
	var base := {"type": shape if shape in ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"] else "円", "rounded": false}
	var placement := {"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "properties": {}, "filter_options": {},
		"custom": type, "values": values, "options": options, "age": age, "length": length, "seed": seed}
	var layers: Array = []
	match type:
		"custom_rays":
			# 画面の短い辺の大きさの四角に、縦に流れるノイズで線を作り、上下を切ってぼかし、極座標変換で放射状にする。
			var short := minf(SCREEN.x, SCREEN.y)
			var half := floorf(minf(_v(values, "custom_rays_center"), short / 2.0) / 2.0)
			var steps := [_filter("ノイズ", {"filter_30_03": -_v(values, "custom_rays_speed"), "filter_30_05": 20.0, "filter_30_06": 0.1,
				"filter_30_08": 100.0 - _v(values, "custom_rays_density")})]
			if half > 0.0:
				steps.append(_filter("クリッピング", {"filter_07_01": half, "filter_07_02": half}))
				steps.append(_filter("ぼかし", {"filter_11_01": half, "filter_11_02": -100.0}))
			steps.append(_filter("極座標変換", {"effect_33_01": half * 2.0}))
			layers.append(_layer("四角形", short, tint, steps))
		"custom_stars":
			var size := _v(values, "custom_stars_size")
			layers.append(_layer(base.type, size, tint, [_filter("ぼかし", {"filter_11_01": size / 3.0})]))
		"custom_snow":
			var size := _v(values, "custom_snow_size")
			layers.append(_layer(base.type, size, tint, [_filter("ぼかし", {"filter_11_01": size / 3.0})]))
		"custom_rain":
			# 細長い棒（四角を右から切る）をぼかし、上下の端を境界ぼかしで薄くする。長さは速さで伸びる。
			var size := _v(values, "custom_rain_length") * (SCREEN.y * absf(_v(values, "custom_rain_speed")) / FPS + 1.0)
			layers.append(_layer("四角形", size, tint, [_filter("クリッピング", {"filter_07_04": maxf(size - 2.0, 0.0)}),
				_filter("ぼかし", {"filter_11_01": 3.0}), _filter("境界ぼかし", {"effect_16_01": size / 2.0, "effect_16_02": -100.0})]))
		"custom_sector":
			# 円（ライン幅の輪）を、中心角の半分の角度の斜めクリッピングで半分にし、ミラーで反対側に写して扇にする。
			var radius := floorf(_v(values, "custom_sector_size") / 2.0)
			var angle := _v(values, "custom_sector_angle")
			var layer := _layer("円", radius * 2.0, tint, [
				_filter("斜めクリッピング", {"filter_08_04": 180.0 - angle / 2.0, "filter_08_05": 1.0 if angle > 0.0 and angle < 360.0 else 0.0}),
				_filter("ミラー", {"effect_56_03": -radius})])
			layer.pose.figure_line = _v(values, "custom_sector_width")
			layer.pose.rotation = float(pose.get("rotation", 0.0)) + 90.0
			layers.append(layer)
		"custom_polygon":
			# 頂点を線でつないだ図形。繰り返し描画数が 2 以上なら、回した写しを重ねる。
			var layer := _layer("四角形", 0.0, tint, [])
			layer.figure = {"type": "四角形", "rounded": false, "polygon": polygon_points(values, options),
				"line": floorf(_v(values, "custom_polygon_width")), "fill": bool(options.get("簡易塗り潰し", false))}
			layers.append(layer)
		"custom_cloud":
			layers.append_array(_cloud_layers(values, tint, placement))
		"custom_water":
			layers.append_array(_water_layers(values, tint, placement))
	for layer: Dictionary in layers:
		var effects: Array = layer.effects
		var own := placement.duplicate()
		own.merge(layer.get("placement", {}), true)
		effects.append(own)
	var rest: Variant = pose.get("object_effects", track.get("attached_effects", []))
	if layers.is_empty():
		return []
	for layer: Dictionary in layers:
		if rest is Array:
			(layer.effects as Array).append_array(rest)
	pose.merge(layers[0].pose, true)
	pose.object_effects = layers[0].effects
	return layers


static func _layer(shape: String, size: float, tint: Color, effects: Array) -> Dictionary:
	return {"figure": {"type": shape, "rounded": false}, "effects": effects,
		"pose": {"figure_size": size, "figure_ratio": 0.0, "figure_line": 4000.0, "color": tint}}


# 多角形の頂点（物の中心が原点）。固定サイズがあれば正多角形、無ければ座標の欄の点。縦横比で縦か横を縮める。
static func polygon_points(values: Dictionary, options: Dictionary) -> PackedVector2Array:
	var count := int(_v(values, "custom_polygon_count"))
	var fixed := _v(values, "custom_polygon_size")
	var points := PackedVector2Array()
	if fixed > 0.0:
		for i in count:
			var angle := TAU * i / count + (PI / 4.0 if count == 4 else 0.0)
			points.append(Vector2(sin(angle), -cos(angle)) * fixed / 2.0)
	else:
		var numbers := []
		for part: String in String(options.get("座標", "")).split(","):
			if part.strip_edges().is_valid_float():
				numbers.append(float(part))
		for i in mini(count, numbers.size() / 2):
			points.append(Vector2(numbers[i * 2], numbers[i * 2 + 1]))
	var aspect := _v(values, "custom_polygon_aspect")
	for i in points.size():
		if aspect < 0.0:
			points[i].y *= 1.0 + aspect / 100.0
		elif aspect > 0.0:
			points[i].x *= 1.0 - aspect / 100.0
	return points


# 地面か空に見える大きな板（幅 画面の 8 倍）。傾き 0 で水平、90 で画面と平行。上下は above（空なら負）の高さに置く。
static func _plane(tilt: float, height: float, lift: float) -> Array:
	var wide := SCREEN.x * 4.0
	var a := deg_to_rad(tilt)
	var near := wide * 0.75 - cos(a) * wide
	var far := wide * 0.75 + cos(a) * wide
	var top := height - sin(a) * wide if height < 0.0 else height + sin(a) * wide
	var bottom := height + sin(a) * wide if height < 0.0 else height - sin(a) * wide
	return [Vector3(-wide, top + lift, near), Vector3(wide, top + lift, near), Vector3(wide, bottom + lift, far),
		Vector3(-wide, bottom + lift, far)]


# 雲：流れるノイズの3層を、空の板に貼る。層ごとに流れる向き・速さ・模様の大きさが違う。
static func _cloud_layers(values: Dictionary, tint: Color, placement: Dictionary) -> Array:
	var resolution := clampf(_v(values, "custom_cloud_resolution"), 10.0, 100.0)
	var size := SCREEN.x * resolution / 100.0
	var shape := _v(values, "custom_cloud_shape") * 25.0 / resolution
	var change := _v(values, "custom_cloud_change")
	var fall := _v(values, "custom_cloud_speed")
	var side := fall / 4.0
	var heading := deg_to_rad(_v(values, "custom_cloud_direction"))
	var threshold := 100.0 - _v(values, "custom_cloud_density")
	var edge := size * (100.0 - _v(values, "custom_cloud_depth")) / 100.0
	var corners := _plane(_v(values, "custom_cloud_tilt"), -SCREEN.y, SCREEN.y * _v(values, "custom_cloud_offset") / 100.0)
	var result := []
	for spec: Array in [[-side, fall * 2.0, 1.5, 2.0, 0.5], [side, fall * 1.5, 2.0, 1.5, 0.75], [0.0, fall, 1.0, 1.0, 1.0]]:
		var flow := Vector2(spec[0], spec[1]).rotated(heading)
		var layer := _layer("四角形", size, tint, [
			_filter("ノイズ", {"filter_30_02": flow.x, "filter_30_03": flow.y, "filter_30_04": change * float(spec[2]),
				"filter_30_05": shape * float(spec[3]), "filter_30_06": shape * float(spec[4]), "filter_30_08": threshold}),
			_filter("斜めクリッピング", {"filter_08_02": edge, "filter_08_05": size})])
		layer.placement = {"corners": corners}
		result.append(layer)
	return result


# 水面：色の付いたうねる層と、白く光る波紋の層を、地面の板に貼る。
static func _water_layers(values: Dictionary, tint: Color, placement: Dictionary) -> Array:
	var resolution := clampf(_v(values, "custom_water_resolution"), 10.0, 100.0)
	var size := SCREEN.x * resolution / 100.0
	var shape := 50.0 / resolution
	var pace := _v(values, "custom_water_speed") / 10.0
	var heading := deg_to_rad(_v(values, "custom_water_direction"))
	var flow := Vector2(-sin(heading), cos(heading)) * pace
	var spot := Vector2(-sin(heading), cos(heading)) * size * _v(values, "custom_water_offset") / 100.0
	var soft := _v(values, "custom_water_blur")
	var ripple := Vector2(size / 80.0, size / 4.0)
	var corners := _plane(_v(values, "custom_water_tilt"), SCREEN.y, -SCREEN.y * _v(values, "custom_water_align") / 100.0)
	var clip := _filter("斜めクリッピング", {"filter_08_02": size / 2.0 - soft, "filter_08_05": soft})
	var wobble := func(vertical: bool) -> Dictionary:
		var raster := _filter("ラスター", {"filter_23_01": ripple.x, "filter_23_02": ripple.y, "filter_23_04": 1.0})
		raster.filter_options["縦ラスター"] = vertical
		raster.filter_options["ランダム振幅"] = true
		return raster
	var body := _filter("ノイズ", {"filter_30_01": 120.0, "filter_30_02": flow.x / 2.0, "filter_30_03": flow.y / 2.0,
		"filter_30_04": 4.0, "filter_30_05": shape, "filter_30_06": shape, "filter_30_08": 0.0})
	body.filter_options["ノイズの種類"] = "Type2"
	body.filter_options["合成モード"] = "明るさと乗算"
	var shine := _filter("ノイズ", {"filter_30_01": 160.0, "filter_30_02": flow.x, "filter_30_03": flow.y,
		"filter_30_04": 10.0, "filter_30_05": shape, "filter_30_06": shape, "filter_30_08": 0.0})
	shine.filter_options["ノイズの種類"] = "Type2"
	var waves := _filter("波紋", {"filter_22_01": spot.x, "filter_22_02": spot.y, "filter_22_04": _v(values, "custom_water_width"),
		"filter_22_05": _v(values, "custom_water_waves") / 2.0, "filter_22_06": (pace + 2.0) * _v(values, "custom_water_wave_speed")})
	var first := _layer("四角形", size, tint, [body, wobble.call(false), wobble.call(true), clip])
	first.placement = {"corners": corners}
	var second := _layer("四角形", size, Color.WHITE, [shine, waves, wobble.call(true), clip.duplicate(true)])
	second.placement = {"corners": corners}
	return [first, second]


# 配置の段：絵（rect は物の画素の範囲、obj.w・obj.h はその大きさ）を置く場所の並び。
# 1つは {"at": Vector3（物の中心からの画素、z は奥）, "zoom", "alpha", "angle"（度）}。
static func instances(item: Dictionary, rect: Rect2) -> Array:
	var values: Dictionary = item.get("values", {})
	var time := float(item.get("age", 0.0))
	var size := rect.size
	var result := []
	if item.get("corners") is Array:
		# 雲・水面：絵を大きな板（4つの角の 3D の点）に貼る。
		return [{"corners": item.corners, "alpha": 1.0}]
	match String(item.get("custom", "")):
		"custom_sector":
			result.append({"at": Vector3.ZERO, "zoom": 1.0, "alpha": 1.0, "angle": 0.0})
		"custom_polygon":
			# 繰り返し描画数だけ、少しずつ回して重ねる（分周で回す角度を細かくする）。
			var repeat := maxi(int(_v(values, "custom_polygon_repeat")), 1)
			var divide := maxf(_v(values, "custom_polygon_divide"), 1.0)
			for i in repeat:
				result.append({"at": Vector3.ZERO, "zoom": 1.0, "alpha": 1.0, "angle": i * 360.0 / (repeat * divide)})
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
		if spot.has("corners"):
			# 絵の位置は画面の上で直線に補間されるので、遠近で歪まないよう板を細かい升に分けて描く。
			var quad: Array = spot.corners
			for row in PLANE_ROWS:
				for column in PLANE_COLUMNS:
					var cell := []
					var cell_image := []
					for k: Vector2 in [Vector2(column, row), Vector2(column + 1, row), Vector2(column + 1, row + 1), Vector2(column, row + 1)]:
						var share := k / Vector2(PLANE_COLUMNS, PLANE_ROWS)
						var top := (quad[0] as Vector3).lerp(quad[1], share.x)
						var bottom := (quad[3] as Vector3).lerp(quad[2], share.x)
						cell.append(top.lerp(bottom, share.y))
						cell_image.append(rect.position + rect.size * share)
					var plane := _projected(cell, cell_image, middle)
					if plane.points.size() < 3:
						continue
					var mapped := PackedVector2Array()
					var drawn := PackedVector2Array()
					for k in plane.points.size():
						drawn.append(basis * plane.points[k])
						mapped.append(basis * plane.uvs[k] / surface)
					result.append({"source": "after", "points": drawn, "uvs": mapped, "color": Color(1, 1, 1, float(spot.alpha))})
			continue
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


# 4つの角の 3D の点（物の中心から）を、カメラの手前で切ってから画面へ写す。
# image は絵の4つの角（物の画素）。points は写した点、uvs はそこに来る絵の点（物の画素）。
static func _projected(spots: Array, image: Array, middle: Vector2) -> Dictionary:
	var near := -DISTANCE + 8.0
	var shape := []
	for k in 4:
		shape.append([spots[k] as Vector3, image[k] as Vector2])
	var kept := []
	for k in shape.size():
		var a: Array = shape[k]
		var b: Array = shape[(k + 1) % shape.size()]
		var inside_a: bool = (a[0] as Vector3).z >= near
		var inside_b: bool = (b[0] as Vector3).z >= near
		if inside_a:
			kept.append(a)
		if inside_a != inside_b:
			var t: float = (near - (a[0] as Vector3).z) / ((b[0] as Vector3).z - (a[0] as Vector3).z)
			kept.append([(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector2).lerp(b[1], t)])
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for entry: Array in kept:
		var at: Vector3 = entry[0]
		points.append(Vector2(at.x, at.y) * DISTANCE / (DISTANCE + at.z) + middle)
		uvs.append(entry[1])
	return {"points": points, "uvs": uvs}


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
