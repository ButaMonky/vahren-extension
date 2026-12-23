# カスタムオブジェクト（AviUtl2 の 集中線・星・雪・雨 など）を描く。
# AviUtl2 では、図形を読み込み、フィルタ効果を掛け、その絵をたくさん置いて描く台本になっている。
# ここでは同じ考え方を、今ある部品の組み合わせで作る（台本は写していない）：
# ・採時（cutscene_sample.gd）が prepare で、物を「図形」にし、図形に掛けるフィルタ効果を物のフィルタの並びの先頭に足す
# ・並びの最後の「配置の段」（TITLE）で、フィルタ効果を掛けた絵（obj.w・obj.h はその大きさ）を、
#   instances の置き場所に一枚ずつ描く（cutscene_object_filter_chain.gd の物の写しの段と同じ描き方）
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_custom_fields.gd")
const Wave := preload("cutscene_custom_wave.gd")
# 物のフィルタの並びに足す、配置の段の名前（メニューには出ない内部の名前）。
const TITLE := "カスタムオブジェクト(配置)"
const TYPES := ["custom_rays", "custom_stars", "custom_snow", "custom_rain", "custom_sector", "custom_polygon", "custom_cloud",
	"custom_water", "custom_lens", "custom_flare", "custom_debris", "custom_trail", "custom_wave"]
# レンズフレアの光輪の並び（方向の何 % の所か、大きさ、色 0〜2）。AviUtl2 の台本の値の並びと同じ考え方で置く。
const HALOS := [[-20, 100, 0.4], [8, 150, 1.7], [18, 36, 0.9], [29, 20, 0.0], [40, 11, 1.5], [45, 16, 0.6], [56, 12, 1.4],
	[66, 8, 0.4], [68, 28, 1.0], [82, 10, 1.3], [85, 11, 0.6], [97, 16, 1.2], [113, 8, 0.0], [125, 6, 0.8], [130, 17, 1.4],
	[148, 10, 1.0], [168, 6, 0.2], [188, 12, 1.4], [192, 4, 0.8], [212, 8, 0.8], [242, 6, 0.2]]
const SCREEN := Vector2(1920.0, 1080.0)
const FPS := 60.0
# 奥行きの基準（AviUtl2 のカメラの距離）。
const DISTANCE := 1024.0
# 雲・水面の板を分ける升の数（横・奥）。
const PLANE_COLUMNS := 8
const PLANE_ROWS := 48


# カウンター：数（や時刻）を文字にして、文字の物として描く。
static func is_counter(track: Dictionary) -> bool:
	var source: Variant = track.get("frame_source")
	return source is Dictionary and source.get("type") == "custom_counter"


# カウンターの帯 track と、その時刻の物の値 pose から、同じ所に同じ見た目で描く文字の帯を作る。
static func counter_track(track: Dictionary, pose: Dictionary, age: float) -> Dictionary:
	var options: Dictionary = track.frame_source.get("options", {}) if track.frame_source.get("options") is Dictionary else {}
	var start := float(pose.get("custom_counter_start", 0.0))
	var text := counter_text(start + age * float(pose.get("custom_counter_speed", 1.0)), start,
		Fields.CHOICES["custom_counter/表示形式"].find(String(options.get("表示形式", "標準"))))
	var size := float(pose.get("custom_counter_size", 34.0))
	var decoration := maxi(Fields.CHOICES["custom_counter/装飾タイプ"].find(String(options.get("装飾タイプ", "標準文字"))), 0)
	var properties := {}
	for key: String in ["x", "y", "z", "opacity", "rotation", "scale", "aspect", "center_x", "center_y", "center_z",
			"rotation_x", "rotation_y"]:
		if pose.has(key):
			properties[key] = pose[key]
	properties.merge({"text": text, "text_size": size, "color": _html(pose.get("color", "#ffffffff")),
		"outline_color": _html(pose.get("outline_color", "#000000ff")), "outline_size": size * 7.0 / 44.0 if decoration > 0 else 0.0})
	var result := track.duplicate()
	result.erase("frame_source")
	result.erase("keys")
	result.kind = "text"
	result.properties = properties
	result.text_style = {"decoration": decoration, "anchor": 4}
	result.font_family = String(options.get("フォント名", ""))
	return result


