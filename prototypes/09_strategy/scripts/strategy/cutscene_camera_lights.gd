# カメラ制御の光源（AviUtl2 の 平行光源・スポット光源・点光源・環境光・ライトブルーム・材質設定(カメラ制御)）。
# カメラ制御に付けた光源の効果を集め（gather）、カメラ制御の対象の物（立ち絵・画像・図形）に
# 「光の当たり方を掛ける段」を足す（attach）。段は物のフィルタ効果の最後に入り、描画面の画素ごとに
# 3D の位置と面の向きから明るさを決める（values と cutscene_object_filter_camera_light.gdshader）。
# AviUtl2 の式は本体の中にあり分からないので、次の考え方で作った推定：
# ・明るさ 100 で元の色の 1 倍。既定（環境光 50 ＋ 正面からの光 50）で元の絵のままになる。
# ・環境光を付けずに光源を付けたときは、環境光 50 が自動で付く（AviUtl2 の説明書きのとおり）。
# ・面は両面とも光る（カメラ側を向いた面として計算する）。
# ・影を付ける（平行光源・スポット光源）：同じカメラ制御の、光の当たる他の物が光をさえぎる所は、その光が届かない。
#   さえぎる物の形は、その物の絵（フィルタ効果を掛ける前）の透明度で決める。影の範囲と平行光源の傾きは使わない。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const Filters := preload("cutscene_filter_objects.gd")
# 物のフィルタの並びに足す、光の当たり方の段の名前（メニューには出ない内部の名前）。
const PASS_TITLE := "光源(カメラ制御)"
const LIGHT_TITLES := ["平行光源(カメラ制御)", "スポット光源(カメラ制御)", "点光源(カメラ制御)", "環境光(カメラ制御)"]
const BLOOM_TITLE := "ライトブルーム(カメラ制御)"
const MATERIAL_TITLE := "材質設定(カメラ制御)"
# AviUtl2 の光源の数の上限。
const MAX_LIGHTS := 10
# 光の種類（シェーダーと同じ番号）。
const DIRECTIONAL := 0
const POINT := 1
const SPOT := 2
const STAGE := Vector2(1920, 1080)
# 減衰の距離の基準（カメラの標準の距離）。
const DECAY_DISTANCE := 1024.0
# 環境光を付けなかったときに自動で付く明るさ。
const AUTO_AMBIENT := 50.0
# 光が当たる物の種類（フィルタ効果を掛けられる物）。
const LIT_KINDS := ["portrait", "frame_clip"]
# 1つの物に影を落とせる、他の物の数。
const MAX_OCCLUDERS := 8


# カメラ制御の帯 track に付いた光源を集める。光源も環境光も無ければ空。
static func gather(track: Dictionary) -> Dictionary:
	var items: Variant = track.get("attached_effects", [])
	if not items is Array:
		return {}
	var lights := []
	var ambient := Vector3.ZERO
	var has_ambient := false
	var bloom := {}
	for item: Variant in items:
		if not (item is Dictionary and item.get("enabled") == true):
			continue
		var title := str(item.get("filter_name"))
		if title == BLOOM_TITLE:
			bloom = {"strength": _number(item, "effect_83_01") / 100.0, "spread": _number(item, "effect_83_02")}
			continue
		if title not in LIGHT_TITLES:
			continue
		var tint := _color(item)
		match title:
			"環境光(カメラ制御)":
				ambient += tint * _number(item, "effect_82_01") / 100.0
				has_ambient = true
			"平行光源(カメラ制御)":
				if lights.size() < MAX_LIGHTS:
					lights.append({"kind": DIRECTIONAL, "color": tint * _number(item, "effect_79_04") / 100.0,
						"direction": travel(_number(item, "effect_79_01"), _number(item, "effect_79_02")),
						"position": Vector3.ZERO, "decay": 0.0, "cone": Vector2(-2.0, -2.0), "shadow": _shadowed(item)})
			"点光源(カメラ制御)":
				if lights.size() < MAX_LIGHTS:
					lights.append({"kind": POINT, "color": tint * _number(item, "effect_81_05") / 100.0,
						"position": Vector3(_number(item, "effect_81_01"), _number(item, "effect_81_02"), _number(item, "effect_81_03")),
						"direction": Vector3(0, 0, 1), "decay": _number(item, "effect_81_06") / 100.0, "cone": Vector2(-2.0, -2.0)})
			"スポット光源(カメラ制御)":
				if lights.size() < MAX_LIGHTS:
					var at := Vector3(_number(item, "effect_80_01"), _number(item, "effect_80_02"), _number(item, "effect_80_03"))
					var aim := Vector3(_number(item, "effect_80_05"), _number(item, "effect_80_06"), _number(item, "effect_80_07")) - at
					lights.append({"kind": SPOT, "color": tint * _number(item, "effect_80_09") / 100.0, "position": at,
						"direction": aim.normalized() if aim.length() > 1e-6 else Vector3(0, 0, 1),
						"decay": _number(item, "effect_80_10") / 100.0,
						"cone": cone(_number(item, "effect_80_11"), _number(item, "effect_80_12")), "shadow": _shadowed(item)})
	if lights.is_empty() and not has_ambient:
		return {}
	if not has_ambient:
		ambient = Vector3.ONE * AUTO_AMBIENT / 100.0
	return {"lights": lights, "ambient": ambient, "bloom": bloom}


