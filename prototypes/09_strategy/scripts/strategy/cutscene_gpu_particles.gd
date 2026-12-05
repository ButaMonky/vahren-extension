# 演出の GPU の粒（作者の判断 12/5：今の粒子の帯とは別に足す）。
# 粒ごとの「生まれた場所・時刻・寿命・初速・色」を最初に1回だけ作り、今の位置は GPU が描くたびに計算する。
# set_time(t) で好きな時刻を描ける（戻しても同じ形）。
# 項目は AE の Trapcode Particular にそろえている（Projects の claude/ae-particles-research.md）。
#
# 設定の例（JSON）：
# {"behavior": "continuous", "rate": 300, "duration": 2,
#  "emitter": {"kind": "box", "width": 200, "height": 10},
#  "direction": "directional", "angle": 0, "spread": 20, "velocity": 300, "velocity_random": 30,
#  "life": 1.5, "life_random": 20, "shape": "glow", "size": 6, "size_over_life": [[0, 1], [1, 0]],
#  "color_mode": "over_life", "gradient": [[0, "#ffffff"], [0.5, "#ffb040"], [1, "#ff2000"]], "blend": 100,
#  "gravity": 300, "air_resistance": 0.5, "turbulence": {"position": 40, "scale": 1, "evolution_speed": 1},
#  "floor": {"mode": "bounce", "y": 200, "bounce": 40}}
extends Node2D

const SHADER := preload("res://shaders/cutscene_gpu_particles.gdshader")
const MAX_PARTICLES := 200000
const CURVE_WIDTH := 64
const DATA_WIDTH := 1024

const BEHAVIORS := ["continuous", "explode"]
const KINDS := ["point", "box", "ellipse", "line", "grid", "image"]
const DIRECTIONS := ["uniform", "directional", "bidirectional", "disc", "outwards", "inwards"]
const SHAPES := ["square", "circle", "sphere", "glow", "star", "sprite"]
const COLOR_MODES := ["start", "over_life", "random_gradient", "source_over_life"]
const FLOOR_MODES := ["none", "bounce", "slide", "stick", "kill"]

# 寿命の曲線の行（シェーダーと同じ並び）。
const CURVE_ROWS := {"size_over_life": 0, "opacity_over_life": 1, "velocity_over_life": 2, "gradient": 3, "random_gradient": 4,
	"blend_over_life": 5, "spin_over_life": 6}

const DEFAULTS := {
	# 発生（Emitter）
	"behavior": "continuous", "rate": 100.0, "rate_keys": [], "count": 500, "start": 0.0, "duration": 1.0,
	"emitter": {"kind": "point"}, "position_keys": [], "direction": "uniform", "angle": 0.0, "spread": 30.0,
	"velocity": 120.0, "velocity_random": 0.0, "velocity_distribution": 0.0, "velocity_from_motion": 0.0,
	"velocity_over_life": [], "periodicity_random": 0.0, "seed": 1,
	# 粒（Particle）
	"life": 1.5, "life_random": 0.0, "shape": "square", "feather": 50.0, "glow_size": 200.0, "glow_opacity": 50.0, "sprite": "",
	"size": 4.0, "size_random": 0.0, "size_over_life": [], "aspect": 1.0,
	"opacity": 100.0, "opacity_random": 0.0, "opacity_over_life": [],
	"rotation": 0.0, "rotation_random": 0.0, "spin": 0.0, "spin_random": 0.0, "spin_over_life": [],
	"color_mode": "start", "color": "#ffffffff", "color_random": 0.0, "gradient": [], "random_gradient": [], "use_source_color": true,
	"blend": 0.0, "blend_over_life": [], "stretch": 0.0,
	# 環境の力（Environment）
	"gravity": 0.0, "air_resistance": 0.0, "wind_angle": 90.0, "wind": 0.0, "drift_x": 0.0, "drift_y": 0.0,
	"turbulence": {},
	# ずらし（Displace）
	"field": {}, "spheres": [], "sphere_feather": 50.0,
	# 物理（Physics）
	"floor": {},
}
const TURBULENCE_DEFAULTS := {"position": 0.0, "spin": 0.0, "scale": 1.0, "complexity": 3, "octave_multiplier": 50.0,
	"octave_scale": 2.0, "evolution_speed": 1.0, "evolution_offset": 0.0, "offset_x": 0.0, "offset_y": 0.0, "move_with_wind": 0.0}