static func _html(value: Variant) -> String:
	return "#" + (value as Color).to_html(true) if value is Color else str(value)


# カウンターの文字。value は今の数（秒）、start は初期値、format は表示形式の番号。
static func counter_text(value: float, start: float, format: int) -> String:
	var sec := value + 1e-9
	match format:
		1, 2, 3:
			return _padded(int(sec), format + 1)
		4:
			sec = fposmod(sec, 6000.0)
			return "%s:%s" % [_padded(int(sec / 60.0), 2), _padded(int(fmod(sec, 60.0)), 2)]
		5:
			sec = fposmod(sec, 6000.0)
			return "%s:%s.%s" % [_padded(int(sec / 60.0), 2), _padded(int(fmod(sec, 60.0)), 2), _padded(int(fmod(sec * 100.0, 100.0)), 2)]
		6, 7:
			sec += start * 9.0
			sec = fposmod(sec, 86400.0) if sec < 0.0 else fposmod(sec, 360000.0)
			var clock := "%s:%s:%s" % [_padded(int(sec / 3600.0), 2), _padded(int(fmod(sec / 60.0, 60.0)), 2), _padded(int(fmod(sec, 60.0)), 2)]
			return clock + ("." + _padded(int(fmod(sec * 100.0, 100.0)), 2) if format == 7 else "")
	return str(int(sec))


# 桁をそろえる（C の %0Nd と同じく、符号も桁に数える）。
static func _padded(number: int, width: int) -> String:
	var digits := str(absi(number))
	var sign := "-" if number < 0 else ""
	while sign.length() + digits.length() < width:
		digits = "0" + digits
	return sign + digits


static func handles(track: Dictionary) -> bool:
	var source: Variant = track.get("frame_source")
	return source is Dictionary and str(source.get("type")) in TYPES


# 物を図形にして、図形に掛けるフィルタ効果と配置の段を物のフィルタの並びの先頭に足す。
# 返すのは描く層の並び {"figure", "pose"（物の値に重ねる値）, "effects"（フィルタの並び）}。1つ目は物そのものに使い、
# 2つ目からは（雲・水面の重ねた層）採時が同じ物の写しとして後ろに足す。age・length は秒、seed は物ごとの乱数の種。
# position_at は物の帯の時刻（秒）→ その時の位置（舞台の点）。ライン(移動軌跡)が通った道をたどるのに使う。
# fps はシーンのフレームレート（コマで数える所は AviUtl2 と同じくシーンのコマで数える）。
static func prepare(track: Dictionary, pose: Dictionary, age: float, length: float, seed: int,
		position_at := Callable(), fps := FPS) -> Array:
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
			var size := _v(values, "custom_rain_length") * (SCREEN.y * absf(_v(values, "custom_rain_speed")) / fps + 1.0)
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
		"custom_lens":
			layers.append_array(_lens_layers(values, options, tint, pose, age, fps))
		"custom_flare":
			layers.append_array(_flare_layers(values, tint, pose, age, fps))
		"custom_wave":
			# 音声波形表示：音の今の所の大きさを列ごとの棒にした絵を作り、そのまま置く。
			var size := Vector2(_v(values, "custom_wave_width"), _v(values, "custom_wave_height"))
			var columns := int(_v(values, "custom_wave_res_x"))
			columns = clampi(columns if columns > 0 else int(size.x), 1, Wave.MAX_COLUMNS)
			var spectrum := bool(options.get("スペクトラム表示", false))
			var path := String(options.get("ファイル", ""))
			if not path.is_empty() and not path.contains("://") and not path.is_absolute_path():
				path = "res://" + path
			var at := _v(values, "custom_wave_position") + age * _v(values, "custom_wave_speed") / 100.0
			var heard := Wave.levels(path, at, columns, spectrum) if not path.is_empty() else PackedFloat32Array()
			for i in heard.size():
				heard[i] = clampf(heard[i] * _v(values, "custom_wave_volume") / 100.0, 0.0, 1.0)
			var layer := _layer("四角形", 0.0, tint, [])
			layer.figure = {"type": "四角形", "rounded": false, "wave": {"levels": heard, "size": size,
				"rows": int(_v(values, "custom_wave_res_y")), "gap": Vector2(_v(values, "custom_wave_gap_x"), _v(values, "custom_wave_gap_y")),
				"spectrum": spectrum, "mirror": bool(options.get("ミラー表示", false))}}
			layer.placement = {"part": "plain"}
			layers.append(layer)
		"custom_debris":
			layers.append(_debris_layer(values, options, tint, age))
		"custom_trail":
			layers.append_array(_trail_layers(values, options, tint, age, length, position_at, fps))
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