# 平行光源の光の進む向き。緯度 0・経度 0 はカメラ側（手前）から奥へまっすぐ。
# 緯度を上げると上から、経度を上げると右から当たる（向きは推定）。
static func travel(latitude: float, longitude: float) -> Vector3:
	var a := deg_to_rad(latitude)
	var b := deg_to_rad(longitude)
	return Vector3(-cos(a) * sin(b), sin(a), cos(a) * cos(b)).normalized()


# スポット光源の光の円錐。範囲は中心からの角度、ぼかしはその境目をなだらかにする幅（度）。
# 返すのは（外側の cos、内側の cos）。
static func cone(reach: float, soft: float) -> Vector2:
	var outer := clampf(reach + soft * 0.5, 0.0, 90.0)
	var inner := clampf(reach - soft * 0.5, 0.0, outer)
	if outer - inner < 0.01:
		inner = maxf(outer - 0.01, 0.0)
	return Vector2(cos(deg_to_rad(outer)), cos(deg_to_rad(inner)))


# カメラ制御の対象の物に、光の当たり方の段を足す。
# camera は CameraControl.state の値（lighting と eye を使う）。before は カメラを掛ける前の物の行列（pose.draw_transform）。
# group はカメラ制御の帯の ID（影を落とし合うのは同じカメラ制御の物だけ）。
static func attach(kind: String, track: Dictionary, pose: Dictionary, camera: Dictionary, before: Transform2D, group := "") -> void:
	var lighting: Dictionary = camera.get("lighting", {})
	if lighting.is_empty() or kind not in LIT_KINDS:
		return
	# 物の原点（足元）からカメラを掛ける前の舞台の点へ。キャンバスの描き方（cutscene_canvas の姿勢の行列）と同じ。
	var native := Transform2D(deg_to_rad(float(pose.get("rotation", 0.0))), Vector2.ONE * float(pose.get("scale", 1.0)),
		0.0, Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0))))
	var placed := before * native
	var item := {"kind": Filters.EFFECT, "enabled": true, "filter_name": PASS_TITLE, "properties": {}, "filter_options": {},
		"lighting": lighting, "placed": placed, "depth": float(pose.get("z", 0.0)),
		"normal": normal_of(pose), "eye": camera.get("eye", Vector3(0, 0, -1024)), "shine": shine_of(track), "group": group}
	var list: Variant = pose.get("object_effects", track.get("attached_effects", []))
	var effects: Array = list.duplicate() if list is Array else []
	effects.append(item)
	pose.object_effects = effects


# 物の面の向き（カメラの方を向いた向きが (0, 0, -1)）。X軸 → Y軸 → Z軸回転の順（標準描画と同じ）。
static func normal_of(pose: Dictionary) -> Vector3:
	var a := deg_to_rad(float(pose.get("rotation_x", 0.0)))
	var b := deg_to_rad(float(pose.get("rotation_y", 0.0)))
	var c := deg_to_rad(float(pose.get("rotation", 0.0)))
	var tilted := Vector3(-cos(a) * sin(b), sin(a), -cos(a) * cos(b))
	return Vector3(tilted.x * cos(c) - tilted.y * sin(c), tilted.x * sin(c) + tilted.y * cos(c), tilted.z)


