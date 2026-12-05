# 演出の GPU の粒（作者の判断 12/5：今の粒子の帯とは別に足す）。
# 粒ごとの「生まれた場所・時刻・寿命・初速・色」を最初に1回だけ作り、今の位置は GPU が描くたびに計算する。
# set_time(t) で好きな時刻を描ける（戻しても同じ形）。絵の画素から粒を出し、切り抜き（ワイプ）と合わせて崩していける。
#
# 設定の例（JSON）：
# {"source": {"kind": "image", "step": 2, "wipe": {"angle": 90, "start": 0.2, "duration": 1.5, "feather": 0.3}},
#  "lifetime": 1.6, "lifetime_variation": 40, "speed": 160, "speed_variation": 60, "angle": 300, "spread": 40,
#  "gravity": -40, "wind_angle": 270, "wind": 120, "drag": 0.6, "turbulence": 80, "size": 2, "size_end": 1, "stretch": 3}
extends Node2D

const SHADER := preload("res://shaders/cutscene_gpu_particles.gdshader")
const MAX_PARTICLES := 200000
const KINDS := ["image", "point", "rect", "ellipse"]
const SHAPES := ["square", "circle", "soft"]
const DEFAULTS := {
	"count": 500, "start": 0.0, "duration": 1.0, "seed": 1,
	"lifetime": 1.5, "lifetime_variation": 0.0, "speed": 120.0, "speed_variation": 0.0, "angle": 0.0, "spread": 360.0,
	"inherit_outward": 0.0, "gravity": 0.0, "wind_angle": 90.0, "wind": 0.0, "drag": 0.0,
	"turbulence": 0.0, "turbulence_scale": 1.0, "turbulence_speed": 1.0,
	"size": 4.0, "size_end": -1.0, "size_variation": 0.0, "stretch": 0.0, "spin": 0.0,
	"fade_in": 5.0, "fade_out": 40.0, "color": "#ffffffff", "color_end": "", "use_source_color": true,
	"shape": "square", "blend": "mix",
}

var config := {}
var count := 0
var _instance: MultiMeshInstance2D
var _material: ShaderMaterial
var _wipe_material: ShaderMaterial
var _image_size := Vector2.ZERO


# 設定と（絵から出すときは）絵を渡して、粒を作る。原点（0,0）は絵の左上（絵が無いときは発生の中心）。
func setup(settings: Dictionary, texture: Texture2D = null) -> void:
	if _instance != null:
		_instance.queue_free()
	config = DEFAULTS.duplicate(true)
	config.merge(settings, true)
	var source: Dictionary = {"kind": "point"}
	source.merge(settings.get("source", {}), true)
	var births := _make_births(source, texture)
	count = births.size()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh.mesh = quad
	multimesh.instance_count = count
	# 1粒 = 位置（8）＋色（4）＋独自（4）を、まとめて1回で渡す。
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	for i in count:
		var b: Array = births[i]
		var o := i * 16
		buffer[o] = 1.0
		buffer[o + 3] = b[0].x
		buffer[o + 5] = 1.0
		buffer[o + 7] = b[0].y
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
	_apply_uniforms()
	set_time(0.0)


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
	var wipe: Dictionary = config.get("source", {}).get("wipe", {})
	_set_wipe(_wipe_material, wipe)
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


func _set_wipe(m: ShaderMaterial, wipe: Dictionary) -> void:
	var a := deg_to_rad(float(wipe.get("angle", 90.0)))
	var dir := Vector2(sin(a), -cos(a))
	m.set_shader_parameter("dir", dir)
	m.set_shader_parameter("span", _span(dir))
	m.set_shader_parameter("size", _image_size)
	m.set_shader_parameter("start", float(wipe.get("start", 0.0)))
	m.set_shader_parameter("duration", float(wipe.get("duration", 1.0)))
	m.set_shader_parameter("feather", float(wipe.get("feather", 0.0)))
	m.set_shader_parameter("seed", int(config.seed))


# 絵の四隅を向き dir に投げた範囲（ワイプが始まる所と終わる所）。
func _span(dir: Vector2) -> Vector2:
	var lo := INF
	var hi := -INF
	for corner: Vector2 in [Vector2.ZERO, Vector2(_image_size.x, 0), Vector2(0, _image_size.y), _image_size]:
		lo = minf(lo, corner.dot(dir))
		hi = maxf(hi, corner.dot(dir))
	return Vector2(lo, hi)


func _apply_uniforms() -> void:
	var g := Vector2(0, float(config.gravity))
	var wa := deg_to_rad(float(config.wind_angle))
	g += Vector2(sin(wa), -cos(wa)) * float(config.wind)
	_material.set_shader_parameter("gravity", g)
	_material.set_shader_parameter("drag", float(config.drag))
	_material.set_shader_parameter("size_start", float(config.size))
	_material.set_shader_parameter("size_end", float(config.size) if float(config.size_end) < 0.0 else float(config.size_end))
	_material.set_shader_parameter("size_variation", float(config.size_variation) / 100.0)
	_material.set_shader_parameter("stretch", float(config.stretch))
	_material.set_shader_parameter("spin", float(config.spin))
	_material.set_shader_parameter("turbulence", float(config.turbulence))
	_material.set_shader_parameter("turbulence_scale", float(config.turbulence_scale) / 100.0)
	_material.set_shader_parameter("turbulence_speed", float(config.turbulence_speed))
	_material.set_shader_parameter("fade_in", float(config.fade_in) / 100.0)
	_material.set_shader_parameter("fade_out", float(config.fade_out) / 100.0)
	var end: Variant = config.color_end
	_material.set_shader_parameter("use_color_end", end is String and Color.html_is_valid(end))
	if end is String and Color.html_is_valid(end):
		_material.set_shader_parameter("color_end", Color(end))
	_material.set_shader_parameter("shape", maxi(SHAPES.find(config.shape), 0))
	_material.set_shader_parameter("seed", int(config.seed))
	_material.shader = SHADER if config.blend != "add" else _add_shader()