# 光の芯：ぼかした丸を、倍・倍に広げながら半分ずつ薄くして5回重ねる。
static func _core_layer(size: float, tint: Color, reach: float) -> Dictionary:
	var layer := _layer("円", size, tint, [_filter("ぼかし", {"filter_11_01": size / 2.5})])
	layer.placement = {"part": "core", "reach": reach}
	return layer


# 光芒：縦の筋（ノイズ）の上を切って極座標変換で放射状にする。
static func _streak_layer(size: float, tint: Color, count: float, speed: float, reach: float, strength: float) -> Dictionary:
	# 筋は縦にまっすぐ（周期Y 0）なので、縦に流すだけでは形が変わらない。光芒変化速度で模様そのものも変える。
	var noise := _filter("ノイズ", {"filter_30_03": -speed, "filter_30_04": speed * 10.0, "filter_30_05": 50.0, "filter_30_06": 0.0,
		"filter_30_08": 100.0 - count})
	noise.filter_options["ノイズの種類"] = "Type3"
	var layer := _layer("四角形", size, tint, [noise, _filter("境界ぼかし", {"effect_16_01": size, "effect_16_02": -100.0}),
		_filter("クリッピング", {"filter_07_01": size / 2.5}), _filter("極座標変換", {})])
	layer.placement = {"part": "streak", "reach": reach, "strength": strength}
	return layer


# 点滅：コマごとの決まった乱数で、光芒・虹輪・光輪の明るさを揺らす（点滅 0 なら揺れない）。
static func _blink(blink: float, age: float, seed: int, fps := FPS) -> float:
	return clampf(rand(0, 100, seed, floori(age * fps + 1e-6)) / 100.0 + 1.0 - blink, 0.0, 1.0)


# レンズフレア：光の芯・光芒・虹輪・光輪の4層。どれも加算で重ねる（光輪ｽｸﾘｰﾝ合成なら虹輪と光輪はスクリーン）。
static func _lens_layers(values: Dictionary, options: Dictionary, tint: Color, pose: Dictionary, age: float, fps := FPS) -> Array:
	var size := _v(values, "custom_lens_size")
	var bright := maxf(float(pose.get("opacity", 1.0)) * 1.5 - 0.5, 0.0)
	var flicker := _blink(_v(values, "custom_lens_blink"), age, 0, fps)
	var glow := _v(values, "custom_lens_zoom")
	var result := [_core_layer(size / 5.0 * glow * bright, tint, size / 5.0 * glow * bright)]
	if _v(values, "custom_lens_count") > 0.0:
		var streak := size * 2.0 * glow * _v(values, "custom_lens_length")
		result.append(_streak_layer(streak, tint, _v(values, "custom_lens_count"), _v(values, "custom_lens_speed"),
			streak * bright / 2.5, flicker * _v(values, "custom_lens_intensity")))
	var over := "screen" if bool(options.get("光輪ｽｸﾘｰﾝ合成", false)) else "add"
	var direction := Vector2(_v(values, "custom_lens_x"), _v(values, "custom_lens_y"))
	if _v(values, "custom_lens_ring_count") >= 1.0:
		# 虹輪：縦に青→緑→赤の帯を作り、方向の途中に輪として巻く。
		var ring := size * 0.66
		var noise := _filter("ノイズ", {"filter_30_01": 80.0, "filter_30_05": 14.48, "filter_30_06": 0.0})
		noise.filter_options["ノイズの種類"] = "Type4"
		var blue := _filter("グラデーション", {"filter_01_03": -ring / 9.0, "filter_01_06": ring / 2.0})
		blue.filter_options["開始色"] = "2020ff"
		blue.filter_options["終了色"] = ""
		var red := _filter("グラデーション", {"filter_01_03": ring / 6.0, "filter_01_06": ring / 2.0})
		red.filter_options["開始色"] = ""
		red.filter_options["終了色"] = "ff2020"
		var soft := _filter("ぼかし", {"filter_11_01": ring / 24.0})
		soft.filter_options["サイズ固定"] = true
		var layer := _layer("四角形", ring, Color8(0x20, 0xff, 0x20), [noise, blue, red,
			_filter("境界ぼかし", {"effect_16_01": ring / 2.0, "effect_16_02": -100.0}), soft])
		layer.placement = {"part": "ring", "direction": direction, "size": size, "count": int(_v(values, "custom_lens_ring_count")),
			"zoom": _v(values, "custom_lens_ring_zoom"), "open": _v(values, "custom_lens_ring_open"),
			"strength": _v(values, "custom_lens_ring_strength") * flicker}
		layer.blend = over
		result.append(layer)
	# 光輪：方向に沿って、色と大きさの違う形を並べる。
	var shape := String(options.get("形状", "円"))
	var halo := _layer(shape if shape in ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"] else "円",
		size * 2.0 / 14.0 + 1.0, Color.WHITE, [])
	halo.placement = {"part": "halo", "direction": direction, "size": size * 2.0, "zoom": _v(values, "custom_lens_halo_scale") / 2.0,
		"strength": _v(values, "custom_lens_halo_strength") * flicker, "round": shape == "円",
		"turn": _v(values, "custom_lens_rotation")}
	halo.blend = over
	result.append(halo)
	for layer: Dictionary in result:
		if not layer.has("blend"):
			layer.blend = "add"
	return result