# 物に付けた材質設定(カメラ制御)の光沢度（0〜1）。無ければ -1（照り返しなし）。
static func shine_of(track: Dictionary) -> float:
	var result := -1.0
	var items: Variant = track.get("attached_effects", [])
	if items is Array:
		for item: Variant in items:
			if item is Dictionary and item.get("enabled") == true and item.get("filter_name") == MATERIAL_TITLE:
				result = _number(item, "effect_84_01") / 100.0
	return result


# 段のシェーダーの値。center は物の絵の中心（物の原点から）、surface_scale は描画面の1画素あたりの舞台の画素の逆数。
static func values(item: Dictionary, center: Vector2, surface_scale: float) -> Dictionary:
	var lighting: Dictionary = item.get("lighting", {})
	var placed: Transform2D = item.get("placed", Transform2D.IDENTITY)
	# 物の画素（絵の中心が原点）→ カメラを掛ける前の舞台の点。
	var from_object := placed * Transform2D(0.0, center)
	var normal: Vector3 = item.get("normal", Vector3(0, 0, -1))
	var plane := plane_of(item)
	var kinds := PackedInt32Array()
	var shadows := PackedInt32Array()
	var colors := PackedVector3Array()
	var positions := PackedVector3Array()
	var directions := PackedVector3Array()
	var decays := PackedFloat32Array()
	var cones := PackedVector2Array()
	var lights: Array = lighting.get("lights", [])
	for i in MAX_LIGHTS:
		var light: Dictionary = lights[i] if i < lights.size() else {}
		kinds.append(int(light.get("kind", DIRECTIONAL)))
		colors.append(light.get("color", Vector3.ZERO))
		# 舞台の座標（中心が原点）のまま渡す。
		positions.append(light.get("position", Vector3.ZERO))
		directions.append(light.get("direction", Vector3(0, 0, 1)))
		decays.append(float(light.get("decay", 0.0)))
		cones.append(light.get("cone", Vector2(-2.0, -2.0)))
		shadows.append(1 if bool(light.get("shadow", false)) else 0)
	var bloom: Dictionary = lighting.get("bloom", {})
	return {"s_place_x": from_object.x, "s_place_y": from_object.y, "s_place_origin": from_object.origin,
		"s_pivot": plane.pivot, "s_depth": plane.depth,
		# 舞台の点が pivot からずれたときの奥行きの変化（面の傾き）。
		"s_slope": plane.slope,
		"s_normal": normal.normalized(), "s_eye": item.get("eye", Vector3(0, 0, -1024)),
		"s_ambient": lighting.get("ambient", Vector3.ZERO), "s_shine": float(item.get("shine", -1.0)),
		"s_count": mini(lights.size(), MAX_LIGHTS), "s_kinds": kinds, "s_colors": colors, "s_positions": positions,
		"s_directions": directions, "s_decays": decays, "s_cones": cones, "s_shadows": shadows,
		"s_bloom": float(bloom.get("strength", 0.0)), "s_bloom_reach": float(bloom.get("spread", 0.0)) * surface_scale,
		"s_mid": STAGE * 0.5}


# フィルタの並びの中の、光を当てる段（無ければ空）。
static func item_of(items: Array) -> Dictionary:
	for item: Variant in items:
		if item is Dictionary and item.get("filter_name") == PASS_TITLE:
			return item
	return {}


# 影を付ける光があるか。
static func casts_shadow(item: Dictionary) -> bool:
	for light: Dictionary in item.get("lighting", {}).get("lights", []):
		if bool(light.get("shadow", false)):
			return true
	return false


# 物の面：pivot（カメラ前の舞台の点）での奥行き depth と、舞台の点がずれたときの奥行きの変化 slope。
static func plane_of(item: Dictionary) -> Dictionary:
	var placed: Transform2D = item.get("placed", Transform2D.IDENTITY)
	var normal: Vector3 = item.get("normal", Vector3(0, 0, -1))
	var depth_axis := normal.z if absf(normal.z) >= 0.05 else (0.05 if normal.z >= 0.0 else -0.05)
	return {"pivot": placed * Vector2.ZERO, "depth": float(item.get("depth", 0.0)),
		"slope": Vector2(-normal.x / depth_axis, -normal.y / depth_axis)}


# 影を落とす物の値（シェーダーの s_occluder_〜 の1つ分）。to_surface は カメラ前の舞台の点 → その物の絵の uv。
static func occluder(item: Dictionary, to_surface: Transform2D) -> Dictionary:
	var plane := plane_of(item)
	return {"x": to_surface.x, "y": to_surface.y, "origin": to_surface.origin, "pivot": plane.pivot, "depth": plane.depth,
		"slope": plane.slope}


