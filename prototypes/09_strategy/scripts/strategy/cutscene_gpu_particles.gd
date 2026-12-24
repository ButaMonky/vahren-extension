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
#  "floor": {"mode": "bounce", "y": 200, "bounce": 40},
#  "walls": {"mode": "bounce", "left": -300, "right": 300}, "meander": {"direction": 90, "speed": 30, "frequency": 1.5}}
extends Node2D

const Rig := preload("res://scripts/motion_rig.gd")
const TextSource := preload("cutscene_gpu_text.gd")
const FONT_EXTENSIONS := ["ttf", "otf", "ttc"]
const MAX_FONT_BYTES := 64 * 1024 * 1024
const SHADER := preload("res://shaders/cutscene_gpu_particles.gdshader")
const MAX_PARTICLES := 200000
const MAX_SOURCE_SAMPLES := 1000000
const MAX_KEYS := 256
const CURVE_WIDTH := 64
const DATA_WIDTH := 1024

const BEHAVIORS := ["continuous", "explode"]
const KINDS := ["point", "box", "ellipse", "line", "grid", "image", "text", "object"]
# 絵の画素から粒を出す発生源。object は舞台の物（帯）の絵で、絵は呼び出し側（canvas）が渡す（パーティクル拡張②）。
const IMAGE_KINDS := ["image", "text", "object"]
# 付いていく先（パーティクル拡張④）：target 帯のID、x・y はその帯の位置からのずれ。
const ATTACH_DEFAULTS := {"target": "", "x": 0.0, "y": 0.0}
# sphere：3D の球の全方向へ散ったのを平面に映した形（花火のように中まで詰まって見える）。
const DIRECTIONS := ["uniform", "directional", "bidirectional", "disc", "outwards", "inwards", "sphere"]
const SHAPES := ["square", "circle", "sphere", "glow", "star", "sprite"]
const COLOR_MODES := ["start", "over_life", "random_gradient", "source_over_life"]
const FLOOR_MODES := ["none", "bounce", "slide", "stick", "kill"]
const FOLLOW_MODES := ["trail", "end", "bounce"]
const WALL_SIDES := ["both", "left", "right"]
const CHILD_ONLY := ["mode", "rate", "count", "inherit_velocity", "color_from_parent"]
const MAP_BIRTHS := ["none", "bright_first", "dark_first"]

# 寿命の曲線の行（シェーダーと同じ並び）。
const CURVE_ROWS := {"size_over_life": 0, "opacity_over_life": 1, "velocity_over_life": 2, "gradient": 3, "random_gradient": 4,
	"blend_over_life": 5, "spin_over_life": 6}

const DEFAULTS := {
	# 発生（Emitter）
	"behavior": "continuous", "rate": 100.0, "rate_keys": [], "count": 500, "start": 0.0, "duration": 1.0,
	"emitter": {"kind": "point"}, "attach": {}, "position_keys": [], "direction": "uniform", "angle": 0.0, "spread": 30.0,
	"velocity": 120.0, "velocity_random": 0.0, "velocity_distribution": 0.0, "velocity_from_motion": 0.0,
	"velocity_over_life": [], "periodicity_random": 0.0, "seed": 1,
	# 粒（Particle）
	"life": 1.5, "life_random": 0.0, "shape": "square", "feather": 50.0, "glow_size": 200.0, "glow_opacity": 50.0, "sprite": "",
	"size": 4.0, "size_random": 0.0, "size_over_life": [], "aspect": 1.0,
	"opacity": 100.0, "opacity_random": 0.0, "opacity_over_life": [],
	"rotation": 0.0, "rotation_random": 0.0, "spin": 0.0, "spin_random": 0.0, "spin_over_life": [],
	"color_mode": "start", "color": "#ffffffff", "color_random": 0.0, "gradient": [], "random_gradient": [], "use_source_color": true,
	"blend": 0.0, "blend_over_life": [], "stretch": 0.0, "transfer": "normal",
	# 環境の力（Environment）
	"gravity": 0.0, "air_resistance": 0.0, "wind_angle": 90.0, "wind": 0.0, "drift_x": 0.0, "drift_y": 0.0,
	"turbulence": {},
	# ずらし（Displace）
	"field": {}, "spheres": [], "sphere_feather": 50.0,
	# 力の場（4つまで）：kind は attract（引き寄せ）・vortex（渦）・repel（押し出し）。
	# strength は 引き寄せ・押し出しが 1/秒、渦が 度/秒（正で時計回り）。radius 0 は制限なし。pull（1/秒）は渦の吸い込み。
	# 縁のぼかしは sphere_feather を共用する。
	"forces": [],
	# 物理（Physics）：床・壁（縦の面）・うろつき（Meander）
	"floor": {}, "walls": {}, "meander": {},
	# 描き方（Rendering）：動きのぶれ
	"motion_blur": {},
	# 子の粒（Emit from Parent）：親の粒から出す。mode：trail（尾）・end（消える時）・bounce（床で跳ねた時）。
	# 中には rate（尾の 1秒あたりの数）・count（1 回に出す数）・inherit_velocity（親の速さを引き継ぐ %）・
	# color_from_parent（親の色を混ぜる %）と、粒の項目（life・velocity・shape・gradient など）を書く。
	"children": {},
}
const TURBULENCE_DEFAULTS := {"position": 0.0, "spin": 0.0, "scale": 1.0, "complexity": 3, "octave_multiplier": 50.0,
	"octave_scale": 2.0, "evolution_speed": 1.0, "evolution_offset": 0.0, "offset_x": 0.0, "offset_y": 0.0, "move_with_wind": 0.0}
const FIELD_DEFAULTS := {"amount": 0.0, "scale": 1.0, "evolution_speed": 1.0, "affect_size": 0.0, "affect_opacity": 0.0}
const FLOOR_DEFAULTS := {"mode": "none", "y": 200.0, "bounce": 50.0, "bounce_random": 0.0, "friction": 10.0}
# 壁：sides で左右のどちらか・両方。当たり方は床と同じ。跳ねる力が尽きたら壁に沿って落ちる。
const WALL_DEFAULTS := {"mode": "none", "sides": "both", "left": -200.0, "right": 200.0, "bounce": 50.0, "bounce_random": 0.0, "friction": 10.0}
# うろつき：direction 向きを変える幅（度）、speed 速さを変える幅（%）、frequency 変わる速さ（毎秒）。
const MEANDER_DEFAULTS := {"direction": 0.0, "speed": 0.0, "frequency": 1.0}
# 動きのぶれ（AE の Motion Blur）：samples 回（1 で切る）、shutter_angle シャッターの開く角度（360 で 1 コマ全部）、
# shutter_phase 開き始め（-90 と 180 で、そのコマを真ん中に前後へぶれる）、fps 1 秒のコマ数。
const BLUR_DEFAULTS := {"samples": 1, "shutter_angle": 180.0, "shutter_phase": -90.0, "fps": 30.0}
const MAX_BLUR_SAMPLES := 16
# 力の場の種類（シェーダーと同じ番号順）と、指定できる数。
const FORCE_KINDS := ["attract", "vortex", "repel"]
const FORCE_DEFAULTS := {"kind": "attract", "x": 0.0, "y": 0.0, "strength": 0.0, "radius": 0.0, "pull": 0.0}
const MAX_FORCES := 4
# exp が無限大にならないようにする上限（シェーダーにも同じ値を書く）。
const FORCE_EXP_LIMIT := 20.0
# 粒どうしの重ね方（AE の Transfer Mode）。normal はふつう／加算（blend で混ぜる）。
const TRANSFERS := ["normal", "screen", "lighten"]
# 粒だけの描き先から色を戻す（スクリーン：1 − 掛けた値、比較（明）：足した値 ÷ 濃さ の 1/8 乗 ÷ 2.8、濃さは別の描き先）。
const RESOLVE_CODE := """
shader_type canvas_item;
render_mode blend_premul_alpha;
uniform int transfer = 1;
uniform sampler2D coverage : filter_nearest;
void fragment() {
	vec4 b = texture(TEXTURE, UV);
	if (transfer == 1) {
		COLOR = clamp(1.0 - b, 0.0, 1.0);
	} else {
		float a = texture(coverage, UV).a;
		vec3 c = clamp(pow(max(b.rgb, vec3(0.0)) / max(a, 1e-4), vec3(1.0 / 8.0)) / 2.8, 0.0, 1.0);
		COLOR = vec4(c * a, a);
	}
}
"""
# 寿命の曲線が無い時の値。
const CURVE_DEFAULTS := {"size_over_life": 1.0, "opacity_over_life": 1.0, "velocity_over_life": 1.0, "blend_over_life": 0.0, "spin_over_life": 0.0}

