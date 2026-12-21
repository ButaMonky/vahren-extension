# カットエディターの「モデルファイル」に置いた MMD のモデル（PMX/PMD）と動き（VMD）を描く部品（#683・#1652）。
# AviUtl2 にも「モデルファイル」の物（.obj）があるので、その物の読み込み先に PMX/PMD を足した形にする。
# 2D の物はカメラ制御を「基準点のまわりだけ正しい透視」の 2D 行列で近似するが（cutscene_camera_control.gd）、
# モデルは本物の 3D で描く：SubViewport の中に Camera3D を置き、カメラ制御のカメラ（位置・向き・傾き・焦点距離、
# 手ぶれなどカメラの効果を掛けた後の値）をそのまま写す。カメラ制御が無いときは標準のカメラ
# （目標点の 1024px 手前、Z=0 の物が今までと同じ位置・大きさ）で描く。置き方の計算は cutscene_mmd_place.gd。
# キャンバス（cutscene_canvas.gd）が、モデルの物が出たときに1つだけ作って持つ。
extends Node

const Place := preload("cutscene_mmd_place.gd")
const CameraControl := preload("cutscene_camera_control.gd")
const Lights := preload("cutscene_camera_lights.gd")
const ModelNode := preload("res://scripts/strategy/mmd/mmd_model.gd")
const Vmd := preload("res://scripts/strategy/mmd/mmd_vmd.gd")

const STAGE := Place.STAGE
const UNIT_PX := Place.UNIT_PX
const WORLD_SCALE := Place.WORLD_SCALE
const FPS := Place.FPS
const FLIP := Place.FLIP
# これより短い時間の進みなら物理を続けてすすめ、長い・戻るときは置き直して落ち着かせる。
const PHYSICS_STEP_LIMIT := 0.25
const PHYSICS_SETTLE := 0.5
# 絵の範囲を求めるとき、骨の位置とメッシュの箱に足す余白（割合）。
const BOUNDS_MARGIN := 0.15
# カメラ制御の光源が無いときの MMD の標準の照明（MMD の座標の光の進む向き）。
const MMD_LIGHT_DIRECTION := Vector3(-0.5, -1.0, 0.5)
# カメラ制御の光源を Godot の光にするときの、点光源・スポット光源の届く距離（px）。
const LIGHT_RANGE := 8192.0

# 描いたら知らせる（描画面に描き写している物は、モデルの絵が出来てからもう一度描く）。
signal rendered

var _entries := {}      # 帯の ID → 描く部品の中身
var _failed := {}       # 読めなかったファイル → 理由（毎回読み直さない）
var _pending := false


# ---------- 描く部品 ----------

func _process(_delta: float) -> void:
	# しばらく使っていないモデルは片付ける（帯を消した・場面を変えた）。
	var now := Engine.get_process_frames()
	for id: Variant in _entries.keys():
		if now - int(_entries[id].used) > 120:
			_drop(id)


# frame（採時の値、frame.model がある物）の絵。{"texture", "region"（絵の中の範囲）, "foot"（範囲の中の基準点）}。
# 読めない・カメラから見えないときは空。
func art(frame: Dictionary) -> Dictionary:
	var data: Dictionary = frame.get("model", {})
	if data.is_empty():
		return {}
	var id: Variant = frame.get("id", "")
	var entry := _entry(id, data)
	if entry.is_empty():
		return {}
	entry.used = Engine.get_process_frames()
	_pose(entry, data)
	var place := Place.model_transform(data.placement)
	var node: Node3D = entry.node
	node.transform = place
	entry.camera.transform = Place.camera_transform(data.camera)
	entry.camera.fov = Place.vertical_fov(float(data.camera.focal))
	_light(entry, data.camera)
	var signature := [data.placement, data.camera, data.time, data.motion, data.physics]
	if entry.get("signature") != signature:
		entry.signature = signature
		entry.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_announce()
	var bounds := screen_bounds(entry, data)
	if not bounds.has_area():
		return {}
	var region := Rect2(bounds.position.floor(), Vector2.ZERO).expand(bounds.end.ceil())
	var foot := Vector2(float(frame.get("pose", {}).get("x", 0.0)), float(frame.get("pose", {}).get("y", 0.0)))
	return {"texture": entry.viewport.get_texture(), "region": region, "foot": foot - region.position}


# 読めなかった理由（読めた・まだ読んでいないなら空）。
func problem(path: String) -> String:
	return String(_failed.get(path, ""))


