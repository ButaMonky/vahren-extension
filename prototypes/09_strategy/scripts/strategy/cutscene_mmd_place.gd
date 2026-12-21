# カットエディターの「モデルファイル」に置く MMD のモデル（#683・#1652）の置き方とカメラの計算だけ（描く部品は cutscene_mmd_object.gd）。
# 採時（cutscene_sample.gd）から読むので、MMD の読み込みの部品は preload しない（起動を重くしない）。
# 座標は演出の px で、画面の中央を原点にした 3D（x 右・y 下・z 奥。cutscene_camera_control.gd と同じ）。
# Godot の 3D へは (x, -y, -z) × 0.01 で写す（cutscene_3d.gd と同じ）。
# モデルの足元（MMD の原点）を物の基準点（X・Y・Z）に置き、標準描画の中心・回転・拡大率・縦横比を 3D で掛ける。
# このファイルは cutscene_sample.gd から読むので、cutscene_sample.gd を preload しない（循環を避ける）。
extends RefCounted

const CameraControl := preload("cutscene_camera_control.gd")
const Lights := preload("cutscene_camera_lights.gd")

const STAGE := Vector2i(1920, 1080)
# MMD の 1 単位を演出の何 px にするか（仮）。身長 20 単位前後のモデルが、拡大率 100% で 400px ほどになる。
const UNIT_PX := 20.0
const WORLD_SCALE := 0.01
# VMD は 1 秒 30 コマ。
const FPS := 30.0
# MMD として読むファイル。.obj は AviUtl2 の形で残す（描かない）。
const MODEL_EXTENSIONS := ["pmx", "pmd"]
const MOTION_EXTENSIONS := ["vmd"]
# Godot の 3D から演出の 3D へ（どちらも右手系。x 軸のまわりに 180 度回した関係）。
const FLIP := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))


# MMD として描く帯か（モデルファイルの物で、PMX/PMD を指定している）。
static func handles(track: Dictionary) -> bool:
	var model: Variant = track.get("model_object")
	return model is Dictionary and is_mmd_file(String(model.get("file", "")))


static func is_mmd_file(path: String) -> bool:
	return path.get_extension().to_lower() in MODEL_EXTENSIONS


static func is_motion_file(path: String) -> bool:
	return path.get_extension().to_lower() in MOTION_EXTENSIONS


# モデルファイルの設定の検査。問題が無ければ空の文字（.obj・PMX/PMD・動き・物理）。
static func validate_settings(model: Variant) -> String:
	if not model is Dictionary or not model.get("file") is String or not model.get("adjust") is bool:
		return "モデルファイルと座標系の設定を確認してください。"
	var file: String = model.file
	if not file.is_empty() and file.get_extension().to_lower() not in ["obj"] + MODEL_EXTENSIONS:
		return "モデルファイルと座標系の設定を確認してください。"
	if model.has("motion") and (not model.motion is String or (not model.motion.is_empty() and not is_motion_file(model.motion))):
		return "モデルの動き（VMD）の設定を確認してください。"
	if model.has("physics") and not model.physics is bool:
		return "モデルの物理の設定を確認してください。"
	return ""


# カメラ制御が無いときのカメラ（カメラ制御の既定値と同じ）。
static func standard_camera() -> Dictionary:
	return CameraControl.state(CameraControl.DEFAULTS, Vector3.ZERO)