var config := {}
var count := 0
var source_texture: Texture2D
var _instance: MultiMeshInstance2D
var _material: ShaderMaterial
var _blur: Array[ShaderMaterial] = []  # 動きのぶれの 2 回目以降の描き（同じ粒を時刻をずらして描く）
var _blur_offsets := PackedFloat32Array()
var _surface: SubViewport  # スクリーン・比較（明）のときの、粒だけの描き先
var _coverage: SubViewport  # 比較（明）のときの、濃さだけの描き先
var _coverage_mats: Array[ShaderMaterial] = []
var _resolve: Sprite2D
static var _screen_shader: Shader
static var _resolve_shader: Shader
var _wipe_material: ShaderMaterial
var _image_size := Vector2.ZERO
var _births: Array = []
var _children: Node2D


# 粒を作らずに、setup が返す問題だけを調べる（問題が無ければ空の文字）。
static func source_problem(settings: Dictionary, texture: Texture2D = null, resolver := Callable(),
		font_resolver := Callable()) -> String:
	return _prepare(settings, texture, resolver, font_resolver).problem


# 粒を作る前の確認と読み込み。{problem} か {problem:"", next, texture, image, map_image, sprite, child_sprite}。
static func _prepare(settings: Dictionary, texture: Texture2D, resolver: Callable,
		font_resolver: Callable) -> Dictionary:
	var problem := validate(settings)
	if not problem.is_empty():
		return {"problem": problem}
	var next := merged(settings)
	var image: Image
	var map_image: Image
	if next.emitter.kind == "text":
		var options: Dictionary = next.emitter.text
		var font: Font
		var font_path := String(options.get("font", ""))
		if not font_path.is_empty():
			font = font_resolver.call(font_path) if font_resolver.is_valid() else load_font(font_path)
			if font == null:
				return {"problem": "文字に使う書体を開けません：%s" % font_path}
		texture = TextSource.texture(options, font)
		if texture == null:
			return {"problem": "文字の絵を作れません。文字数と大きさ、書体を確認してください。"}
	if next.emitter.kind in IMAGE_KINDS:
		var step := int(next.emitter.get("step", 1))
		if texture == null:
			return {"problem": "発生源のPNGを選んでください。"}
		if ceilf(texture.get_width() / float(step)) * ceilf(texture.get_height() / float(step)) > MAX_SOURCE_SAMPLES:
			return {"problem": "元絵の調べる画素が多すぎます。画素の間隔を広げてください。"}
		image = _read_source_image(texture)
		if image == null:
			return {"problem": "発生源のPNGを読み込めません。"}
		var map_path := String(next.emitter.get("maps", {}).get("image", ""))
		map_image = image if map_path.is_empty() else _read_source_image(_png_texture(map_path, resolver))
		if map_image == null:
			return {"problem": "明るさの地図のPNGを読み込めません：%s" % map_path}
	var kids: Dictionary = next.children
	var sprite := _sprite_texture(next, texture, resolver)
	var child_sprite := _sprite_texture(kids, texture, resolver)
	if (next.shape == "sprite" and sprite == null) or (kids.get("shape") == "sprite" and child_sprite == null):
		return {"problem": "粒に使うPNGを読み込めません。"}
	return {"problem": "", "next": next, "texture": texture, "image": image, "map_image": map_image,
		"sprite": sprite, "child_sprite": child_sprite}


# 設定と（絵から出すときは）絵を渡して、粒を作る。原点（0,0）は絵の左上（絵が無いときは発生源の中心）。
func setup(settings: Dictionary, texture: Texture2D = null, resolver := Callable(),
		font_resolver := Callable()) -> String:
	var ready := _prepare(settings, texture, resolver, font_resolver)
	if not String(ready.problem).is_empty():
		return ready.problem
	var next: Dictionary = ready.next
	var image: Image = ready.image
	var map_image: Image = ready.map_image
	var sprite: Texture2D = ready.sprite
	var child_sprite: Texture2D = ready.child_sprite
	var kids: Dictionary = next.children
	texture = ready.texture
	config = next
	source_texture = texture if image != null else null
	_image_size = Vector2(image.get_size()) if image != null else Vector2.ZERO
	_wipe_material = null
	_births = _make_births(image, map_image)
	_build(_births, sprite)
	if _children != null:
		_children.hide()
		_children.queue_free()
		_children = null
	if not kids.is_empty():
		_children = get_script().new()
		add_child(_children)
		_children.config = merged(_child_settings(kids))
		_children._build(_child_births(kids), child_sprite)
	return ""


# 作品固有のPNGは呼び出し側が解決する。直接読む場合はゲームとユーザーデータに限定する。
static func _png_texture(path: String, resolver: Callable) -> Texture2D:
	if path.is_empty():
		return null
	if resolver.is_valid():
		var found: Variant = resolver.call(path)
		return found if found is Texture2D else null
	if (path.begins_with("res://") or path.begins_with("user://")) and ".." not in path.split("/"):
		return Rig.read_image("", path)
	return null


# 元絵を使う指定は親子とも同じ画像を参照する。
static func _sprite_texture(settings: Dictionary, texture: Texture2D, resolver: Callable) -> Texture2D:
	if settings.get("shape") != "sprite":
		return null
	var path := String(settings.get("sprite", ""))
	return texture if path == "source" else _png_texture(path, resolver)


# 未読込・破損・巨大なテクスチャを画素の探索に渡さない。
static func _read_source_image(texture: Texture2D) -> Image:
	if texture == null or maxi(texture.get_width(), texture.get_height()) > 4096:
		return null
	var image := texture.get_image()
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
		return null
	return image

# 粒の一覧から、描く物（複数描画）を作り直す。
func _build(births: Array, texture: Texture2D) -> void:
	if _instance != null:
		_instance.hide()
		_instance.queue_free()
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
		data[i * 4 + 2] = b[5] if b.size() > 5 else 1.0  # 大きさの倍率（地図）
		data[i * 4 + 3] = b[6] if b.size() > 6 else 1.0  # 乱れの倍率（地図）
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
	var transfer := maxi(TRANSFERS.find(String(config.get("transfer", "normal"))), 0)
	_material.shader = _screen_variant() if transfer == 1 else SHADER
	_material.set_shader_parameter("transfer", transfer)
	_instance.material = _material
	_build_surface(transfer)
	if _surface != null:
		_surface.add_child(_instance)
	else:
		add_child(_instance)
	_apply_uniforms(texture)
	var data_image := Image.create_from_data(DATA_WIDTH, rows, false, Image.FORMAT_RGBAF, data.to_byte_array())
	_material.set_shader_parameter("data", ImageTexture.create_from_image(data_image))
	_material.set_shader_parameter("data_width", DATA_WIDTH)
	_build_blur(multimesh)
	if _coverage != null:
		# 比較（明）の濃さ：同じ粒を、ずらした時刻ごとに濃さだけの描き先へも描く。
		for m: ShaderMaterial in [_material] + _blur:
			var pass_instance := MultiMeshInstance2D.new()
			pass_instance.multimesh = multimesh
			var cm: ShaderMaterial = m.duplicate()
			cm.set_shader_parameter("transfer", 3)
			pass_instance.material = cm
			_coverage.add_child(pass_instance)
			_coverage_mats.append(cm)
	set_time(0.0)


