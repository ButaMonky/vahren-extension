# 演出の「3Dの段」の部品（#973）。SubViewport の中に Camera3D・環境光・光源・物を置き、出来た絵を output で渡す。
# 座標は演出の px（x 右・y 下・z 奥）。カメラの項目は TASK-119（カメラ制御）と同じ名前・同じ既定で、
# Z=0 の物が 2D の物と同じ位置・大きさに見える（焦点距離 1024・画面の高さ 1080）。
# 光源は AviUtl の点光源1つと違い、点・スポット・平行・面・線を、色・数・位置自由で置ける。
extends Node

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")

const SCREEN := Vector2i(1920, 1080)
const WORLD_SCALE := 0.01            # 3D の 1 単位 ＝ 100px（光の届く距離などを扱いやすい大きさにする）
const FOCAL := 1024.0
const LIGHT_TYPES := ["point", "spot", "directional", "area", "line"]
const MAX_LIGHTS := 256              # データの上の上限（実際はこれより少なくても重くなることがある）

const CAMERA_DEFAULTS := {"x": 960.0, "y": 540.0, "z": -1024.0, "target_x": 960.0, "target_y": 540.0, "target_z": 0.0,
	"tilt": 0.0, "fov": 55.6}
const LIGHT_DEFAULTS := {"type": "point", "color": "#ffffffff", "energy": 1.0, "range": 1500.0,
	"x": 960.0, "y": 300.0, "z": -400.0, "target_x": 960.0, "target_y": 540.0, "target_z": 0.0,
	"angle": 30.0, "softness": 10.0, "width": 400.0, "height": 200.0, "length": 600.0, "thickness": 6.0,
	"shadow": false, "enabled": true}
const BOARD_DEFAULTS := {"x": 960.0, "y": 540.0, "z": 0.0, "rot_x": 0.0, "rot_y": 0.0, "rot_z": 0.0, "scale": 1.0,
	"lit": true, "double_sided": true}

var output: Texture2D
var viewport: SubViewport
var camera: Camera3D
var environment: Environment
var lights: Array[Light3D] = []
var boards: Array[MeshInstance3D] = []

var _scene: Dictionary = {}
var _root3d: Node3D


# 3Dの段のデータで中を作り直す。
# {"camera": {...}, "ambient": {"color": "#303040", "energy": 0.4}, "lights": [...], "boards": [{"texture": Texture2D, ...}]}
func setup(scene: Dictionary, size := SCREEN) -> void:
	_clear()
	_scene = scene
	viewport = SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	add_child(viewport)
	_root3d = Node3D.new()
	viewport.add_child(_root3d)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 2000.0
	_root3d.add_child(camera)
	camera.current = true
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var world := WorldEnvironment.new()
	world.environment = environment
	_root3d.add_child(world)
	for data: Dictionary in scene.get("lights", []):
		var light := _make_light(data)
		if light != null:
			lights.append(light)
			_root3d.add_child(light)
	for data: Dictionary in scene.get("boards", []):
		var board := _make_board(data)
		boards.append(board)
		_root3d.add_child(board)
	output = viewport.get_texture()
	update(0.0)


# 時刻 time の値（キー込み）で、カメラ・環境光・光源・板を置き直す。
func update(time: float) -> void:
	_apply_camera(values_at(_scene.get("camera", {}), CAMERA_DEFAULTS, time))
	var ambient: Dictionary = _scene.get("ambient", {})
	environment.ambient_light_color = Color(String(ambient.get("color", "#30303a")))
	environment.ambient_light_energy = float(ambient.get("energy", 0.5))
	var light_data: Array = _scene.get("lights", []).filter(func(d: Variant) -> bool: return d is Dictionary and LIGHT_TYPES.has(String(d.get("type", "point"))))
	for i in lights.size():
		_apply_light(lights[i], values_at(light_data[i], LIGHT_DEFAULTS, time))
	var board_data: Array = _scene.get("boards", [])
	for i in boards.size():
		_apply_board(boards[i], values_at(board_data[i], BOARD_DEFAULTS, time))


func _clear() -> void:
	if viewport != null:
		remove_child(viewport)
		viewport.queue_free()
	viewport = null
	lights.clear()
	boards.clear()
	output = null


# 演出の px の点を 3D の位置に（x 右・y 下・z 奥 → Godot の x 右・y 上・-z 奥）。
static func to_world(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, -y, -z) * WORLD_SCALE


static func values_at(data: Dictionary, defaults: Dictionary, time: float) -> Dictionary:
	var values := defaults.duplicate()
	values.merge(data.get("properties", data), true)
	var keys: Dictionary = data.get("keys", {})
	for key: String in keys:
		if keys[key] is Array and not keys[key].is_empty():
			values[key] = Motion.sample(keys[key], time, "", keys, key, data)
	return values