# 物の光を当てる段の値のうち、影を落とす他の物の分。list は occluder の値と絵（"texture"）。
static func occluder_values(list: Array) -> Dictionary:
	var xs := PackedVector2Array()
	var ys := PackedVector2Array()
	var origins := PackedVector2Array()
	var pivots := PackedVector2Array()
	var depths := PackedFloat32Array()
	var slopes := PackedVector2Array()
	var textures: Array[Texture2D] = []
	for i in MAX_OCCLUDERS:
		var entry: Dictionary = list[i] if i < list.size() else {}
		xs.append(entry.get("x", Vector2.ZERO))
		ys.append(entry.get("y", Vector2.ZERO))
		origins.append(entry.get("origin", Vector2.ZERO))
		pivots.append(entry.get("pivot", Vector2.ZERO))
		depths.append(float(entry.get("depth", 0.0)))
		slopes.append(entry.get("slope", Vector2.ZERO))
		textures.append(entry.get("texture") if entry.get("texture") is Texture2D else null)
	return {"s_occluder_count": mini(list.size(), MAX_OCCLUDERS), "s_occluder_x": xs, "s_occluder_y": ys,
		"s_occluder_origin": origins, "s_occluder_pivot": pivots, "s_occluder_depth": depths, "s_occluder_slope": slopes,
		"s_occluders": textures}


# 1点の明るさの倍率（シェーダーと同じ計算。影は入れない。確かめと下見の数字用）。point は カメラを掛ける前の舞台の点。
static func shade(item: Dictionary, point: Vector2) -> Vector3:
	var lighting: Dictionary = item.get("lighting", {})
	var placed: Transform2D = item.get("placed", Transform2D.IDENTITY)
	var normal: Vector3 = (item.get("normal", Vector3(0, 0, -1)) as Vector3).normalized()
	var depth_axis := normal.z if absf(normal.z) >= 0.05 else (0.05 if normal.z >= 0.0 else -0.05)
	var pivot := placed * Vector2.ZERO
	var slope := Vector2(-normal.x / depth_axis, -normal.y / depth_axis)
	var world := Vector3(point.x - STAGE.x * 0.5, point.y - STAGE.y * 0.5, float(item.get("depth", 0.0)) + slope.dot(point - pivot))
	var eye: Vector3 = item.get("eye", Vector3(0, 0, -1024))
	if normal.dot(eye - world) < 0.0:
		normal = -normal
	var total: Vector3 = lighting.get("ambient", Vector3.ZERO)
	for light: Dictionary in lighting.get("lights", []):
		var toward := -(light.direction as Vector3)
		var gain := 1.0
		if int(light.kind) != DIRECTIONAL:
			var reach: Vector3 = (light.position as Vector3) - world
			var distance := reach.length()
			toward = reach / maxf(distance, 1e-6)
			gain = 1.0 / (1.0 + float(light.decay) * 10.0 * pow(distance / DECAY_DISTANCE, 2.0))
			if int(light.kind) == SPOT:
				var cone_of: Vector2 = light.cone
				gain *= smoothstep(cone_of.x, cone_of.y, (light.direction as Vector3).dot(-toward))
		total += (light.color as Vector3) * maxf(normal.dot(toward), 0.0) * gain
	return total


static func _shadowed(item: Dictionary) -> bool:
	var options: Variant = item.get("filter_options", {})
	var value: Variant = options.get("影を付ける", true) if options is Dictionary else true
	return value if value is bool else true


static func _number(item: Dictionary, key: String) -> float:
	var spec: Array = Fields.NUMBERS[key]
	var value: Variant = item.get("properties", {}).get(key)
	if (value is float or value is int) and is_finite(value):
		return clampf(float(value), float(spec[1]), float(spec[2]))
	return float(spec[4])


static func _color(item: Dictionary) -> Vector3:
	var options: Variant = item.get("filter_options", {})
	var text := str(options.get("色", "ffffff")) if options is Dictionary else "ffffff"
	var hex := text.trim_prefix("#")
	if hex.length() != 6 or not hex.is_valid_hex_number():
		return Vector3.ONE
	var tint := Color.html("#" + hex)
	return Vector3(tint.r, tint.g, tint.b)