# 物の値から、モデルの置き方（モデルの座標 px → 演出の 3D）。標準描画の順：中心をずらす → 縦横比と拡大率 →
# X軸回転 → Y軸回転 → Z軸回転 → 位置。回転の向きは 2D の標準描画（cutscene_sample.gd の standard_matrix）と同じ。
static func placement(pose: Dictionary) -> Transform3D:
	var scale := float(pose.get("scale", 1.0))
	var aspect := clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0)
	var stretch := Vector3(1.0 - maxf(aspect, 0.0) / 100.0, 1.0 + minf(aspect, 0.0) / 100.0, 1.0) * scale
	var turn := Basis(Vector3(0, 0, 1), deg_to_rad(float(pose.get("rotation", 0.0)))) \
		* Basis(Vector3(0, 1, 0), deg_to_rad(float(pose.get("rotation_y", 0.0)))) \
		* Basis(Vector3(1, 0, 0), deg_to_rad(float(pose.get("rotation_x", 0.0))))
	var basis := turn * Basis.from_scale(stretch)
	var anchor := CameraControl.world_of(Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0))), float(pose.get("z", 0.0)))
	var center := Vector3(float(pose.get("center_x", 0.0)), float(pose.get("center_y", 0.0)), float(pose.get("center_z", 0.0)))
	return Transform3D(basis, anchor - basis * center)


# 採時で frame.model に入れる値。pose は物の値（グループ制御を重ねた後、カメラを掛ける前）、
# camera は CameraControl.state の値（カメラ制御の対象でなければ standard_camera()）。
static func frame_data(track: Dictionary, pose: Dictionary, key_time: float, camera: Dictionary) -> Dictionary:
	var model: Dictionary = track.model_object
	return {"file": String(model.file), "motion": String(model.get("motion", "")), "physics": bool(model.get("physics", true)),
		"time": maxf(0.0, key_time), "placement": placement(pose),
		"camera": {"eye": camera.eye, "forward": camera.forward, "right": camera.right, "down": camera.down,
			"focal": float(camera.focal), "lighting": camera.get("lighting", {})}}


# 描くときの 2D の値。モデルの絵はカメラまで掛けた舞台の絵なので、2D の変形は掛けない
# （位置は基準点を写した点にして、操作枠や効果の中心がモデルの足元に来るようにする）。
# opacity はカメラを掛ける前の透明度（足元がカメラの後ろでも、体が前に出ていれば描く。隠すかは描くときの絵の範囲で決める）。
static func flat_pose(pose: Dictionary, data: Dictionary, opacity: float) -> Dictionary:
	var flat := pose.duplicate()
	var seen := CameraControl.project(data.camera, data.placement.origin)
	var foot: Vector2 = seen.point
	flat.x = foot.x
	flat.y = foot.y
	for prop: String in ["z", "center_x", "center_y", "center_z", "rotation_x", "rotation_y", "rotation", "aspect"]:
		if flat.has(prop):
			flat[prop] = 0.0
	flat.scale = 1.0
	flat.erase("draw_transform")
	flat.opacity = opacity
	# カメラ制御の光源は 3D の光として当てるので、2D の光の段は外す。
	var effects: Variant = flat.get("object_effects")
	if effects is Array:
		var kept := []
		for item: Variant in effects:
			if not (item is Dictionary and item.get("filter_name") == Lights.PASS_TITLE):
				kept.append(item)
		flat.object_effects = kept
	return flat


# 演出の 3D の点 → Godot の 3D の点。
static func to_godot(point: Vector3) -> Vector3:
	return FLIP * point * WORLD_SCALE


# Godot のカメラの置き方（演出のカメラの値から）。Godot のカメラは -Z を見て、+Y が上。
static func camera_transform(camera: Dictionary) -> Transform3D:
	var right: Vector3 = FLIP * Vector3(camera.right)
	var up: Vector3 = FLIP * -Vector3(camera.down)
	var back: Vector3 = FLIP * -Vector3(camera.forward)
	return Transform3D(Basis(right, up, back), to_godot(camera.eye))


# 縦の視野角（度）。焦点距離 focal（px）で舞台の高さ 1080px を見る。
static func vertical_fov(focal: float) -> float:
	return rad_to_deg(2.0 * atan(float(STAGE.y) * 0.5 / maxf(focal, 1e-3)))


# モデルの置き方（演出の 3D、モデルの座標は px）→ Godot の 3D の置き方（モデルの座標は MMD 単位 × UNIT_PX × 0.01 の Godot 座標）。
static func model_transform(place: Transform3D) -> Transform3D:
	return Transform3D(FLIP * place.basis * FLIP, to_godot(place.origin))