func _apply_camera(v: Dictionary) -> void:
	var from := to_world(float(v.x), float(v.y), float(v.z))
	var target := to_world(float(v.target_x), float(v.target_y), float(v.target_z))
	if from.is_equal_approx(target):
		target = from + Vector3(0, 0, -1)
	var forward := (target - from).normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.999 else Vector3.BACK
	camera.global_transform = Transform3D(Basis.looking_at(forward, up), from)
	camera.rotate_object_local(Vector3.BACK, deg_to_rad(float(v.tilt)))
	camera.fov = clampf(float(v.fov), 1.0, 170.0)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT


func _make_light(data: Dictionary) -> Light3D:
	match String(data.get("type", "point")):
		"point":
			return OmniLight3D.new()
		"spot":
			return SpotLight3D.new()
		"directional":
			return DirectionalLight3D.new()
		"area", "line":
			return AreaLight3D.new()
	return null


# 光源を置く。面・線は AreaLight3D（線は長さ×太さの細長い面＝蛍光灯・ネオン管）。
func _apply_light(light: Light3D, v: Dictionary) -> void:
	light.visible = bool(v.enabled)
	light.light_color = Color(String(v.color)) if v.color is String else v.color
	light.light_energy = float(v.energy)
	light.shadow_enabled = bool(v.shadow)
	var at := to_world(float(v.x), float(v.y), float(v.z))
	var target := to_world(float(v.target_x), float(v.target_y), float(v.target_z))
	if light is OmniLight3D:
		light.position = at
		light.omni_range = float(v.range) * WORLD_SCALE
		light.omni_attenuation = 1.0
		return
	# 向きのある光：位置から目標へ向ける（-Z が光の向き）。
	var forward := target - at
	if forward.length() < 0.0001:
		forward = Vector3(0, 0, 1)
	var up := Vector3.UP if absf(forward.normalized().dot(Vector3.UP)) < 0.999 else Vector3.BACK
	light.global_transform = Transform3D(Basis.looking_at(forward.normalized(), up), at)
	if light is SpotLight3D:
		light.spot_range = float(v.range) * WORLD_SCALE
		light.spot_angle = clampf(float(v.angle), 0.1, 89.0)
		light.spot_angle_attenuation = maxf(0.05, float(v.softness) / 10.0)
	elif light is AreaLight3D:
		var line: bool = String(v.type) == "line"
		var size := Vector2(float(v.length), float(v.thickness)) if line else Vector2(float(v.width), float(v.height))
		light.area_size = size * WORLD_SCALE
		light.area_range = float(v.range) * WORLD_SCALE
		light.area_normalize_energy = false


func _make_board(data: Dictionary) -> MeshInstance3D:
	var props: Dictionary = data.get("properties", data)
	var texture: Texture2D = props.get("texture")
	var size := Vector2(texture.get_size()) if texture != null else Vector2(float(props.get("width", 200)), float(props.get("height", 200)))
	var quad := QuadMesh.new()
	quad.size = size * WORLD_SCALE
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = Color(String(props.get("color", "#ffffffff")))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.roughness = float(props.get("roughness", 0.8))
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if bool(props.get("lit", true)) else BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED if bool(props.get("double_sided", true)) else BaseMaterial3D.CULL_BACK
	quad.material = material
	var board := MeshInstance3D.new()
	board.mesh = quad
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	return board


func _apply_board(board: MeshInstance3D, v: Dictionary) -> void:
	board.position = to_world(float(v.x), float(v.y), float(v.z))
	board.rotation = Vector3(deg_to_rad(-float(v.rot_x)), deg_to_rad(-float(v.rot_y)), deg_to_rad(-float(v.rot_z)))
	board.scale = Vector3.ONE * float(v.scale)


# 保存の形の検査。問題が無ければ空の文字。
static func validate(scene: Variant) -> String:
	if not scene is Dictionary:
		return "3Dの段のデータが辞書ではありません。"
	var list: Variant = scene.get("lights", [])
	if not list is Array:
		return "光源の一覧が配列ではありません。"
	if list.size() > MAX_LIGHTS:
		return "光源は %d 個までです。" % MAX_LIGHTS
	for light: Variant in list:
		if not light is Dictionary:
			return "光源の形が違います。"
		var props: Dictionary = light.get("properties", light)
		var kind := String(props.get("type", light.get("type", "point")))
		if kind not in LIGHT_TYPES:
			return "知らない光源の種類です：%s" % kind
		if float(props.get("energy", 1.0)) < 0.0 or float(props.get("range", 1.0)) <= 0.0:
			return "光源の強さは 0 以上、届く距離は 0 より大きくしてください。"
	var cam: Dictionary = scene.get("camera", {})
	var c := CAMERA_DEFAULTS.duplicate()
	c.merge(cam.get("properties", cam), true)
	if Vector3(c.x, c.y, c.z).is_equal_approx(Vector3(c.target_x, c.target_y, c.target_z)):
		return "カメラの位置と目標が同じ点です。"
	return ""