# フレア：光の芯・光芒・水平光芒の3層を加算で重ねる。
static func _flare_layers(values: Dictionary, tint: Color, pose: Dictionary, age: float, fps := FPS) -> Array:
	var size := _v(values, "custom_flare_size")
	var bright := maxf(float(pose.get("opacity", 1.0)) * 1.5 - 0.5, 0.0)
	var flicker := _blink(_v(values, "custom_flare_blink"), age, 0, fps)
	var result := [_core_layer(size / 5.0, tint, size / 5.0 * bright)]
	if _v(values, "custom_flare_count") > 0.0:
		var streak := size * 2.0 * _v(values, "custom_flare_length") / 100.0
		result.append(_streak_layer(streak, tint, _v(values, "custom_flare_count"), _v(values, "custom_flare_speed"),
			streak / 2.5 * bright, flicker * _v(values, "custom_flare_intensity")))
	if _v(values, "custom_flare_horizontal") > 0.0:
		var band := size * _v(values, "custom_flare_height") / 4.0 * bright
		var layer := _layer("円", band, tint, [_filter("ぼかし", {"filter_11_01": band / 2.5})])
		layer.placement = {"part": "band", "reach": band, "length": _v(values, "custom_flare_horizontal"),
			"lines": int(_v(values, "custom_flare_lines")), "strength": flicker}
		result.append(layer)
	for layer: Dictionary in result:
		layer.blend = "add"
	return result


# ランダム小物配置(カメラ制御)：奥行きのある広い範囲に小物をばらまき、ゆっくり回す。
static func _debris_layer(values: Dictionary, options: Dictionary, tint: Color, age: float) -> Dictionary:
	var shapes: Array = Fields.CHOICES["custom_debris/形状"]
	var mode := maxi(shapes.find(String(options.get("形状", "球形"))), 0)
	var size := _v(values, "custom_debris_size")
	var layer: Dictionary
	match mode:
		1, 2, 3:
			layer = _layer(["", "三角形", "四角形", "星型"][mode], size, tint, [])
		4:
			layer = _layer("四角形", size, tint, [])
		5, 6:
			# 立方体・ひし形は面を一色で塗るので、1 画素の四角を面に貼る。
			layer = _layer("四角形", 1.0, tint, [])
		_:
			layer = _layer("円", size, tint, [_filter("凸エッジ", {"effect_26_01": size / 2.0, "effect_26_02": 0.8})])
	layer.placement = {"part": "debris", "mode": mode, "count": int(_v(values, "custom_debris_count")),
		"range": _v(values, "custom_debris_range") / 1000.0, "size": size, "spin": _v(values, "custom_debris_spin") * age / 10000.0,
		"colorful": bool(options.get("ランダム色", false))}
	return layer