# スクリーンは掛け算で重ねる形のシェーダー（ほかは同じ）。
static func _screen_variant() -> Shader:
	if _screen_shader == null:
		_screen_shader = Shader.new()
		_screen_shader.code = SHADER.code.replace("render_mode blend_premul_alpha;", "render_mode blend_mul;")
	return _screen_shader


# スクリーン・比較（明）：粒だけを別の描き先に描き、色を戻して元の場所へ重ねる。
func _build_surface(transfer: int) -> void:
	if _surface != null:
		_surface.queue_free()
		_surface = null
	if _resolve != null:
		_resolve.queue_free()
		_resolve = null
	if _coverage != null:
		_coverage.queue_free()
		_coverage = null
	_coverage_mats.clear()
	if transfer == 0:
		return
	_surface = SubViewport.new()
	_surface.name = "TransferSurface"
	_surface.transparent_bg = true
	_surface.use_hdr_2d = true  # 比較（明）は 8 乗した小さな値を足すので、細かい数で持つ
	_surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_surface)
	if transfer == 1:
		var white := ColorRect.new()
		white.color = Color.WHITE
		white.position = Vector2(-1, -1)
		white.size = Vector2(1, 1)
		white.name = "White"
		var paper := CanvasLayer.new()  # 描き先の動かし方に関係なく、全体を白にする
		paper.layer = -1
		paper.add_child(white)
		_surface.add_child(paper)
	if _resolve_shader == null:
		_resolve_shader = Shader.new()
		_resolve_shader.code = RESOLVE_CODE
	_resolve = Sprite2D.new()
	_resolve.name = "TransferResolve"
	_resolve.centered = false
	_resolve.texture = _surface.get_texture()
	var m := ShaderMaterial.new()
	m.shader = _resolve_shader
	m.set_shader_parameter("transfer", transfer)
	if transfer == 2:
		_coverage = SubViewport.new()
		_coverage.name = "CoverageSurface"
		_coverage.transparent_bg = true
		_coverage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_coverage)
		m.set_shader_parameter("coverage", _coverage.get_texture())
	_resolve.material = m
	add_child(_resolve)
	set_notify_transform(true)
	_fit_surface()


# 描き先を、今描いている画面と同じ大きさ・同じ動かし方にそろえる（粒の位置がずれないように）。
func _fit_surface() -> void:
	if _surface == null or not is_inside_tree():
		return
	var size := Vector2i(get_viewport().get_visible_rect().size)
	if _surface.size != size:
		_surface.size = size
	for child in _surface.get_children():
		if child is CanvasLayer and child.get_child_count() > 0:
			(child.get_child(0) as ColorRect).size = Vector2(size) + Vector2(2, 2)
	var xf := get_global_transform_with_canvas()
	_surface.canvas_transform = xf
	if _coverage != null:
		if _coverage.size != size:
			_coverage.size = size
		_coverage.canvas_transform = xf
	_resolve.transform = xf.affine_inverse()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_TRANSFORM_CHANGED:
		_fit_surface()


# 動きのぶれ：同じ粒の表を使う描きを足し、それぞれ少しずつずらした時刻で描く。
func _build_blur(multimesh: MultiMesh) -> void:
	_blur.clear()
	_blur_offsets = PackedFloat32Array()
	var mb: Dictionary = config.get("motion_blur", BLUR_DEFAULTS)
	var n := clampi(int(mb.get("samples", 1)), 1, MAX_BLUR_SAMPLES)
	var angle := float(mb.get("shutter_angle", 180.0))
	var fps := maxf(float(mb.get("fps", 30.0)), 1.0)
	if n <= 1 or angle <= 0.0:
		_blur_offsets.append(0.0)
		return
	var phase := float(mb.get("shutter_phase", -90.0))
	for i in n:
		_blur_offsets.append((phase + angle * (i + 0.5) / n) / 360.0 / fps)
	_material.set_shader_parameter("blur_samples", n)
	for i in range(1, n):
		var extra := MultiMeshInstance2D.new()
		extra.multimesh = multimesh
		var m: ShaderMaterial = _material.duplicate()
		extra.material = m
		_instance.add_child(extra)
		_blur.append(m)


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
	for pair: Array in [["turbulence", TURBULENCE_DEFAULTS], ["field", FIELD_DEFAULTS], ["floor", FLOOR_DEFAULTS], ["walls", WALL_DEFAULTS], ["meander", MEANDER_DEFAULTS], ["motion_blur", BLUR_DEFAULTS]]:
		var full: Dictionary = pair[1].duplicate(true)
		full.merge(out[pair[0]] if out[pair[0]] is Dictionary else {}, true)
		out[pair[0]] = full
	var emitter: Dictionary = {"kind": "point"}
	emitter.merge(out.emitter if out.emitter is Dictionary else {}, true)
	out.emitter = emitter
	return out


func set_time(t: float) -> void:
	_fit_surface()
	if _material != null:
		_material.set_shader_parameter("time", t + (_blur_offsets[0] if not _blur_offsets.is_empty() else 0.0))
		for i in _blur.size():
			_blur[i].set_shader_parameter("time", t + _blur_offsets[i + 1])
		for i in _coverage_mats.size():
			_coverage_mats[i].set_shader_parameter("time", t + _blur_offsets[i])
	if _children != null:
		_children.set_time(t)
	if _wipe_material != null:
		_wipe_material.set_shader_parameter("time", t)


# 画面に出ていない帯をどこまで覚えておけるか見積もる。
func prepared_count() -> int:
	return count + (int(_children.count) if _children != null else 0)


# 帯の不透明度は色の作り方や加算に関係なく、親子の両方に効かせる。
func set_band_opacity(value: float) -> void:
	if _material != null:
		_material.set_shader_parameter("band_opacity", value)
		for m in _blur + _coverage_mats:
			m.set_shader_parameter("band_opacity", value)
	if _children != null:
		_children.set_band_opacity(value)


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
	vec4 c = COLOR;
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
	var places := PackedVector4Array()
	var modes := PackedVector2Array()
	places.resize(MAX_FORCES)
	modes.resize(MAX_FORCES)
	var forces: Array = config.forces
	var force_count := mini(forces.size(), MAX_FORCES)
	for i in force_count:
		var force: Dictionary = forces[i]
		places[i] = Vector4(float(force.get("x", 0.0)), float(force.get("y", 0.0)), float(force.get("strength", 0.0)), float(force.get("radius", 0.0)))
		modes[i] = Vector2(maxi(FORCE_KINDS.find(String(force.get("kind", "attract"))), 0), float(force.get("pull", 0.0)))
	m.set_shader_parameter("force_count", force_count)
	m.set_shader_parameter("force_places", places)
	m.set_shader_parameter("force_modes", modes)
	var fl: Dictionary = config.floor
	m.set_shader_parameter("floor_mode", maxi(FLOOR_MODES.find(fl.mode), 0))
	m.set_shader_parameter("floor_y", float(fl.y))
	m.set_shader_parameter("bounce", float(fl.bounce) / 100.0)
	m.set_shader_parameter("bounce_random", float(fl.bounce_random) / 100.0)
	m.set_shader_parameter("friction", float(fl.friction) / 100.0)
	var w: Dictionary = config.walls
	m.set_shader_parameter("wall_mode", maxi(FLOOR_MODES.find(w.mode), 0))
	m.set_shader_parameter("wall_sides", _wall_sides())
	m.set_shader_parameter("wall_left", float(w.left))
	m.set_shader_parameter("wall_right", float(w.right))
	m.set_shader_parameter("wall_bounce", float(w.bounce) / 100.0)
	m.set_shader_parameter("wall_bounce_random", float(w.bounce_random) / 100.0)
	m.set_shader_parameter("wall_friction", float(w.friction) / 100.0)
	var md: Dictionary = config.meander
	m.set_shader_parameter("meander_direction", float(md.direction))
	m.set_shader_parameter("meander_speed", float(md.speed) / 100.0)
	m.set_shader_parameter("meander_frequency", float(md.frequency))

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
	if config.shape == "sprite" and texture != null:
		m.set_shader_parameter("sprite", texture)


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