static var _add_cache: Shader


static func _add_shader() -> Shader:
	if _add_cache == null:
		_add_cache = Shader.new()
		_add_cache.code = SHADER.code.replace("render_mode blend_mix;", "render_mode blend_add;")
	return _add_cache


# 粒ごとに [生まれた場所, 色, 生まれた時刻, 寿命, 初速] を作る。乱数は種で決まるので、同じ設定なら同じ粒になる。
func _make_births(source: Dictionary, texture: Texture2D) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.seed)
	var out := []
	var base_color := Color(config.color) if Color.html_is_valid(String(config.color)) else Color.WHITE
	var points := []  # [位置, 色, 出る順の割合（0〜1、ワイプのとき）]
	match String(source.kind):
		"image":
			if texture == null:
				return out
			var image := texture.get_image()
			if image.is_compressed():
				image.decompress()
			_image_size = Vector2(image.get_size())
			var step := maxi(1, int(source.get("step", 1)))
			var wipe: Dictionary = source.get("wipe", {})
			var a := deg_to_rad(float(wipe.get("angle", 90.0)))
			var dir := Vector2(sin(a), -cos(a))
			var span := _span(dir)
			var feather := float(wipe.get("feather", 0.0))
			for y in range(0, image.get_height(), step):
				for x in range(0, image.get_width(), step):
					var c := image.get_pixel(x, y)
					if c.a < 0.5:
						continue
					var along := (Vector2(x, y).dot(dir) - span.x) / maxf(span.y - span.x, 1e-4)
					# ワイプの材質と同じ揺らぎ（升ごとに決まる）で、出る時刻をずらす。
					along = clampf(along + (_hash2(Vector2(x, y), int(config.seed)) - 0.5) * feather, 0.0, 1.0)
					points.append([Vector2(x, y) + Vector2.ONE * step * 0.5, c if bool(config.use_source_color) else base_color, along])
					if points.size() >= MAX_PARTICLES:
						break
				if points.size() >= MAX_PARTICLES:
					break
			if not wipe.is_empty():
				var start := float(wipe.get("start", 0.0))
				var duration := float(wipe.get("duration", 1.0))
				for p: Array in points:
					p[2] = start + float(p[2]) * duration
			else:
				for p: Array in points:
					p[2] = float(config.start) + rng.randf() * float(config.duration)
		_:
			var n := clampi(int(config.count), 0, MAX_PARTICLES)
			var w := float(source.get("width", 0.0))
			var h := float(source.get("height", 0.0))
			for i in n:
				var pos := Vector2.ZERO
				if source.kind == "rect":
					pos = Vector2((rng.randf() - 0.5) * w, (rng.randf() - 0.5) * h)
				elif source.kind == "ellipse":
					var t := rng.randf() * TAU
					var r := sqrt(rng.randf()) if bool(source.get("fill", true)) else 1.0
					pos = Vector2(cos(t) * w * 0.5, sin(t) * h * 0.5) * r
				var birth := float(config.start) + (float(i) / maxf(n, 1) if float(config.duration) > 0.0 else 0.0) * float(config.duration)
				points.append([pos, base_color, birth])
	var center := _image_size * 0.5
	for p: Array in points:
		var life := float(config.lifetime) * (1.0 + (rng.randf() * 2.0 - 1.0) * float(config.lifetime_variation) / 100.0)
		var speed := float(config.speed) * (1.0 + (rng.randf() * 2.0 - 1.0) * float(config.speed_variation) / 100.0)
		var angle := deg_to_rad(float(config.angle) + (rng.randf() - 0.5) * float(config.spread))
		var v := Vector2(sin(angle), -cos(angle)) * speed
		var outward := float(config.inherit_outward)
		if outward != 0.0:
			# 中心から外へ向かう速さを足す（爆発のように散る）。
			v += (p[0] - center).normalized() * outward
		out.append([p[0], p[1], p[2], maxf(life, 0.01), v])
	return out


static func _hash2(p: Vector2, seed_value: int) -> float:
	return fposmod(sin((p + Vector2.ONE * seed_value).dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)


# 設定の検査。問題が無ければ空の文字。
static func validate(settings: Variant) -> String:
	if not settings is Dictionary:
		return "粒の設定が辞書ではありません。"
	for key: String in settings:
		if key != "source" and not DEFAULTS.has(key):
			return "粒の設定に %s という項目はありません。" % key
	var source: Variant = settings.get("source", {})
	if not source is Dictionary or not KINDS.has(source.get("kind", "point")):
		return "粒の出どころは %s のどれかです。" % ", ".join(KINDS)
	if settings.has("shape") and not SHAPES.has(settings.shape):
		return "粒の形は %s のどれかです。" % ", ".join(SHAPES)
	if settings.has("blend") and not ["mix", "add"].has(settings.blend):
		return "粒の重ね方は mix か add です。"
	if float(settings.get("count", 0)) > MAX_PARTICLES:
		return "粒は %d 個までです。" % MAX_PARTICLES
	if float(settings.get("lifetime", 1.0)) <= 0.0:
		return "粒の寿命は 0 より長くしてください。"
	return ""