# ライン(移動軌跡)：物が通った道に丸を一定の間隔で押して線にし、今の位置に動く向きへ向けた先端の形を置く。
static func _trail_layers(values: Dictionary, options: Dictionary, tint: Color, age: float, length: float,
		position_at: Callable, fps := FPS) -> Array:
	if not position_at.is_valid():
		return []
	var width := _v(values, "custom_trail_width")
	var half := width / 2.0
	var step := maxf(maxf(half * _v(values, "custom_trail_interval") / 50.0, _v(values, "custom_trail_minimum")), 1.0)
	var here: Vector2 = position_at.call(age)
	# 0 秒から1コマずつ位置をたどり、通った長さ step ごとに丸を置く。固定速度なら長さから時刻を決める。
	var fixed := _v(values, "custom_trail_speed")
	var until := length if fixed > 0.0 else age
	var reach := age * fps * fixed if fixed > 0.0 else INF
	var stamps := PackedVector2Array()
	var last: Vector2 = position_at.call(0.0)
	var travelled := 0.0
	var left := 0.0
	var tip := here
	var tip_time := age
	var frame := 0
	stamps.append(last - here)
	while float(frame) / fps < until:
		frame += 1
		var t := minf(float(frame) / fps, until)
		var next: Vector2 = position_at.call(t)
		var segment := next.distance_to(last)
		var walked := 0.0
		while segment > 0.0 and left + (segment - walked) >= step:
			walked += step - left
			left = 0.0
			if travelled + walked > reach:
				break
			stamps.append(last.lerp(next, walked / segment) - here)
		left += segment - walked
		travelled += segment
		if travelled >= reach:
			tip = last.lerp(next, clampf(1.0 - (travelled - reach) / segment, 0.0, 1.0)) if segment > 0.0 else next
			tip_time = t
			break
		tip = next
		tip_time = t
		last = next
	var trail := _layer("円", width, tint, [])
	trail.placement = {"part": "trail", "stamps": stamps, "end": tip - here, "main": _v(values, "custom_trail_main") / 100.0,
		"helper": _v(values, "custom_trail_helper") / 100.0}
	var result := [trail]
	var head := _v(values, "custom_trail_tip")
	if head > 0.0:
		# 先端の向き：今の時刻の前後で、16 画素以上離れるまで広げた2点の向き。
		var heading := 0.0
		var back := tip_time
		var ahead := tip_time
		while back > 0.0 or ahead < length:
			back = maxf(back - 0.5 / fps, 0.0)
			ahead = minf(ahead + 0.5 / fps, length)
			var gap: Vector2 = position_at.call(back) - position_at.call(ahead)
			if gap.length() >= 16.0:
				heading = atan2(gap.x, gap.y)
				break
		heading += deg_to_rad(_v(values, "custom_trail_angle"))
		var shape := String(options.get("先端図形", "三角形"))
		var layer := _layer(shape if shape in ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"] else "三角形",
			head, tint, [])
		layer.placement = {"part": "tip", "at": tip - here, "heading": heading, "shift": (_v(values, "custom_trail_offset") - 50.0) / 100.0}
		result.append(layer)
	return result


static func _layer(shape: String, size: float, tint: Color, effects: Array) -> Dictionary:
	return {"figure": {"type": shape, "rounded": false}, "effects": effects,
		"pose": {"figure_size": size, "figure_ratio": 0.0, "figure_line": 4000.0, "color": tint}}