const FIELD_DEFAULTS := {"amount": 0.0, "scale": 1.0, "evolution_speed": 1.0, "affect_size": 0.0, "affect_opacity": 0.0}
const FLOOR_DEFAULTS := {"mode": "none", "y": 200.0, "bounce": 50.0, "bounce_random": 0.0, "friction": 10.0}
# 寿命の曲線が無い時の値。
const CURVE_DEFAULTS := {"size_over_life": 1.0, "opacity_over_life": 1.0, "velocity_over_life": 1.0, "blend_over_life": 0.0, "spin_over_life": 0.0}

var config := {}
var count := 0
var _instance: MultiMeshInstance2D
var _material: ShaderMaterial
var _wipe_material: ShaderMaterial
var _image_size := Vector2.ZERO


# 設定と（絵から出すときは）絵を渡して、粒を作る。原点（0,0）は絵の左上（絵が無いときは発生源の中心）。
func setup(settings: Dictionary, texture: Texture2D = null) -> void:
	if _instance != null:
		_instance.queue_free()
	config = merged(settings)
	var births := _make_births(texture)
	count = births.size()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _quad()
	multimesh.instance_count = count
	# 位置はシェーダーで決まるので、描く範囲を自動で測らせると（全部が原点にあるとみなされ）画面の外で消えてしまう。広く取る。
	multimesh.custom_aabb = AABB(Vector3(-100000, -100000, -1), Vector3(200000, 200000, 2))
	# 1粒 = 位置（8、使わないので動かさない）＋色（4）＋独自（4：生まれた時刻・寿命・初速 x・y）を、まとめて1回で渡す。
	# 生まれた場所は別の表（data：横 DATA_WIDTH の画像）に入れ、シェーダーが粒の番号で読む。
	# （複数描画の位置に入れると、シェーダーの後で足されるため、床や球の場の位置と比べられない）
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	var rows := maxi(1, int(ceil(float(count) / DATA_WIDTH)))
	var data := PackedFloat32Array()
	data.resize(DATA_WIDTH * rows * 4)
	for i in count:
		var b: Array = births[i]
		var o := i * 16
		buffer[o] = 1.0
		buffer[o + 5] = 1.0
		data[i * 4] = b[0].x
		data[i * 4 + 1] = b[0].y
		var c: Color = b[1]
		buffer[o + 8] = c.r
		buffer[o + 9] = c.g
		buffer[o + 10] = c.b
		buffer[o + 11] = c.a
		buffer[o + 12] = b[2]
		buffer[o + 13] = b[3]
		buffer[o + 14] = b[4].x
		buffer[o + 15] = b[4].y
	if count > 0:
		multimesh.buffer = buffer
	_instance = MultiMeshInstance2D.new()
	_instance.multimesh = multimesh
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_instance.material = _material
	add_child(_instance)
	_apply_uniforms(texture)
	var data_image := Image.create_from_data(DATA_WIDTH, rows, false, Image.FORMAT_RGBAF, data.to_byte_array())
	_material.set_shader_parameter("data", ImageTexture.create_from_image(data_image))
	_material.set_shader_parameter("data_width", DATA_WIDTH)
	set_time(0.0)