# 帯 id の Godot の 3D の物（試験と調べ物用）。無ければ null。
func model_node(id: Variant) -> Node3D:
	return _entries.get(id, {}).get("node")


func viewport_of(id: Variant) -> SubViewport:
	return _entries.get(id, {}).get("viewport")


# モデルが画面のどこに写るか（舞台の px、舞台の外は切る）。骨の位置とメッシュの箱から、少し広めに求める。
# 一部がカメラの後ろに回ったときは、舞台全体にする。
func screen_bounds(entry: Dictionary, data: Dictionary) -> Rect2:
	var node = entry.node
	var corners := PackedVector3Array()
	var box: AABB = node.mesh_instance.get_aabb()
	var skeleton: Skeleton3D = node.skeleton
	for bone in skeleton.get_bone_count():
		box = box.expand(skeleton.get_bone_global_pose(bone).origin)
	box = box.grow(box.get_longest_axis_size() * BOUNDS_MARGIN)
	for i in 8:
		corners.append(box.get_endpoint(i))
	var stage := Rect2(Vector2.ZERO, Vector2(STAGE))
	var result := Rect2()
	var first := true
	var behind := 0
	var place: Transform3D = Place.model_transform(data.placement)
	for corner in corners:
		# Godot のモデルの座標 → Godot の 3D → 演出の 3D。
		var world: Vector3 = FLIP * (place * corner) / WORLD_SCALE
		var seen := CameraControl.project(data.camera, world)
		if not seen.visible:
			behind += 1
			continue
		if first:
			result = Rect2(seen.point, Vector2.ZERO)
			first = false
		else:
			result = result.expand(seen.point)
	if behind == corners.size():
		return Rect2()
	if behind > 0:
		return stage
	return result.intersection(stage)


func _entry(id: Variant, data: Dictionary) -> Dictionary:
	var file := String(data.file)
	var entry: Dictionary = _entries.get(id, {})
	if not entry.is_empty() and entry.file != file:
		_drop(id)
		entry = {}
	if entry.is_empty():
		if _failed.has(file):
			return {}
		entry = _build(file)
		if entry.is_empty():
			return {}
		_entries[id] = entry
	if entry.get("motion_file", "") != String(data.motion):
		entry.motion_file = String(data.motion)
		entry.vmd = null
		entry.last_time = -1.0
		if not entry.motion_file.is_empty():
			var vmd: RefCounted = Vmd.load_file(entry.motion_file)
			if vmd != null and String(vmd.problem).is_empty():
				entry.vmd = vmd
			else:
				_failed[entry.motion_file] = "動き（VMD）を読めません：%s" % (entry.motion_file if vmd == null else vmd.problem)
	return entry


