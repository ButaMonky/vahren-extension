# 出火した建物の炎と煙。形と明暗はC++で事前生成し、戦場内で共有する。
# 風は画面の右向きを正とし、飛んでいる粒も加速で緩やかに曲げる。
extends RefCounted

const Pixels = preload("res://scripts/smoke_pixels.gd")
const COLORS := [Color("897c73"), Color("e3eeee"), Color("393644"), Color("ac9b99")]
var _textures := {}
var _materials := {}
var _animation := CanvasItemMaterial.new()
var _wind := 0.0


func _init() -> void:
	_animation.particles_animation = true
	_animation.particles_anim_h_frames = 8
	_animation.particles_anim_v_frames = 1
	_animation.particles_anim_loop = false


# 明示値がない旧作は用途を優先。一般の出火には木煙を用いる。
func style_for(definition: Dictionary, key: String) -> int:
	var selected := int(definition.get("smoke_style", -1))
	if selected >= 0 and selected < 4:
		return selected
	var label := (key + " " + str(definition.get("name", ""))).to_lower()
	for part in ["factory", "oil_", "tank_", "truck", "工場", "燃料"]:
		if label.contains(part):
			return 2
	for part in ["candy", "cookie", "お菓子", "おかし"]:
		if label.contains(part):
			return 3
	if definition.get("tree", false) or label.contains("tree") or label.contains("草"):
		return 1
	return 0


func _texture(style: int) -> Texture2D:
	if not _textures.has(style):
		var image: Image
		if style < 0:
			image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
			image.fill(Color.WHITE)
			image.set_pixel(0, 0, Color.TRANSPARENT)
			image.set_pixel(3, 3, Color.TRANSPARENT)
		else:
			var data: String = Pixels.DATA[style]
			image = Image.create_from_data(128, 16, false, Image.FORMAT_LA8, data.hex_decode())
		_textures[style] = ImageTexture.create_from_image(image)
	return _textures[style]


func _gravity(style: int) -> Vector3:
	return Vector3(_wind * (20.0 if style < 0 else 34.0), -30 if style < 0 else -12, 0)


func set_wind(value: float) -> void:
	_wind = clampf(value, -1.0, 1.0)
	for key: Vector2i in _materials:
		_materials[key].gravity = _gravity(key.x)


func _material(style: int, span: int) -> ParticleProcessMaterial:
	var key := Vector2i(style, span)
	if _materials.has(key):
		return _materials[key]
	var fire := style < 0
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(10 * span, 5 * span, 0)
	m.direction = Vector3(0, -1, 0)
	m.spread = 15.0 if fire else float([19, 9, 12, 25][style])
	m.gravity = _gravity(style)
	m.initial_velocity_min = 15 if fire else float([14, 19, 11, 13][style])
	m.initial_velocity_max = 35 if fire else m.initial_velocity_min + 11
	m.scale_min = 0.8 if fire else 0.68 + span * 0.06
	m.scale_max = 2.0 if fire else 1.12 + span * 0.10
	var g := Gradient.new()
	if fire:
		g.set_color(0, Color(1.0, 0.95, 0.5, 1.0))
		g.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
		g.add_point(0.4, Color(1.0, 0.5, 0.1, 0.9))
	else:
		m.anim_speed_min = 0.95
		m.anim_speed_max = 1.0
		var tint: Color = COLORS[style]
		g.set_color(0, Color(tint, 0))
		g.add_point(0.23, Color(tint, float([0.62, 0.43, 0.83, 0.72][style])))
		g.set_color(1, Color(tint.lightened(0.24), 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	_materials[key] = m
	return m


# 占有面積の平方根に従う。共有材質の種類と極端に大きな建物の粒子数を制限。
func create_pair(foot: Vector2, size: float, style: int) -> Array:
	var width := clampf(sqrt(maxf(size, 1.0)), 1.0, 12.0)
	var result := []
	for index: int in [-1, clampi(style, 0, 3)]:
		var pt := GPUParticles2D.new()
		pt.texture = _texture(index)
		pt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if index >= 0:
			pt.material = _animation
		pt.amount = int((60 if index < 0 else 12) * width)
		pt.lifetime = 0.9 if index < 0 else 2.6
		pt.position = foot + Vector2(0, -10 * width)
		pt.z_index = 2
		# 放出域、寿命中の最大速度・風・画像の半径を含む。従来の固定矩形で画面外の火まで更新しない。
		var span := roundi(width)
		var extent := Vector2(10*span+26,5*span+54) if index<0 else Vector2(10*span+194,5*span+162)
		pt.visibility_rect = Rect2(-extent,2.0*extent)
		pt.process_material = _material(index, roundi(width))
		result.append(pt)
	return result