# 発生源の、時刻 t での位置（帯の中の単位）。付いていく帯で、消えていく写しを人物の今の位置へ動かすのに使う。
func emitter_offset(t: float) -> Vector2:
	return _emitter_at(t)[0] if not config.is_empty() else Vector2.ZERO


# 発生源の位置（キーの道筋）と、その速さ。
func _emitter_at(t: float) -> Array:
	return path_at(config.position_keys, t)


# 道筋 [時刻, x, y] の、時刻 t の位置と速さ（間は直線、外側は端の値）。付いていく帯が元の道筋を読むのにも使う。
static func path_at(keys: Array, t: float) -> Array:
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
		var rate := curve_at(keys, t, float(config.rate)) if not keys.is_empty() else float(config.rate)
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
func _make_births(image: Image, map_image: Image) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.seed)
	var emitter: Dictionary = config.emitter
	var base_color := Color(config.color) if Color.html_is_valid(String(config.color)) else Color.WHITE
	var points := []  # [位置（発生源の中での）, 色, 生まれた時刻]
	if emitter.kind in IMAGE_KINDS:
		points = _image_points(image, map_image, emitter, rng, base_color)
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
			"sphere":
				dir = _sphere_dir(rng)
			"bidirectional":
				if rng.randf() < 0.5:
					dir = -dir
			"outwards", "inwards":
				var away: Vector2 = p[0] - (_image_size * 0.5 if emitter.kind in IMAGE_KINDS else Vector2.ZERO)
				var base_angle := away.angle() if away.length() > 0.001 else rng.randf() * TAU
				var a := base_angle + (rng.randf() - 0.5) * spread
				dir = Vector2(cos(a), sin(a)) * (1.0 if dir_mode == "outwards" else -1.0)
		var v: Vector2 = dir * speed * (float(p[4]) if p.size() > 4 else 1.0) + at[1] * float(config.velocity_from_motion) / 100.0
		out.append([pos, p[1], birth, maxf(life, 0.01), v, float(p[3]) if p.size() > 3 else 1.0, float(p[5]) if p.size() > 5 else 1.0])
	return out


func _image_points(image: Image, map_image: Image, emitter: Dictionary, rng: RandomNumberGenerator, base_color: Color) -> Array:
	var points := []
	var step := maxi(1, int(emitter.get("step", 1)))
	var wipe: Dictionary = emitter.get("wipe", {})
	var a := deg_to_rad(float(wipe.get("angle", 90.0)))
	var dir := Vector2(sin(a), -cos(a))
	var span := _span(dir)
	var feather := float(wipe.get("feather", 0.0))
	var use_source := bool(config.use_source_color)
	# 地図（Layer Maps）：明るさで、出る時刻・大きさ・初速・乱れの強さを決める。別の絵（map）が無ければ元の絵を使う。
	var maps: Dictionary = emitter.get("maps", {})
	var size_amount := float(maps.get("size", 0.0)) / 100.0
	var velocity_amount := float(maps.get("velocity", 0.0)) / 100.0
	var turb_amount := float(maps.get("turbulence", 0.0)) / 100.0
	var birth_map := String(maps.get("birth", "none"))
	var invert := bool(maps.get("invert", false))
	var alpha_cutoff := 0.5
	if emitter.kind == "text":
		alpha_cutoff *= Color(emitter.text.get("color", "#ffffffff")).a
	for y in range(0, image.get_height(), step):
		for x in range(0, image.get_width(), step):
			var c := image.get_pixel(x, y)
			if c.a <= 0.0 or c.a < alpha_cutoff:
				continue
			var along := (Vector2(x, y).dot(dir) - span.x) / maxf(span.y - span.x, 1e-4)
			# ワイプの材質と同じ揺らぎ（升ごとに決まる）で、出る時刻をずらす。
			along = clampf(along + (_hash2(Vector2(x, y), int(config.seed)) - 0.5) * feather, 0.0, 1.0)
			var mc := map_image.get_pixel(mini(x * map_image.get_width() / image.get_width(), map_image.get_width() - 1), mini(y * map_image.get_height() / image.get_height(), map_image.get_height() - 1))
			var lum := mc.get_luminance()
			if invert:
				lum = 1.0 - lum
			if birth_map != "none" and wipe.is_empty():
				along = clampf((1.0 - lum if birth_map == "bright_first" else lum) + (_hash2(Vector2(x, y), int(config.seed)) - 0.5) * feather, 0.0, 1.0)
			points.append([Vector2(x, y) + Vector2.ONE * step * 0.5, c if use_source else base_color, along,
				1.0 - size_amount * (1.0 - lum), 1.0 - velocity_amount * (1.0 - lum), 1.0 - turb_amount * (1.0 - lum)])
			if points.size() >= MAX_PARTICLES:
				break
		if points.size() >= MAX_PARTICLES:
			break
	var start := float(config.start)
	for p: Array in points:
		if not wipe.is_empty():
			p[2] = float(wipe.get("start", 0.0)) + float(p[2]) * float(wipe.get("duration", 1.0))
		elif birth_map != "none":
			p[2] = start + float(p[2]) * float(config.duration)
		elif config.behavior == "explode":
			p[2] = start
		else:
			p[2] = start + rng.randf() * float(config.duration)
	return points


# 球の全方向から1つ選び、平面に映した向き（長さは 0〜1：手前や奥へ向かう粒は短い）。
static func _sphere_dir(rng: RandomNumberGenerator) -> Vector2:
	var z := rng.randf() * 2.0 - 1.0
	var a := rng.randf() * TAU
	return Vector2(cos(a), sin(a)) * sqrt(1.0 - z * z)