# 多角形の頂点（物の中心が原点）。固定サイズがあれば正多角形、無ければ座標の欄の点。縦横比で縦か横を縮める。
# 座標の欄の点が頂点数に足りないときは、欄の点のいちばん遠い距離を半径にした正多角形にする（頂点数が効くように）。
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
		if numbers.size() / 2 >= count:
			for i in count:
				points.append(Vector2(numbers[i * 2], numbers[i * 2 + 1]))
		else:
			var radius := 0.0
			for i in numbers.size() / 2:
				radius = maxf(radius, Vector2(numbers[i * 2], numbers[i * 2 + 1]).length())
			if radius <= 0.0:
				radius = 150.0
			for i in count:
				var angle := TAU * i / count + (PI / 4.0 if count == 4 else 0.0)
				points.append(Vector2(sin(angle), -cos(angle)) * radius)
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
	# 水面の波紋は遠くの中心から来る長い波なので、始めから水面いっぱいに広がっている（広がる先頭を待たない）。
	waves.ripple_filled = true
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
	match String(item.get("part", "")):
		"core":
			# 絵の全体を、一辺 reach×2 から倍ずつ広げた四角に貼る。
			var reach := float(item.get("reach", 0.0))
			var alpha := 1.0
			for k in 5:
				result.append({"quad": _square(Vector2.ZERO, reach), "alpha": alpha})
				reach *= 2.0
				alpha /= 2.0
			return result
		"streak":
			return [{"quad": _square(Vector2.ZERO, float(item.get("reach", 0.0))), "alpha": float(item.get("strength", 1.0))}]
		"band":
			var reach := float(item.get("reach", 0.0))
			var length := float(item.get("length", 0.0))
			var lines := maxi(int(item.get("lines", 1)), 1)
			for j in range(1, lines + 1):
				var across := Vector2(0.0, reach)
				var along := Vector2(length, 0.0)
				if lines > 1:
					var turn := PI * j / lines
					across = Vector2(cos(turn), sin(turn)) * reach
					along = Vector2(-sin(turn), cos(turn)) * length
				var alpha := float(item.get("strength", 1.0))
				for i in 3:
					result.append({"quad": [-across - along, across - along, across + along, -across + along], "alpha": alpha})
					alpha /= 2.0
					across *= 2.0
			return result
		"ring":
			var direction: Vector2 = item.get("direction", Vector2.ZERO)
			var count := int(item.get("count", 1))
			var flare_size := float(item.get("size", 0.0))
			var steps := 40
			for i in range(1, count + 1):
				var share := float(i) / (count + 1)
				var inner_at := direction * share
				var inner := flare_size * share * float(item.get("zoom", 1.0))
				var outer_at := direction * share * 1.2
				var outer := flare_size * share * 1.2 * float(item.get("zoom", 1.0)) * float(item.get("open", 1.0))
				for j in steps:
					var a0 := TAU * j / steps
					var a1 := TAU * (j + 1) / steps
					result.append({"quad": [inner_at + Vector2(sin(a0), cos(a0)) * inner, inner_at + Vector2(sin(a1), cos(a1)) * inner,
						outer_at + Vector2(sin(a1), cos(a1)) * outer, outer_at + Vector2(sin(a0), cos(a0)) * outer],
						"alpha": float(item.get("strength", 1.0))})
			return result
		"plain":
			return [{"at": Vector3.ZERO, "zoom": 1.0, "alpha": 1.0, "angle": 0.0}]
		"debris":
			return _debris(item, size)
		"trail":
			var stamps: PackedVector2Array = item.get("stamps", PackedVector2Array())
			var main := float(item.get("main", 1.0))
			var helper := float(item.get("helper", 0.0))
			var half := size.x / 2.0
			var points: Array = Array(stamps)
			points.append(item.get("end", Vector2.ZERO))
			for k in stamps.size():
				var a: Vector2 = points[k]
				var b: Vector2 = points[k + 1]
				if main > 0.0:
					result.append({"quad": _square(a, half * main), "alpha": 1.0})
				if helper > 0.0 and a != b:
					# 補助描画：次の点までを、絵の真ん中の横一列で塗った帯でつなぐ。
					var side := (b - a).normalized().orthogonal() * half * helper
					result.append({"quad": [a - side, a + side, b + side, b - side], "alpha": 1.0,
						"image": [Vector2(0, 0.5), Vector2(1, 0.5), Vector2(1, 0.5), Vector2(0, 0.5)]})
			result.append({"quad": _square(item.get("end", Vector2.ZERO), half), "alpha": 1.0})
			return result
		"tip":
			var heading := float(item.get("heading", 0.0))
			var along := Vector2(sin(heading), cos(heading))
			var at: Vector2 = item.get("at", Vector2.ZERO) - along * size.y * float(item.get("shift", 0.0))
			var x_axis := Vector2(cos(heading), -sin(heading)) * size.x / 2.0
			var y_axis := Vector2(sin(heading), cos(heading)) * size.y / 2.0
			return [{"quad": [at - x_axis - y_axis, at + x_axis - y_axis, at + x_axis + y_axis, at - x_axis + y_axis], "alpha": 1.0}]
		"halo":
			var direction: Vector2 = item.get("direction", Vector2.ZERO)
			var flare_size := float(item.get("size", 1.0))
			var squash := 0.0
			var turn := float(item.get("turn", 0.0))
			if bool(item.get("round", false)):
				squash = minf(0.5, direction.length() * 5.0 / (100.0 * flare_size))
				turn = rad_to_deg(atan2(direction.x, -direction.y))
			for halo: Array in HALOS:
				var scale := float(halo[1])
				var alpha := minf(16.0 / scale + 0.2, 1.0) * float(item.get("strength", 1.0))
				var hue := float(halo[2])
				var tint := Color8(127 + (int((hue - 1.0) * 128.0) if hue > 1.0 else 0),
					127 + int((1.0 - absf(hue - 1.0)) * 128.0), 127 + (int((1.0 - hue) * 128.0) if hue < 1.0 else 0))
				result.append({"at": Vector3(direction.x * float(halo[0]) / 100.0, direction.y * float(halo[0]) / 100.0, 0.0),
					"zoom": scale * float(item.get("zoom", 0.5)) * 0.145, "alpha": alpha, "angle": turn, "squash": squash, "tint": tint})
			return result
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
		if spot.has("quad"):
			# 絵の全体（image があればその割合の所）を、4つの点（物の中心から）の四角に貼る。
			var drawn := PackedVector2Array()
			for point: Vector2 in spot.quad:
				drawn.append(basis * (point + middle))
			var picked := uvs
			if spot.has("image"):
				picked = PackedVector2Array()
				for share: Vector2 in spot.image:
					picked.append(basis * (rect.position + rect.size * share) / surface)
			var shade := clampf(float(spot.alpha), 0.0, 1.0)
			if shade > 0.0:
				result.append({"source": "after", "points": drawn, "uvs": picked, "color": Color(1, 1, 1, shade)})
			continue
		if spot.has("faces"):
			# 立体の面（4つの 3D の点）を遠近を付けて描く。裏を向いた面は描かない（cull）。
			var tint: Color = spot.get("tint", Color.WHITE)
			for face: Array in spot.faces:
				var drawn := PackedVector2Array()
				var behind := false
				for point: Vector3 in face:
					if DISTANCE + point.z <= 8.0:
						behind = true
						break
					drawn.append(basis * (Vector2(point.x, point.y) * DISTANCE / (DISTANCE + point.z) + middle))
				if behind:
					continue
				if bool(spot.get("cull", false)):
					var area := 0.0
					for k in 4:
						area += drawn[k].cross(drawn[(k + 1) % 4])
					if area * basis.determinant() >= 0.0:
						continue
				result.append({"source": "after", "points": drawn, "uvs": uvs, "color": Color(tint.r, tint.g, tint.b, 1.0)})
			continue
		var alpha := clampf(float(spot.alpha), 0.0, 1.0)
		var at: Vector3 = spot.at
		if alpha <= 0.0 or DISTANCE + at.z <= 1.0:
			continue
		var depth := DISTANCE / (DISTANCE + at.z)
		var squash := float(spot.get("squash", 0.0))
		var turn := Transform2D(deg_to_rad(float(spot.angle)), Vector2(1.0, 1.0 - squash) * float(spot.zoom) * depth, 0.0,
			Vector2(at.x, at.y) * depth + middle)
		var points := PackedVector2Array()
		for corner: Vector2 in corners:
			points.append(basis * (turn * (corner - middle)))
		var tint: Color = spot.get("tint", Color.WHITE)
		result.append({"source": "after", "points": points, "uvs": uvs, "color": Color(tint.r, tint.g, tint.b, alpha)})
	return result