func _build(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		_failed[file] = "モデルファイルが見つかりません：%s" % file
		return {}
	var node: Node3D = ModelNode.from_file(file, UNIT_PX * WORLD_SCALE)
	if node == null:
		_failed[file] = "モデルファイルを読めません：%s" % file
		return {}
	var viewport := SubViewport.new()
	viewport.name = &"MmdObject"
	viewport.size = STAGE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.3
	viewport.add_child(world)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = CameraControl.NEAR * WORLD_SCALE
	camera.far = 200000.0 * WORLD_SCALE
	viewport.add_child(camera)
	camera.current = true
	viewport.add_child(node)
	return {"file": file, "node": node, "viewport": viewport, "camera": camera, "lights": [], "lighting": null,
		"motion_file": "", "vmd": null, "last_time": -1.0, "physics": false, "physics_wanted": false, "used": Engine.get_process_frames()}


func _drop(id: Variant) -> void:
	var entry: Dictionary = _entries.get(id, {})
	_entries.erase(id)
	if not entry.is_empty() and is_instance_valid(entry.viewport):
		remove_child(entry.viewport)
		entry.viewport.queue_free()


# その時刻の姿勢（VMD）と物理。少しだけ進んだときは物理を続け、飛んだ・戻ったときは置き直す。
func _pose(entry: Dictionary, data: Dictionary) -> void:
	var node = entry.node
	var time := float(data.time)
	var wants_physics := bool(data.physics)
	if wants_physics != entry.physics_wanted:
		# 剛体が無い・物理の部品が無いモデルは、物理を入れても揺れない（entry.physics は偽のまま）。
		entry.physics_wanted = wants_physics
		entry.physics = wants_physics and node.enable_physics()
		if not entry.physics and node.physics != null:
			node.disable_physics()
		entry.last_time = -1.0
	if is_equal_approx(time, float(entry.last_time)):
		return
	var step := time - float(entry.last_time)
	var continuing: bool = entry.last_time >= 0.0 and step > 0.0 and step <= PHYSICS_STEP_LIMIT
	var dt := step if continuing and entry.physics else 0.0
	if entry.vmd != null:
		node.apply_vmd(entry.vmd, time * FPS, dt)
	else:
		node.clear_pose()
		node.update_pose(dt)
	if entry.physics and not continuing:
		node.reset_physics(PHYSICS_SETTLE)
	entry.last_time = time


# 光：カメラ制御に光源があればそれを 3D の光にし、無ければ MMD の標準の照明（白い平行光源 1 つ）。
func _light(entry: Dictionary, camera: Dictionary) -> void:
	var lighting: Dictionary = camera.get("lighting", {})
	var key := [lighting, camera.eye, camera.forward]
	if entry.lighting == key:
		return
	entry.lighting = key
	for light: Light3D in entry.lights:
		light.queue_free()
	entry.lights.clear()
	var lights: Array[Light3D] = []
	if lighting.is_empty():
		var sun := DirectionalLight3D.new()
		var travel := Vector3(MMD_LIGHT_DIRECTION.x, MMD_LIGHT_DIRECTION.y, -MMD_LIGHT_DIRECTION.z).normalized()
		sun.basis = Basis.looking_at(travel, Vector3.UP if absf(travel.dot(Vector3.UP)) < 0.999 else Vector3.BACK)
		sun.light_energy = 1.0
		lights.append(sun)
	else:
		# 環境光（AviUtl2 の推定：環境光 50 ＋ 正面の光 50 で元の色）。MMD の描き方は環境光を使わないので、
		# カメラの向きから当たる弱い平行光源で代わりにする。
		var ambient: Vector3 = lighting.get("ambient", Vector3.ZERO)
		if ambient.length() > 0.0:
			lights.append(_godot_light({"kind": Lights.DIRECTIONAL, "color": ambient, "direction": camera.forward,
				"position": Vector3.ZERO, "decay": 0.0}))
		for item: Dictionary in lighting.get("lights", []):
			var light := _godot_light(item)
			if light != null:
				lights.append(light)
	for light in lights:
		entry.viewport.add_child(light)
		entry.lights.append(light)


# カメラ制御の光源ひとつ（cutscene_camera_lights.gd の gather の形）を Godot の光に。
static func _godot_light(item: Dictionary) -> Light3D:
	var tint: Vector3 = item.get("color", Vector3.ONE)
	var energy := maxf(tint.x, maxf(tint.y, tint.z))
	if energy <= 0.0:
		return null
	var light: Light3D
	match int(item.get("kind", Lights.DIRECTIONAL)):
		Lights.POINT:
			var omni := OmniLight3D.new()
			omni.omni_range = LIGHT_RANGE * WORLD_SCALE
			omni.omni_attenuation = maxf(0.0, float(item.get("decay", 0.0))) * 2.0
			light = omni
		Lights.SPOT:
			var spot := SpotLight3D.new()
			spot.spot_range = LIGHT_RANGE * WORLD_SCALE
			var cone: Vector2 = item.get("cone", Vector2(0.0, 1.0))
			spot.spot_angle = clampf(rad_to_deg(acos(clampf(cone.x, -1.0, 1.0))), 0.1, 89.0)
			spot.spot_attenuation = maxf(0.0, float(item.get("decay", 0.0))) * 2.0
			light = spot
		_:
			light = DirectionalLight3D.new()
	light.light_color = Color(tint.x / energy, tint.y / energy, tint.z / energy)
	light.light_energy = energy
	light.shadow_enabled = bool(item.get("shadow", false))
	var travel: Vector3 = FLIP * Vector3(item.get("direction", Vector3(0, 0, 1)))
	if travel.length() < 1e-6:
		travel = Vector3(0, 0, -1)
	travel = travel.normalized()
	light.transform = Transform3D(Basis.looking_at(travel, Vector3.UP if absf(travel.dot(Vector3.UP)) < 0.999 else Vector3.BACK),
		Place.to_godot(item.get("position", Vector3.ZERO)))
	return light


# 描き終わった次の時に知らせる（同じコマで何度呼ばれても1回）。
func _announce() -> void:
	if _pending:
		return
	_pending = true
	RenderingServer.frame_post_draw.connect(_after_draw, CONNECT_ONE_SHOT)


func _after_draw() -> void:
	_pending = false
	rendered.emit()