# 1粒の四角（±0.5）。頂点の位置と UV をそろえて自分で作る。
static func _quad() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# 既定値に設定を重ねる（入れ子の項目も）。
static func merged(settings: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	out.merge(settings, true)
	for pair: Array in [["turbulence", TURBULENCE_DEFAULTS], ["field", FIELD_DEFAULTS], ["floor", FLOOR_DEFAULTS]]:
		var full: Dictionary = pair[1].duplicate(true)
		full.merge(out[pair[0]] if out[pair[0]] is Dictionary else {}, true)
		out[pair[0]] = full
	var emitter: Dictionary = {"kind": "point"}
	emitter.merge(out.emitter if out.emitter is Dictionary else {}, true)
	out.emitter = emitter
	return out


func set_time(t: float) -> void:
	if _material != null:
		_material.set_shader_parameter("time", t)
	if _wipe_material != null:
		_wipe_material.set_shader_parameter("time", t)


# 切り抜き（ワイプ）と同じ時刻で絵を消していく材質。元の絵の TextureRect や Sprite2D に付けると、
# 粒が飛び出した所から絵が消える。
func wipe_material() -> ShaderMaterial:
	if _wipe_material == null:
		var shader := Shader.new()
		shader.code = WIPE_CODE
		_wipe_material = ShaderMaterial.new()
		_wipe_material.shader = shader
	var wipe: Dictionary = config.get("emitter", {}).get("wipe", {})
	var a := deg_to_rad(float(wipe.get("angle", 90.0)))
	var dir := Vector2(sin(a), -cos(a))
	_wipe_material.set_shader_parameter("dir", dir)
	_wipe_material.set_shader_parameter("span", _span(dir))
	_wipe_material.set_shader_parameter("size", _image_size)
	_wipe_material.set_shader_parameter("start", float(wipe.get("start", 0.0)))
	_wipe_material.set_shader_parameter("duration", float(wipe.get("duration", 1.0)))
	_wipe_material.set_shader_parameter("feather", float(wipe.get("feather", 0.0)))
	_wipe_material.set_shader_parameter("seed", int(config.seed))
	return _wipe_material


const WIPE_CODE := """
shader_type canvas_item;
uniform float time = 0.0;
uniform vec2 dir = vec2(1.0, 0.0);
uniform vec2 span = vec2(0.0, 1.0);
uniform vec2 size = vec2(1.0);
uniform float start = 0.0;
uniform float duration = 1.0;
uniform float feather = 0.0;
uniform int seed = 0;
float hash2(vec2 p) { return fract(sin(dot(p + float(seed), vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 p = floor(UV * size);
	float along = (dot(p, dir) - span.x) / max(span.y - span.x, 1e-4);
	float jitter = (hash2(p) - 0.5) * feather;
	float birth = start + clamp(along + jitter, 0.0, 1.0) * duration;
	vec4 c = texture(TEXTURE, UV);
	COLOR = time >= birth ? vec4(0.0) : c;
}
"""


# 絵の四隅を向き dir に投げた範囲（ワイプが始まる所と終わる所）。
func _span(dir: Vector2) -> Vector2:
	var lo := INF
	var hi := -INF
	for corner: Vector2 in [Vector2.ZERO, Vector2(_image_size.x, 0), Vector2(0, _image_size.y), _image_size]:
		lo = minf(lo, corner.dot(dir))
		hi = maxf(hi, corner.dot(dir))
	return Vector2(lo, hi)


func _apply_uniforms(texture: Texture2D) -> void:
	var m := _material
	var g := Vector2(0, float(config.gravity))
	var wa := deg_to_rad(float(config.wind_angle))
	var wind := Vector2(sin(wa), -cos(wa)) * float(config.wind)
	m.set_shader_parameter("gravity", g + wind)
	m.set_shader_parameter("drag", float(config.air_resistance))
	m.set_shader_parameter("drift", Vector2(float(config.drift_x), float(config.drift_y)))
	var t: Dictionary = config.turbulence
	m.set_shader_parameter("turb_position", float(t.position))
	m.set_shader_parameter("turb_spin", float(t.spin))
	m.set_shader_parameter("turb_scale", float(t.scale) / 100.0)
	m.set_shader_parameter("turb_complexity", clampi(int(t.complexity), 1, 8))
	m.set_shader_parameter("turb_octave_mult", float(t.octave_multiplier) / 100.0)
	m.set_shader_parameter("turb_octave_scale", float(t.octave_scale))
	m.set_shader_parameter("turb_evolution", float(t.evolution_speed))
	m.set_shader_parameter("turb_evolution_offset", float(t.evolution_offset))
	m.set_shader_parameter("turb_offset", Vector2(float(t.offset_x), float(t.offset_y)))
	# 風の加速でたまる速さの代わりに、風の強さ（px/秒²）を「流れの速さ（px/秒）」とみなして場を動かす。
	m.set_shader_parameter("turb_wind", wind * float(t.move_with_wind) / 100.0)
	var f: Dictionary = config.field
	m.set_shader_parameter("field_amount", float(f.amount))
	m.set_shader_parameter("field_scale", float(f.scale) / 100.0)
	m.set_shader_parameter("field_evolution", float(f.evolution_speed))
	m.set_shader_parameter("field_size", float(f.affect_size) / 100.0)
	m.set_shader_parameter("field_opacity", float(f.affect_opacity) / 100.0)
	var spheres: Array = config.spheres
	for i in 2:
		var s: Dictionary = spheres[i] if i < spheres.size() and spheres[i] is Dictionary else {}
		m.set_shader_parameter("sphere%d" % (i + 1), Vector4(float(s.get("x", 0)), float(s.get("y", 0)), float(s.get("radius", 0)), float(s.get("strength", 0))))
	m.set_shader_parameter("sphere_feather", float(config.sphere_feather) / 100.0)
	var fl: Dictionary = config.floor
	m.set_shader_parameter("floor_mode", maxi(FLOOR_MODES.find(fl.mode), 0))
	m.set_shader_parameter("floor_y", float(fl.y))
	m.set_shader_parameter("bounce", float(fl.bounce) / 100.0)
	m.set_shader_parameter("bounce_random", float(fl.bounce_random) / 100.0)
	m.set_shader_parameter("friction", float(fl.friction) / 100.0)

	m.set_shader_parameter("size", float(config.size))
	m.set_shader_parameter("size_random", float(config.size_random) / 100.0)
	m.set_shader_parameter("aspect", float(config.aspect))
	m.set_shader_parameter("opacity", float(config.opacity) / 100.0)
	m.set_shader_parameter("opacity_random", float(config.opacity_random) / 100.0)
	m.set_shader_parameter("rotation", float(config.rotation))
	m.set_shader_parameter("rotation_random", float(config.rotation_random))
	m.set_shader_parameter("spin", float(config.spin))
	m.set_shader_parameter("spin_random", float(config.spin_random) / 100.0)
	m.set_shader_parameter("stretch", float(config.stretch))
	m.set_shader_parameter("color_mode", maxi(COLOR_MODES.find(config.color_mode), 0))
	m.set_shader_parameter("color_random", float(config.color_random) / 100.0)
	m.set_shader_parameter("add_amount", clampf(float(config.blend) / 100.0, 0.0, 1.0))
	m.set_shader_parameter("add_over_life", not (config.blend_over_life as Array).is_empty())
	m.set_shader_parameter("shape", maxi(SHAPES.find(config.shape), 0))
	m.set_shader_parameter("feather", float(config.feather) / 100.0)
	m.set_shader_parameter("glow_size", float(config.glow_size) / 100.0)
	m.set_shader_parameter("glow_opacity", float(config.glow_opacity) / 100.0)
	m.set_shader_parameter("seed", int(config.seed))
	m.set_shader_parameter("use_speed_curve", not (config.velocity_over_life as Array).is_empty())
	m.set_shader_parameter("curves", curve_texture(config))
	if config.shape == "sprite":
		var sprite: Texture2D = texture if config.sprite == "source" else (load(config.sprite) if String(config.sprite) != "" and ResourceLoader.exists(config.sprite) else null)
		if sprite != null:
			m.set_shader_parameter("sprite", sprite)


# 寿命の曲線とグラデーションを、横 64 × 縦 8 の表（画像）にする。
static func curve_texture(settings: Dictionary) -> ImageTexture:
	var image := Image.create(CURVE_WIDTH, 8, false, Image.FORMAT_RGBAF)
	for key: String in CURVE_ROWS:
		var row: int = CURVE_ROWS[key]
		var points: Array = settings.get(key, [])
		for x in CURVE_WIDTH:
			var k := float(x) / float(CURVE_WIDTH - 1)
			if key == "gradient" or key == "random_gradient":
				var list: Array = points if not points.is_empty() else (settings.get("gradient", []) as Array)
				image.set_pixel(x, row, gradient_at(list, k, Color(settings.get("color", "#ffffff"))))
			else:
				var v := curve_at(points, k, float(CURVE_DEFAULTS.get(key, 1.0)))
				image.set_pixel(x, row, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(image)


# 曲線 [[位置, 値], …] の k での値（まっすぐつなぐ）。位置は 0〜1。
static func curve_at(points: Array, k: float, fallback: float) -> float:
	if points.is_empty():
		return fallback
	var prev: Array = points[0]
	if k <= float(prev[0]):
		return float(prev[1])
	for i in range(1, points.size()):
		var p: Array = points[i]
		if k <= float(p[0]):
			var span := maxf(float(p[0]) - float(prev[0]), 1e-6)
			return lerpf(float(prev[1]), float(p[1]), (k - float(prev[0])) / span)
		prev = p
	return float(prev[1])


static func gradient_at(points: Array, k: float, fallback: Color) -> Color:
	if points.is_empty():
		return fallback
	var prev: Array = points[0]
	if k <= float(prev[0]):
		return Color(prev[1])
	for i in range(1, points.size()):
		var p: Array = points[i]
		if k <= float(p[0]):
			var span := maxf(float(p[0]) - float(prev[0]), 1e-6)
			return Color(prev[1]).lerp(Color(p[1]), (k - float(prev[0])) / span)
		prev = p
	return Color(prev[1])


# 発生源の位置（キーの道筋）と、その速さ。
func _emitter_at(t: float) -> Array:
	var keys: Array = config.position_keys
	if keys.is_empty():
		return [Vector2.ZERO, Vector2.ZERO]
	var prev: Array = keys[0]
	if t <= float(prev[0]) or keys.size() == 1:
		return [Vector2(float(prev[1]), float(prev[2])), Vector2.ZERO]
	for i in range(1, keys.size()):
		var p: Array = keys[i]
		if t <= float(p[0]):
			var span := maxf(float(p[0]) - float(prev[0]), 1e-6)
			var a := Vector2(float(prev[1]), float(prev[2]))
			var b := Vector2(float(p[1]), float(p[2]))
			return [a.lerp(b, (t - float(prev[0])) / span), (b - a) / span]
		prev = p
	return [Vector2(float(prev[1]), float(prev[2])), Vector2.ZERO]


# 生まれる時刻の一覧。continuous は 1秒あたりの数（キーで変わる）を足していき、1 たまるごとに1粒。
func _birth_times(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	var start := float(config.start)
	if config.behavior == "explode":
		for i in clampi(int(config.count), 0, MAX_PARTICLES):
			times.append(start)
		return times
	var duration := maxf(float(config.duration), 0.0)
	var keys: Array = config.rate_keys
	var step := 1.0 / 240.0
	var acc := 0.0
	var t := 0.0
	while t < duration and times.size() < MAX_PARTICLES:
		var rate := curve_at(keys.map(func(k: Array) -> Array: return [k[0], k[1]]), t, float(config.rate)) if not keys.is_empty() else float(config.rate)
		acc += maxf(rate, 0.0) * step
		while acc >= 1.0 and times.size() < MAX_PARTICLES:
			acc -= 1.0
			times.append(start + t)
		t += step
	var jitter := float(config.periodicity_random) / 100.0
	if jitter > 0.0 and float(config.rate) > 0.0:
		var interval := 1.0 / float(config.rate)
		for i in times.size():
			times[i] = maxf(start, times[i] + (rng.randf() * 2.0 - 1.0) * interval * jitter)
	return times


# 粒ごとに [生まれた場所, 色, 生まれた時刻, 寿命, 初速] を作る。乱数は種で決まるので、同じ設定なら同じ粒になる。
func _make_births(texture: Texture2D) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.seed)
	var emitter: Dictionary = config.emitter
	var base_color := Color(config.color) if Color.html_is_valid(String(config.color)) else Color.WHITE
	var points := []  # [位置（発生源の中での）, 色, 生まれた時刻]
	if emitter.kind == "image":
		points = _image_points(texture, emitter, rng, base_color)
	else:
		var times := _birth_times(rng)
		var w := float(emitter.get("width", 0.0))
		var h := float(emitter.get("height", 0.0))
		var cols := maxi(1, int(emitter.get("columns", 10)))
		var rows := maxi(1, int(emitter.get("rows", 10)))
		for i in times.size():
			var pos := Vector2.ZERO
			match String(emitter.kind):
				"box":
					pos = Vector2((rng.randf() - 0.5) * w, (rng.randf() - 0.5) * h)
				"ellipse":
					var a := rng.randf() * TAU
					var r := sqrt(rng.randf()) if bool(emitter.get("fill", true)) else 1.0
					pos = Vector2(cos(a) * w * 0.5, sin(a) * h * 0.5) * r
				"line":
					pos = Vector2(float(emitter.get("x2", w)), float(emitter.get("y2", 0.0))) * rng.randf()
				"grid":
					# 格子：順に升目を回る（Particular の Grid と同じく、1 回りで全部の升から1粒ずつ）。
					var cell := i % (cols * rows)
					pos = Vector2((float(cell % cols) / maxf(cols - 1, 1) - 0.5) * w, (float(cell / cols) / maxf(rows - 1, 1) - 0.5) * h)
			points.append([pos, base_color, times[i]])
	var out := []
	var dir_mode := String(config.direction)
	var dist := float(config.velocity_distribution) / 100.0
	for p: Array in points:
		var birth := float(p[2])
		var at := _emitter_at(birth)
		var pos: Vector2 = p[0] + at[0]
		var life := float(config.life) * (1.0 + (rng.randf() * 2.0 - 1.0) * float(config.life_random) / 100.0)
		# 初速のばらつき。偏り（velocity_distribution）が正なら速い方へ、負なら遅い方へ寄せる。
		var r := pow(rng.randf(), pow(2.0, -dist * 2.0))
		var speed := float(config.velocity) * (1.0 + (r * 2.0 - 1.0) * float(config.velocity_random) / 100.0)
		var spread := deg_to_rad(float(config.spread))
		var angle := deg_to_rad(float(config.angle)) + (rng.randf() - 0.5) * spread
		var dir := Vector2(sin(angle), -cos(angle))
		match dir_mode:
			"uniform", "disc":
				var a := rng.randf() * TAU
				dir = Vector2(cos(a), sin(a))
			"bidirectional":
				if rng.randf() < 0.5:
					dir = -dir
			"outwards", "inwards":
				var away: Vector2 = p[0] - (_image_size * 0.5 if emitter.kind == "image" else Vector2.ZERO)
				var base_angle := away.angle() if away.length() > 0.001 else rng.randf() * TAU
				var a := base_angle + (rng.randf() - 0.5) * spread
				dir = Vector2(cos(a), sin(a)) * (1.0 if dir_mode == "outwards" else -1.0)
		var v: Vector2 = dir * speed + at[1] * float(config.velocity_from_motion) / 100.0
		out.append([pos, p[1], birth, maxf(life, 0.01), v])
	return out


func _image_points(texture: Texture2D, emitter: Dictionary, rng: RandomNumberGenerator, base_color: Color) -> Array:
	var points := []
	if texture == null:
		return points
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	_image_size = Vector2(image.get_size())
	var step := maxi(1, int(emitter.get("step", 1)))
	var wipe: Dictionary = emitter.get("wipe", {})
	var a := deg_to_rad(float(wipe.get("angle", 90.0)))
	var dir := Vector2(sin(a), -cos(a))
	var span := _span(dir)
	var feather := float(wipe.get("feather", 0.0))
	var use_source := bool(config.use_source_color)
	for y in range(0, image.get_height(), step):
		for x in range(0, image.get_width(), step):
			var c := image.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var along := (Vector2(x, y).dot(dir) - span.x) / maxf(span.y - span.x, 1e-4)
			# ワイプの材質と同じ揺らぎ（升ごとに決まる）で、出る時刻をずらす。
			along = clampf(along + (_hash2(Vector2(x, y), int(config.seed)) - 0.5) * feather, 0.0, 1.0)
			points.append([Vector2(x, y) + Vector2.ONE * step * 0.5, c if use_source else base_color, along])
			if points.size() >= MAX_PARTICLES:
				break
		if points.size() >= MAX_PARTICLES:
			break
	var start := float(config.start)
	for p: Array in points:
		if not wipe.is_empty():
			p[2] = float(wipe.get("start", 0.0)) + float(p[2]) * float(wipe.get("duration", 1.0))
		elif config.behavior == "explode":
			p[2] = start
		else:
			p[2] = start + rng.randf() * float(config.duration)
	return points


static func _hash2(p: Vector2, seed_value: int) -> float:
	return fposmod(sin((p + Vector2.ONE * seed_value).dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)


# 設定の検査。問題が無ければ空の文字。
static func validate(settings: Variant) -> String:
	if not settings is Dictionary:
		return "粒の設定が辞書ではありません。"
	for key: String in settings:
		if not DEFAULTS.has(key):
			return "粒の設定に %s という項目はありません。" % key
	var full := merged(settings)
	for pair: Array in [["behavior", BEHAVIORS], ["direction", DIRECTIONS], ["shape", SHAPES], ["color_mode", COLOR_MODES]]:
		if not pair[1].has(full[pair[0]]):
			return "%s は %s のどれかです。" % [pair[0], ", ".join(pair[1])]
	if not KINDS.has(full.emitter.kind):
		return "発生源の種類は %s のどれかです。" % ", ".join(KINDS)
	if not FLOOR_MODES.has(full.floor.mode):
		return "床の当たり方は %s のどれかです。" % ", ".join(FLOOR_MODES)
	for key: String in full.turbulence:
		if not TURBULENCE_DEFAULTS.has(key):
			return "空気の乱れに %s という項目はありません。" % key
	for key: String in full.field:
		if not FIELD_DEFAULTS.has(key):
			return "ずらしの乱れに %s という項目はありません。" % key
	if (full.spheres as Array).size() > 2:
		return "球の場は 2 つまでです。"
	if float(full.count) > MAX_PARTICLES or float(full.rate) * float(full.duration) > MAX_PARTICLES:
		return "粒は %d 個までです。" % MAX_PARTICLES
	if float(full.life) <= 0.0:
		return "粒の寿命は 0 より長くしてください。"
	for key: String in CURVE_ROWS:
		var points: Variant = full[key]
		if not points is Array:
			return "%s は [[位置, 値], …] の形にしてください。" % key
		for p: Variant in points:
			if not p is Array or p.size() < 2 or not (p[0] is float or p[0] is int) or float(p[0]) < 0.0 or float(p[0]) > 1.0:
				return "%s の点は [0〜1 の位置, 値] にしてください。" % key
			if (key == "gradient" or key == "random_gradient") and not (p[1] is String and Color.html_is_valid(p[1])):
				return "%s の色は #rrggbb の形にしてください。" % key
	return ""