static func _v(values: Dictionary, key: String) -> float:
	return float(values.get(key, 0.0))


# ランダム小物配置の小物。形ごとに、3D に回した面（faces）か、カメラに向いた丸（at）を作る。
static func _debris(item: Dictionary, size: Vector2) -> Array:
	var result := []
	var mode := int(item.get("mode", 0))
	var reach := float(item.get("range", 4.0))
	var spin := float(item.get("spin", 0.0))
	var half := float(item.get("size", 20.0)) / 2.0
	for i in range(int(item.get("count", 0)) + 1):
		var spot := Vector3(rand(-1000, 1000, i, 0), rand(-1000, 1000, i, 1), rand(-1000, 1000, i, 2))
		var tint := Color.WHITE
		if bool(item.get("colorful", false)):
			var c := (rand(0, 100, i, 0) - 50.0) / 100.0
			tint = Color(sin(PI * c) if c > 0.0 else 0.0, cos(PI * c), sin(-PI * c) if c < 0.0 else 0.0)
		if mode == 0:
			result.append({"at": spot * reach, "zoom": 1.0, "alpha": 1.0, "angle": 0.0, "tint": tint})
			continue
		var turn := Vector3(fposmod(spot.x + rand(0, 10000, i, 3) * spin, 360.0), fposmod(spot.y + rand(0, 10000, i, 4) * spin, 360.0),
			fposmod(spot.z + rand(0, 10000, i, 5) * spin, 360.0))
		if mode == 6:
			turn.x = fposmod(spot.x, 360.0)
			turn.y = fposmod(spot.y, 360.0)
		var spin_basis := Basis(Vector3.FORWARD, deg_to_rad(turn.z)) * Basis(Vector3.UP, deg_to_rad(turn.y)) \
			* Basis(Vector3.RIGHT, deg_to_rad(turn.x))
		var shapes := []
		var cull := false
		match mode:
			1, 2, 3:
				var w := size / 2.0
				shapes = [[Vector3(-w.x, -w.y, 0), Vector3(w.x, -w.y, 0), Vector3(w.x, w.y, 0), Vector3(-w.x, w.y, 0)]]
			4:
				var w := size / 2.0
				var s := [rand(1, 100, i, 6) / 100.0, rand(1, 100, i, 7) / 100.0, rand(1, 100, i, 8) / 100.0, rand(1, 100, i, 9) / 100.0]
				shapes = [[Vector3(-w.x, -w.y, 0) * s[0], Vector3(w.x, -w.y, 0) * s[1], Vector3(w.x, w.y, 0) * s[2], Vector3(-w.x, w.y, 0) * s[3]]]
			5:
				var r := half
				cull = true
				shapes = [[Vector3(-r, -r, -r), Vector3(r, -r, -r), Vector3(r, r, -r), Vector3(-r, r, -r)],
					[Vector3(-r, r, r), Vector3(r, r, r), Vector3(r, -r, r), Vector3(-r, -r, r)],
					[Vector3(r, -r, -r), Vector3(r, -r, r), Vector3(r, r, r), Vector3(r, r, -r)],
					[Vector3(-r, -r, r), Vector3(-r, -r, -r), Vector3(-r, r, -r), Vector3(-r, r, r)],
					[Vector3(-r, -r, -r), Vector3(-r, -r, r), Vector3(r, -r, r), Vector3(r, -r, -r)],
					[Vector3(-r, r, r), Vector3(-r, r, -r), Vector3(r, r, -r), Vector3(r, r, r)]]
			6:
				var r := half / 2.0
				var tall := r * 4.0
				cull = true
				for pair: Array in [[Vector3(r, -r, 0), Vector3(-r, -r, 0), 1.0], [Vector3(-r, r, 0), Vector3(r, r, 0), 1.0],
						[Vector3(-r, -r, 0), Vector3(-r, r, 0), 1.0], [Vector3(r, r, 0), Vector3(r, -r, 0), 1.0],
						[Vector3(-r, -r, 0), Vector3(r, -r, 0), -1.0], [Vector3(r, r, 0), Vector3(-r, r, 0), -1.0],
						[Vector3(-r, r, 0), Vector3(-r, -r, 0), -1.0], [Vector3(r, -r, 0), Vector3(r, r, 0), -1.0]]:
					var peak := Vector3(0, 0, tall * float(pair[2]))
					shapes.append([pair[0], pair[1], peak, peak])
		var faces := []
		for shape: Array in shapes:
			var face := []
			for point: Vector3 in shape:
				face.append(spin_basis * point + spot * reach)
			faces.append(face)
		result.append({"faces": faces, "cull": cull, "tint": tint})
	return result


# 中心 center、半分の幅 reach の四角の4つの点（左上から右回り）。
static func _square(center: Vector2, reach: float) -> Array:
	return [center + Vector2(-reach, -reach), center + Vector2(reach, -reach), center + Vector2(reach, reach),
		center + Vector2(-reach, reach)]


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