# 子の粒の設定（親の環境の力を引き継ぎ、子の項目で上書きする）。
func _child_settings(kids: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["gravity", "air_resistance", "wind_angle", "wind", "drift_x", "drift_y", "turbulence", "floor", "walls", "motion_blur", "forces", "sphere_feather", "seed"]:
		out[key] = config[key]
	out.seed = int(config.seed) + 977
	for key: String in kids:
		if DEFAULTS.has(key) and key != "children" and key != "emitter":
			out[key] = kids[key]
	if float(out.get("velocity", -1.0)) < 0.0:
		out.velocity = 0.0
	return out


# 子の粒の一覧。親の位置と速さは、シェーダーと同じ式を CPU で計算して求める。
func _child_births(kids: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.seed) + 4057
	var child: Dictionary = _children.config
	var mode := String(kids.get("mode", "trail"))
	var inherit := float(kids.get("inherit_velocity", 0.0)) / 100.0
	var mix_parent := float(kids.get("color_from_parent", 0.0)) / 100.0
	var per_event := maxi(1, int(kids.get("count", 10)))
	var rate := maxf(float(kids.get("rate", 30.0)), 0.0)
	var base := Color(child.color) if Color.html_is_valid(String(child.color)) else Color.WHITE
	var out := []
	var speed_samples := _speed_samples()
	for index in _births.size():
		if out.size() >= MAX_PARTICLES:
			break
		var parent: Array = _births[index]
		var events := []  # [時刻, 数]
		var birth := float(parent[2])
		var life := float(parent[3])
		var path := _floor_path(parent, index)
		var end_age := float(path.back()[0]) if not path.is_empty() and path.back()[3] == "kill" else life
		match mode:
			"trail":
				if rate > 0.0:
					var t := 1.0 / rate
					while t < end_age and events.size() < MAX_PARTICLES - out.size():
						events.append([t, 1])
						t += 1.0 / rate
			"end":
				if end_age == life:
					events.append([life, per_event])
			"bounce":
				for hit: Array in path:
					if hit[3] != "kill" and (hit[5] if hit.size() > 5 else true):
						events.append([hit[0], per_event])
		for event: Array in events:
			var age := float(event[0])
			var state := _parent_state(parent, age, path, speed_samples)
			for n in int(event[1]):
				if out.size() >= MAX_PARTICLES:
					return out
				var clife := float(child.life) * (1.0 + (rng.randf() * 2.0 - 1.0) * float(child.life_random) / 100.0)
				var speed := float(child.velocity) * (1.0 + (rng.randf() * 2.0 - 1.0) * float(child.velocity_random) / 100.0)
				var dir := Vector2.ZERO
				if String(child.direction) == "directional":
					var a := deg_to_rad(float(child.angle) + (rng.randf() - 0.5) * float(child.spread))
					dir = Vector2(sin(a), -cos(a))
				elif String(child.direction) == "sphere":
					dir = _sphere_dir(rng)
				else:
					var a := rng.randf() * TAU
					dir = Vector2(cos(a), sin(a))
				var color: Color = base.lerp(parent[1], mix_parent)
				out.append([state[0], color, birth + age, maxf(clife, 0.01), dir * speed + state[1] * inherit])
	return out


# 接触ごとに、相対時刻・接触位置・反発後の速さ・その先の動き・壁に沿っているか・跳ねたかを一度だけ計算する。
# シェーダーの collide_motion と同じ手順（一番早く当たる面を順に解く）。
func _floor_path(parent: Array, index: int) -> Array:
	var fl: Dictionary = config.floor
	var wl: Dictionary = config.walls
	var mode := FLOOR_MODES.find(fl.mode)
	var wall_mode := FLOOR_MODES.find(wl.mode)
	var contacts := []
	if mode <= 0 and wall_mode <= 0:
		return contacts
	var gravity := _acceleration()
	var p: Vector2 = parent[0]
	var v: Vector2 = parent[4]
	var life := float(parent[3])
	var floor_y := float(fl.y)
	var sides := _wall_sides()
	var left := float(wl.left)
	var right := float(wl.right)
	var id := index * 7 + int(config.seed) * 7919
	var t := 0.0
	var on_wall := false
	for i in 12:
		var g := Vector2(0.0 if on_wall else gravity.x, gravity.y)
		var hit := -1.0
		var plane := 0
		if mode > 0:
			var h := _time_to_plane(p.y - floor_y, v.y, 0.5 * g.y)
			if h >= 0.0:
				hit = h
				plane = 1
		if wall_mode > 0 and not on_wall:
			if sides & 1:
				var h := _time_to_plane(left - p.x, -v.x, -0.5 * g.x)
				if h >= 0.0 and (hit < 0.0 or h < hit):
					hit = h
					plane = 2
			if sides & 2:
				var h := _time_to_plane(p.x - right, v.x, 0.5 * g.x)
				if h >= 0.0 and (hit < 0.0 or h < hit):
					hit = h
					plane = 3
		if hit < 0.0 or t + hit >= life:
			break
		t += hit
		p += v * hit + 0.5 * g * hit * hit
		v += g * hit
		var salt := id + i * 97
		if plane == 1:
			p.y = floor_y
			if mode == 3 or mode == 4:
				contacts.append([t, p, Vector2.ZERO, "kill" if mode == 4 else "stop", on_wall, false])
				break
			var e := 0.0 if mode == 2 else float(fl.bounce) / 100.0 * (1.0 + float(fl.bounce_random) / 100.0 * (_bounce_hash(salt) * 2.0 - 1.0))
			v = Vector2(v.x * (1.0 - float(fl.friction) / 100.0), -v.y * e)
			var motion := "slide" if absf(v.y) < 5.0 else ("stop" if i == 11 else "flight")
			contacts.append([t, p, v, motion, on_wall, mode == 1])
			if motion != "flight":
				break
		else:
			p.x = left if plane == 2 else right
			if wall_mode == 3 or wall_mode == 4:
				contacts.append([t, p, Vector2.ZERO, "kill" if wall_mode == 4 else "stop", on_wall, false])
				break
			var e := 0.0 if wall_mode == 2 else float(wl.bounce) / 100.0 * (1.0 + float(wl.bounce_random) / 100.0 * (_bounce_hash(salt + 31) * 2.0 - 1.0))
			v = Vector2(-v.x * e, v.y * (1.0 - float(wl.friction) / 100.0))
			if absf(v.x) < 5.0:
				v.x = 0.0
				on_wall = true
			contacts.append([t, p, v, "stop" if i == 11 else "flight", on_wall, wall_mode == 1])
			if i == 11:
				break
	return contacts


func _wall_sides() -> int:
	return [3, 1, 2][maxi(WALL_SIDES.find(String(config.walls.get("sides", "both"))), 0)]


func _wall_clamp(x: float) -> float:
	if FLOOR_MODES.find(config.walls.mode) > 0:
		var sides := _wall_sides()
		if sides & 1:
			x = maxf(x, float(config.walls.left))
		if sides & 2:
			x = minf(x, float(config.walls.right))
	return x


# 描画と同じ粒番号と衝突番号を使い、符号なし整数の下位31ビットだけを残す。
static func _bounce_hash(n: int) -> float:
	const MASK := 0x7fffffff
	n = ((n << 13) ^ n) & MASK
	var inner := (((n * n) & MASK) * 15731 + 789221) & MASK
	return float((n * inner + 1376312589) & MASK) / 2147483647.0


# 面に着くまでの時間：c + b τ + a τ² = 0（c ≤ 0 の側から面へ向かう）。着かなければ -1。
static func _time_to_plane(c: float, b: float, a: float) -> float:
	if c > 0.0:
		return -1.0
	if absf(a) > 1e-5:
		var d := b * b - 4.0 * a * c
		if d < 0.0:
			return -1.0
		var s := sqrt(d)
		var r1 := (-b - s) / (2.0 * a)
		var r2 := (-b + s) / (2.0 * a)
		var lo := minf(r1, r2)
		var hi := maxf(r1, r2)
		return lo if lo > 1e-4 else (hi if hi > 1e-4 else -1.0)
	if absf(b) > 1e-5:
		var r := -c / b
		return r if r > 1e-4 else -1.0
	return -1.0


func _acceleration() -> Vector2:
	var wa := deg_to_rad(float(config.wind_angle))
	return Vector2(0, float(config.gravity)) + Vector2(sin(wa), -cos(wa)) * float(config.wind)


# 親が画面に描かれる位置と、子に引き継ぐ運動の速さを返す。
func _parent_state(parent: Array, age: float, path: Variant = null,
		speed_samples: PackedFloat32Array = PackedFloat32Array()) -> Array:
	var p0: Vector2 = parent[0]
	var v0: Vector2 = parent[4]
	var life := float(parent[3])
	var g := _acceleration()
	var drag := float(config.air_resistance)
	var pos: Vector2
	var vel: Vector2
	if FLOOR_MODES.find(config.floor.mode) > 0 or FLOOR_MODES.find(config.walls.mode) > 0:
		var contacts: Array = _floor_path(parent, maxi(0, _births.find(parent))) if path == null else path
		var p := p0
		var v := v0
		var rest := age
		var motion := "flight"
		var on_wall := false
		for hit: Array in contacts:
			if float(hit[0]) > age:
				break
			rest = age - float(hit[0])
			p = hit[1]
			v = hit[2]
			motion = hit[3]
			on_wall = hit[4]
		match motion:
			"slide":
				var friction := maxf(float(config.floor.friction) / 100.0, 0.0)
				var k := friction * 10.0
				var travel := (1.0 - exp(-k * rest)) / k if k > 0.0 else rest
				var x := _wall_clamp(p.x + v.x * travel)
				pos = Vector2(x, p.y)
				vel = Vector2(v.x * exp(-k * rest) if x == p.x + v.x * travel else 0.0, 0.0)
			"flight":
				var ge := Vector2(0.0, g.y) if on_wall else g
				pos = p + v * rest + 0.5 * ge * rest * rest
				vel = v + ge * rest
			_:
				pos = p
				vel = v
	else:
		var travel := age
		if not (config.velocity_over_life as Array).is_empty():
			if speed_samples.is_empty():
				speed_samples = _speed_samples()
			travel = 0.0
			var dt := age / 16.0
			for i in 16:
				var t := (i + 0.5) * dt
				var sample := clampf(t / life, 0.0, 1.0) * (CURVE_WIDTH - 1)
				var left := floori(sample)
				var right := mini(left + 1, CURVE_WIDTH - 1)
				travel += lerpf(speed_samples[left], speed_samples[right], sample - left) * exp(-drag * t) * dt
		elif drag > 0.0:
			travel = (1.0 - exp(-drag * age)) / drag
		pos = p0 + v0 * travel + 0.5 * g * age * age
		vel = v0 * exp(-drag * age) + g * age
	var md: Dictionary = config.meander
	if float(md.direction) > 0.0 or float(md.speed) > 0.0:
		var turn := _meander(parent, age, maxi(0, _births.find(parent)), speed_samples)
		pos += turn[0]
		vel += turn[1]
		if FLOOR_MODES.find(config.floor.mode) > 0:
			pos.y = minf(pos.y, float(config.floor.y))
		pos.x = _wall_clamp(pos.x)
	pos += Vector2(float(config.drift_x), float(config.drift_y)) * age
	var now := float(parent[2]) + age
	var tb: Dictionary = config.turbulence
	if float(tb.position) > 0.0 or float(tb.spin) > 0.0:
		var wa := deg_to_rad(float(config.wind_angle))
		var wind := Vector2(sin(wa), -cos(wa)) * float(config.wind) * float(tb.move_with_wind) / 100.0
		var xy := (p0 - wind * age + Vector2(float(tb.offset_x), float(tb.offset_y))) * float(tb.scale) / 100.0
		var q := Vector3(xy.x, xy.y, (now * float(tb.evolution_speed) + float(tb.evolution_offset)) * 0.5)
		var oct := clampi(int(tb.complexity), 1, 8)
		var mult := float(tb.octave_multiplier) / 100.0
		var step := float(tb.octave_scale)
		var push := Vector2(_fractal(q, oct, mult, step), _fractal(q + Vector3(31.7, 47.3, 0.0), oct, mult, step))
		pos += push * float(tb.position) * minf(age, 1.0) * (float(parent[6]) if parent.size() > 6 else 1.0)
	var field: Dictionary = config.field
	var amount := float(field.amount)
	if amount != 0.0 and (amount > 0.0 or float(field.affect_size) > 0.0 or float(field.affect_opacity) > 0.0):
		var xy := pos * (float(field.scale) / 100.0)
		var q := Vector3(xy.x, xy.y, now * float(field.evolution_speed) * 0.5)
		pos += Vector2(_fractal(q, 3, 0.5, 2.0), _fractal(q + Vector3(19.1, 7.7, 0.0), 3, 0.5, 2.0)) * amount
	for sphere: Dictionary in config.spheres:
		pos += _sphere_push(pos, sphere, float(config.sphere_feather) / 100.0)
	for force: Dictionary in config.forces:
		var moved := _apply_force(pos, vel, age, force, float(config.sphere_feather) / 100.0)
		pos = moved[0]
		vel = moved[1]
	return [pos, vel]


# うろつき（シェーダーの meander_matrix と同じ式）。[位置のずれ, 速さのずれ]。
func _meander(parent: Array, age: float, index: int, speed_samples: PackedFloat32Array) -> Array:
	var md: Dictionary = config.meander
	var v0: Vector2 = parent[4]
	var life := maxf(float(parent[3]), 0.001)
	var id := index * 7 + int(config.seed) * 7919
	var base := float(id % 997) * 1.37
	var base2 := float(id % 991) * 2.11 + 50.0
	var turn := deg_to_rad(float(md.direction))
	var amount := float(md.speed) / 100.0
	var freq := float(md.frequency)
	var drag := float(config.air_resistance)
	if speed_samples.is_empty() and not (config.velocity_over_life as Array).is_empty():
		speed_samples = _speed_samples()
	var weight := func(t: float) -> float:
		var w := exp(-drag * t)
		if not speed_samples.is_empty():
			var sample := clampf(t / life, 0.0, 1.0) * (CURVE_WIDTH - 1)
			var left := floori(sample)
			var right := mini(left + 1, CURVE_WIDTH - 1)
			w *= lerpf(speed_samples[left], speed_samples[right], sample - left)
		return w
	var sum_c := 0.0
	var sum_s := 0.0
	var dt := age / 16.0
	for i in 16:
		var t := (i + 0.5) * dt
		var a := turn * _noise3(Vector3(base, base2, t * freq))
		var k := maxf(1.0 + amount * _noise3(Vector3(base2, base, t * freq + 13.0)), 0.0)
		var w: float = weight.call(t) * dt
		sum_c += (k * cos(a) - 1.0) * w
		sum_s += k * sin(a) * w
	var offset := Vector2(sum_c * v0.x - sum_s * v0.y, sum_s * v0.x + sum_c * v0.y)
	var a_now := turn * _noise3(Vector3(base, base2, age * freq))
	var k_now := maxf(1.0 + amount * _noise3(Vector3(base2, base, age * freq + 13.0)), 0.0)
	var turned := v0.rotated(a_now) * k_now
	return [offset, (turned - v0) * float(weight.call(age))]


# 速度はシェーダーに渡した64点と同じ精度、並びにする。
func _speed_samples() -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	var points: Array = config.velocity_over_life
	if not points.is_empty():
		for i in CURVE_WIDTH:
			samples.append(curve_at(points, float(i) / (CURVE_WIDTH - 1), 1.0))
	return samples


# 球の力を描画と同じ順番で足せるよう、今の座標から押す量を求める。
static func _sphere_push(pos: Vector2, sphere: Dictionary, feather: float) -> Vector2:
	var radius := float(sphere.get("radius", 0.0))
	var strength := float(sphere.get("strength", 0.0))
	if radius <= 0.0 or strength == 0.0:
		return Vector2.ZERO
	var delta := pos - Vector2(float(sphere.get("x", 0.0)), float(sphere.get("y", 0.0)))
	var distance := delta.length()
	if distance < 0.001:
		delta = Vector2.UP
		distance = 1.0
	var inner := radius * (1.0 - feather)
	var weight := 1.0 - smoothstep(inner, radius, distance) if inner < radius else float(distance < radius)
	return delta / distance * strength * weight


# 力の場を1つ掛ける（シェーダーの apply_force と同じ式）。[位置, 速さ]。
# 重みは今の位置で決める。速さは重みの変化を除いた近似。
static func _apply_force(pos: Vector2, vel: Vector2, age: float, force: Dictionary, feather: float) -> Array:
	var center := Vector2(float(force.get("x", 0.0)), float(force.get("y", 0.0)))
	var strength := float(force.get("strength", 0.0))
	var radius := float(force.get("radius", 0.0))
	var delta := pos - center
	var weight := 1.0
	if radius > 0.0:
		var distance := delta.length()
		var inner := radius * (1.0 - feather)
		weight = 1.0 - smoothstep(inner, radius, distance) if inner < radius else float(distance < radius)
	if weight <= 0.0:
		return [pos, vel]
	match String(force.get("kind", "attract")):
		"vortex":
			var turn := deg_to_rad(strength)
			var pull := float(force.get("pull", 0.0))
			var angle := turn * age * weight
			var keep := exp(-pull * age * weight)
			var moved := delta.rotated(angle) * keep
			vel = vel.rotated(angle) * keep + Vector2(-moved.y, moved.x) * turn * weight - moved * pull * weight
			delta = moved
		"repel":
			var factor := maxf(1.0 + strength * age * weight, 0.0)
			vel = vel * factor + delta * (strength * weight if factor > 0.0 else 0.0)
			delta *= factor
		_:
			var factor := exp(minf(-strength * age * weight, FORCE_EXP_LIMIT))
			delta *= factor
			vel = vel * factor - delta * strength * weight
	return [center + delta, vel]


# シェーダーと同じ雑音。升目の値は 32bit の整数の計算で決める（GPU と同じ結果になる）。
static func _hash3(p: Vector3) -> float:
	const M := 0xffffffff
	var x := int(p.x) & M
	var y := int(p.y) & M
	var z := int(p.z) & M
	var h := ((x * 73856093) & M) ^ ((y * 19349663) & M) ^ ((z * 83492791) & M)
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & M
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & M
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777216.0


static func _noise3(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	var u := f * f * (Vector3.ONE * 3.0 - 2.0 * f)
	var x00 := lerpf(_hash3(i), _hash3(i + Vector3(1, 0, 0)), u.x)
	var x10 := lerpf(_hash3(i + Vector3(0, 1, 0)), _hash3(i + Vector3(1, 1, 0)), u.x)
	var x01 := lerpf(_hash3(i + Vector3(0, 0, 1)), _hash3(i + Vector3(1, 0, 1)), u.x)
	var x11 := lerpf(_hash3(i + Vector3(0, 1, 1)), _hash3(i + Vector3(1, 1, 1)), u.x)
	return lerpf(lerpf(x00, x10, u.y), lerpf(x01, x11, u.y), u.z) * 2.0 - 1.0


static func _fractal(p: Vector3, octaves: int, mult: float, scale_step: float) -> float:
	var sum := 0.0
	var amp := 1.0
	var norm := 0.0
	for i in octaves:
		sum += _noise3(p) * amp
		norm += amp
		amp *= mult
		p = Vector3(p.x * scale_step, p.y * scale_step, p.z * 1.3) + Vector3(17.3, 9.1, 0.0)
	return sum / norm if norm > 0.0 else 0.0


static func _hash2(p: Vector2, seed_value: int) -> float:
	return fposmod(sin((p + Vector2.ONE * seed_value).dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)


# 数値の型をそろえ、描画側が扱える有限な範囲かを先に確かめる。
static func _num(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high


# 既定値の型に従い、誤入力の項目名を返す。
static func _typed_problem(settings: Dictionary, defaults: Dictionary) -> String:
	for key: Variant in settings:
		if not key is String or not defaults.has(key):
			return "使えない粒子の設定があります：%s" % str(key)
		var sample: Variant = defaults[key]
		var value: Variant = settings[key]
		if sample is int or sample is float:
			if not _num(value, -2147483647.0, 2147483647.0):
				return "%s は有限の数値を指定してください。" % key
		elif typeof(value) != typeof(sample):
			return "%s の設定の型が違います。" % key
	return ""


# キーの時刻、並び、曲線の値を検査する。
static func _valid_keys(points: Array, axes: int, last_time: float, mode: String) -> bool:
	if points.size() > MAX_KEYS:
		return false
	var previous := -1.0
	for row: Variant in points:
		if not row is Array or row.size() != axes or not _num(row[0], 0.0, last_time) or float(row[0]) <= previous:
			return false
		previous = float(row[0])
		if mode == "color":
			if not row[1] is String or not Color.html_is_valid(row[1]):
				return false
		else:
			var low := 0.0 if mode == "rate" else -100000.0
			var high := float(MAX_PARTICLES) if mode == "rate" else 100000.0
			for axis in range(1, axes):
				if not _num(row[axis], low, high):
					return false
	return true


# 発生源の画像と、そこから使う明るさの地図の設定を調べる。
static func _emitter_problem(emitter: Dictionary) -> String:
	var problem := _typed_problem(emitter, {"kind": "point", "width": 0.0, "height": 0.0,
		"x2": 0.0, "y2": 0.0, "columns": 1, "rows": 1, "fill": true, "step": 1, "maps": {}, "wipe": {}, "text": {}, "target": ""})
	if not problem.is_empty():
		return problem
	if not KINDS.has(emitter.get("kind", "point")):
		return "発生源の種類を選んでください。"
	if emitter.get("kind") == "text":
		var options: Dictionary = emitter.get("text", {})
		problem = _typed_problem(options, {"value": "", "size": 96.0, "color": "", "style": "", "font": ""})
		if not problem.is_empty():
			return problem
		var value := String(options.get("value", ""))
		var size: Variant = options.get("size", 96)
		if value.strip_edges().is_empty() or value.length() > 256 or value.count("\n") >= 6:
			return "文字は空白以外を含む256文字・6行以内にしてください。"
		if not _num(size, 8.0, 256.0) or not Color.html_is_valid(options.get("color", "#ffffffff")):
			return "文字の大きさ（8〜256）と色を確認してください。"
		if options.get("style", "regular") not in ["regular", "bold", "mono"] or not font_path_valid(options.get("font", "")):
			return "標準・太字・等幅か、TTF・OTF・TTCの書体を選んでください。"
	for field in ["columns", "rows", "step"]:
		var value: Variant = emitter.get(field, 1)
		if not _num(value, 1.0, 4096.0) or float(value) != floorf(float(value)):
			return "%s は 1〜4096 の整数です。" % field
	var maps: Dictionary = emitter.get("maps", {})
	problem = _typed_problem(maps, {"image": "", "birth": "", "size": 0.0, "velocity": 0.0, "turbulence": 0.0, "invert": false})
	if not problem.is_empty():
		return problem
	if not MAP_BIRTHS.has(maps.get("birth", "none")) or not png_path(maps.get("image", "")):
		return "明るさの地図にはPNGと有効な出る順を指定してください。"
	var wipe: Dictionary = emitter.get("wipe", {})
	if not wipe.is_empty() and emitter.get("kind") not in IMAGE_KINDS:
		return "元絵を消すには、発生源をPNGか文字か舞台の物にしてください。"
	problem = _typed_problem(wipe, {"angle": 0.0, "start": 0.0, "duration": 1.0, "feather": 0.0})
	if not problem.is_empty():
		return problem
	if not _num(wipe.get("duration", 1.0), 0.0, 600.0) or not _num(wipe.get("start", 0.0), 0.0, 36000.0):
		return "ワイプの始まりと長さを確認してください。"
	return ""


# 外部書体は動的フォントを使い、作品の場所から解決したパスだけを開く。
static func font_path_valid(path: String) -> bool:
	return path.is_empty() or path.get_extension().to_lower() in FONT_EXTENSIONS


static func load_font(path: String) -> FontFile:
	if path.is_empty() or not font_path_valid(path):
		return null
	var input := FileAccess.open(path, FileAccess.READ)
	if input == null or input.get_length() > MAX_FONT_BYTES:
		return null
	var signature := input.get_buffer(4)
	if (signature != PackedByteArray([0, 1, 0, 0])
			and signature.get_string_from_ascii() not in ["OTTO", "ttcf", "true"]):
		return null
	input = null
	var font := FontFile.new()
	if font.load_dynamic_font(path) != OK:
		return null
	font.allow_system_fallback = false
	return font


# 台本ではPNGを指す。作品への相対パスの解決は読み込み側に任せる。
static func png_path(path: String) -> bool:
	return path.is_empty() or path.get_extension().to_lower() == "png"


# 作品と戦闘地図で同じPNG参照を収集できるよう、書き換える辞書と項目名を返す。
static func asset_fields(track: Dictionary) -> Array[Dictionary]:
	var gpu := _dictionary_or_empty(track.get("gpu"))
	var emitter := _dictionary_or_empty(gpu.get("emitter"))
	var maps := _dictionary_or_empty(emitter.get("maps"))
	var children := _dictionary_or_empty(gpu.get("children"))
	var fields: Array[Dictionary] = [
		{"owner": track, "key": "source", "slot": "source", "label": "粒子の発生源"},
		{"owner": maps, "key": "image", "slot": "gpu/map", "label": "粒の明るさの地図"},
	]
	if emitter.get("kind") == "text":
		var options := _dictionary_or_empty(emitter.get("text"))
		fields.append({"owner": options, "key": "font", "slot": "gpu/font", "label": "文字の書体", "kind": "gpu_font"})
	if gpu.get("sprite") != "source":
		fields.append({"owner": gpu, "key": "sprite", "slot": "gpu/sprite", "label": "粒の画像"})
	if children.get("sprite") != "source":
		fields.append({"owner": children, "key": "sprite", "slot": "gpu/child", "label": "子の粒の画像"})
	return fields


# 壊れた台本でも素材の検査を中断せず、読み飛ばす。
static func _dictionary_or_empty(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 力の場の検査。
static func _forces_problem(forces: Array) -> String:
	if forces.size() > MAX_FORCES:
		return "力の場は %d つまでです。" % MAX_FORCES
	for force: Variant in forces:
		if not force is Dictionary:
			return "力の場には種類・位置・強さを指定してください。"
		var problem := _typed_problem(force, FORCE_DEFAULTS)
		if not problem.is_empty():
			return problem
		if not FORCE_KINDS.has(force.get("kind", "")):
			return "力の場の種類は %s のどれかです。" % ", ".join(FORCE_KINDS)
		if not _num(force.get("x", 0.0), -100000.0, 100000.0) or not _num(force.get("y", 0.0), -100000.0, 100000.0) \
				or not _num(force.get("strength", 0.0), -100000.0, 100000.0) or not _num(force.get("radius", 0.0), 0.0, 100000.0) \
				or not _num(force.get("pull", 0.0), 0.0, 1000.0):
			return "力の場は 位置・強さ -100000〜100000、範囲 0〜100000、吸い込み 0〜1000 で指定してください。"
	return ""


# 設定の検査。問題が無ければ空の文字。
static func validate(settings: Variant) -> String:
	if not settings is Dictionary:
		return "粒の設定が辞書ではありません。"
	var problem := _typed_problem(settings, DEFAULTS)
	if not problem.is_empty():
		return problem
	for pair: Array in [["turbulence", TURBULENCE_DEFAULTS], ["field", FIELD_DEFAULTS], ["floor", FLOOR_DEFAULTS], ["walls", WALL_DEFAULTS], ["meander", MEANDER_DEFAULTS], ["motion_blur", BLUR_DEFAULTS]]:
		problem = _typed_problem(settings.get(pair[0], {}), pair[1])
		if not problem.is_empty():
			return problem
	problem = _emitter_problem(settings.get("emitter", {}))
	if not problem.is_empty():
		return problem
	# 付いていく先の帯があるかどうかは、台本全体を見る Cuts.validate が確かめる。
	problem = _typed_problem(settings.get("attach", {}), ATTACH_DEFAULTS)
	if not problem.is_empty():
		return problem
	var full := merged(settings)
	for pair: Array in [["behavior", BEHAVIORS], ["direction", DIRECTIONS], ["shape", SHAPES], ["color_mode", COLOR_MODES]]:
		if not pair[1].has(full[pair[0]]):
			return "%s は %s のどれかです。" % [pair[0], ", ".join(pair[1])]
	if not FLOOR_MODES.has(full.floor.mode) or not FLOOR_MODES.has(full.walls.mode):
		return "床・壁の当たり方を選んでください。"
	if not WALL_SIDES.has(full.walls.sides):
		return "壁の向きは %s のどれかです。" % ", ".join(WALL_SIDES)
	if not _num(full.walls.left, -100000.0, 100000.0) or not _num(full.walls.right, -100000.0, 100000.0) or float(full.walls.left) >= float(full.walls.right):
		return "壁は 左 < 右 の位置で指定してください。"
	if not TRANSFERS.has(full.transfer):
		return "粒どうしの重ね方は %s のどれかです。" % ", ".join(TRANSFERS)
	if not _num(full.motion_blur.samples, 1.0, MAX_BLUR_SAMPLES) or float(full.motion_blur.samples) != floorf(float(full.motion_blur.samples)) \
			or not _num(full.motion_blur.shutter_angle, 0.0, 720.0) or not _num(full.motion_blur.shutter_phase, -360.0, 360.0) \
			or not _num(full.motion_blur.fps, 1.0, 240.0):
		return "動きのぶれは 回数 1〜%d、シャッターの角度 0〜720 度、開き始め -360〜360 度、fps 1〜240 で指定してください。" % MAX_BLUR_SAMPLES
	if not _num(full.meander.direction, 0.0, 360.0) or not _num(full.meander.speed, 0.0, 100.0) or not _num(full.meander.frequency, 0.0, 30.0):
		return "うろつきは 向き 0〜360 度、速さ 0〜100%、変わる速さ 0〜30 で指定してください。"
	if full.spheres.size() > 2:
		return "球の場は 2 つまでです。"
	for sphere: Variant in full.spheres:
		if not sphere is Dictionary:
			return "球の場には座標・半径・強さを指定してください。"
		problem = _typed_problem(sphere, {"x": 0.0, "y": 0.0, "radius": 0.0, "strength": 0.0})
		if not problem.is_empty():
			return problem
	problem = _forces_problem(full.forces)
	if not problem.is_empty():
		return problem
	if not _num(full.start, 0.0, 36000.0) or not _num(full.duration, 0.0, 600.0) or not _num(full.life, 0.001, 120.0):
		return "発生の時刻・長さか粒の寿命が範囲外です。"
	if not _num(full.velocity_distribution, -100.0, 100.0):
		return "初速の偏りは -100〜100% で指定してください。"
	for key in ["life_random", "velocity_random", "size_random", "opacity_random",
			"color_random", "periodicity_random"]:
		if not _num(full[key], 0.0, 100.0):
			return "%s のばらつきは 0〜100%% で指定してください。" % key
	if not _num(full.count, 0.0, MAX_PARTICLES) or not _num(full.rate, 0.0, MAX_PARTICLES) or float(full.rate) * float(full.duration) > MAX_PARTICLES:
		return "粒は %d 個までです。" % MAX_PARTICLES
	if not _valid_keys(full.rate_keys, 2, 600.0, "rate") or not _valid_keys(full.position_keys, 3, 36000.0, "position"):
		return "発生数か位置のキーを、時刻順と値の範囲を確認してください。"
	if not Color.html_is_valid(full.color) or (full.sprite != "source" and not png_path(full.sprite)):
		return "粒の色には色コード、粒の絵にはPNGを指定してください。"
	for key: String in CURVE_ROWS:
		var color := key in ["gradient", "random_gradient"]
		if not _valid_keys(full[key], 2, 1.0, "color" if color else "value"):
			return "%s の曲線は位置と値を順に指定してください。" % key
	var kids: Dictionary = full.children
	if not kids.is_empty():
		if not FOLLOW_MODES.has(kids.get("mode", "trail")) or not _num(kids.get("rate", 30.0), 0.0, 1000.0) \
				or not _num(kids.get("count", 10), 1.0, MAX_PARTICLES) \
				or not _num(kids.get("inherit_velocity", 0.0), 0.0, 100.0) or not _num(kids.get("color_from_parent", 0.0), 0.0, 100.0):
			return "子の粒の出し方・発生数・引き継ぐ量を確認してください。"
		var profile := {}
		for key: Variant in kids:
			if key in CHILD_ONLY:
				continue
			if key in ["children", "emitter", "attach"]:
				return "子の粒には発生源や付いていく先、子の粒を追加できません。"
			profile[key] = kids[key]
		problem = validate(profile)
		if not problem.is_empty():
			return "子の粒：%s" % problem
	return ""
