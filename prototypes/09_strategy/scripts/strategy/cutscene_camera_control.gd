# カメラ制御（AviUtl2 の「メディアオブジェクトを追加 > オブジェクト制御 > カメラ制御」、#1563 O2・O10）の計算。
# 下の段にある「カメラ制御の対象」の物を、カメラの座標と目標点の向きに合わせて描くための行列を作る。
# このゲームの演出は 2D なので、物ごとに「基準点のまわりだけ正しい透視」を 2D の行列（アフィン変換）で近似する。
#  - 遠いほど小さく、カメラの横に回り込むと物が細く見える（基準点での透視の傾きをそのまま使う）。
#  - 傾きは画面を回す。視野角は拡大の強さ（焦点距離）を決める。
# 座標は演出の px（舞台 1920×1080）で、画面の中央を原点にした 3D（x 右・y 下・z 奥）。
# 画面のピクセルや描く順番には頼らない（同じ値なら編集の下見とゲームで同じ結果）。
# このファイルは cutscene_sample.gd から読むので、cutscene_sample.gd を preload しない（循環を避ける）。
extends RefCounted

const KIND := "camera_control"
const Fields := preload("cutscene_filter_fields.gd")
const Lights := preload("cutscene_camera_lights.gd")
# カメラ制御に付けて効くカメラの効果。
const EFFECT_TITLES := ["手ぶれ", "目標中心回転", "目標サイズ固定視野角"]
const SCRIPT_TITLE := "スクリプト制御"
const STAGE := Vector2(1920, 1080)
const MID := STAGE * 0.5
# 項目（名前・最小・最大・きざみ・単位）。名前は AviUtl2 の項目名。2.1.21a の並び。既存の深度ぼけと視野角の読込範囲は維持。
const FIELDS := {
	"x": ["X", -100000.0, 100000.0, 0.01, " px"],
	"y": ["Y", -100000.0, 100000.0, 0.01, " px"],
	"z": ["Z", -100000.0, 100000.0, 0.01, " px"],
	"target_x": ["目標X", -100000.0, 100000.0, 0.01, " px"],
	"target_y": ["目標Y", -100000.0, 100000.0, 0.01, " px"],
	"target_z": ["目標Z", -100000.0, 100000.0, 0.01, " px"],
	"target_layer": ["目標レイヤー", 0.0, 1000.0, 1.0, ""],
	"focus_layer": ["焦点レイヤー", 0.0, 1000.0, 1.0, ""],
	"tilt": ["傾き", -3600.0, 3600.0, 0.01, "°"],
	"depth_blur": ["深度ぼけ", 0.0, 100.0, 0.01, ""],
	"fov": ["視野角", 0.0, 179.0, 0.01, "°"],
	"layers": ["対象レイヤー数", 0.0, 1000.0, 1.0, ""],
}
# 実機保存例の既定値。カメラは目標点の 1024px 手前にあり、Z=0 の物が今までと同じ位置・大きさに見える。
const DEFAULTS := {"x": 0.0, "y": 0.0, "z": -1024.0, "target_x": 0.0, "target_y": 0.0, "target_z": 0.0,
	"target_layer": 0.0, "focus_layer": 0.0, "tilt": 0.0, "depth_blur": 0.0, "fov": 0.0, "layers": 0.0}
# 整数で持つ項目と、キーを打てない項目。
const WHOLE := ["target_layer", "focus_layer", "layers"]
const NO_KEY := WHOLE
const PANEL_MAX := {"depth_blur": 20.0, "fov": 120.0}
# カメラ制御が効く種類（画面の色・範囲の効果・選択画面・音は対象にしない）。
const TARGET_KINDS := ["background", "portrait", "frame_clip", "text", "message_window", "particle", "gpu_particle",
	"composition"]
# 値ではなく描くときの行列で重ねる種類（グループ制御と同じ）。
const MATRIX_KINDS := ["text", "message_window", "particle"]
# 視野角 0 のときの焦点距離。標準描画の Z（奥行き）と同じ 1024px（未確認：AviUtl2 の既定の視野角）。
const STANDARD_FOCUS := 1024.0
# カメラのすぐ前・後ろの物は描かない（奥行きがこれ未満）。
const NEAR := 1.0
# 傾きの向き。正の値でカメラが右回りに傾き、絵は左回りに回って見える（未確認）。
const TILT_SIGN := 1.0
# 右ドラッグの視点変更（推定）。動かした画面の 1px あたりの角度、上下の限界、Shift で平行移動。
const ORBIT_DEGREES_PER_PIXEL := 0.25
const ORBIT_PITCH_LIMIT := 89.0


static func focal(fov: float) -> float:
	if fov <= 0.0:
		return STANDARD_FOCUS
	return MID.y / tan(deg_to_rad(clampf(fov, 1.0, 179.0)) * 0.5)


# 物の基準点（舞台の座標）。背景と窓は左上が座標なので、絵の中心にする。
static func anchor_of(kind: String, pose: Dictionary) -> Vector2:
	var point := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	if kind == "background":
		point += STAGE * float(pose.get("scale", 1.0)) * 0.5
	elif kind == "message_window":
		point += Vector2(float(pose.get("width", 0.0)), float(pose.get("height", 0.0))) * 0.5
	return point


# 舞台の点と奥行き Z を、画面の中央を原点にした 3D の点へ。
static func world_of(stage_point: Vector2, z: float) -> Vector3:
	return Vector3(stage_point.x - MID.x, stage_point.y - MID.y, z)


# カメラの位置・向き・焦点距離。target は目標点（目標レイヤーを反映した後の点）。
# track を渡すと、カメラ制御に付けたカメラの効果（手ぶれ・目標中心回転・目標サイズ固定視野角）と
# スクリプト制御（#2673 段階6g）を age 秒の値で、上から順に掛ける。
# scene はスクリプト制御の文に渡す場面の情報 {"shot": 作品, "layer": 段の番号, "length": 帯の長さ}（空なら 60・1920×1080）。
static func state(pose: Dictionary, target: Vector3, track := {}, age := 0.0, scene := {}) -> Dictionary:
	var camera := {"eye": Vector3(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)), float(pose.get("z", -1024.0))),
		"target": target, "up": Vector3(0, -1, 0), "roll": float(pose.get("tilt", 0.0)), "focal": focal(float(pose.get("fov", 0.0)))}
	var items: Variant = track.get("attached_effects", [])
	if items is Array:
		var seed := hash(str(track.get("split_group", track.get("id", ""))))
		for item: Variant in items:
			if not item is Dictionary or item.get("enabled") != true:
				continue
			var title := str(item.get("filter_name"))
			if title in EFFECT_TITLES:
				_effect(camera, item, age, seed)
			elif title == SCRIPT_TITLE:
				# 循環を避けるため、要る時に読む。
				load("res://scripts/strategy/cutscene_script_control.gd").apply_camera(item, camera, track, age, seed, scene)
	var oriented := _orient(camera)
	# カメラ制御に付けた光源（無ければ空）。対象の物に光を当てる段を足すのに使う。
	oriented.lighting = Lights.gather(track)
	return oriented


static func _orient(camera: Dictionary) -> Dictionary:
	var eye: Vector3 = camera.eye
	var target: Vector3 = camera.target
	var forward := target - eye
	if forward.length() < 1e-6:
		forward = Vector3(0, 0, 1)
	forward = forward.normalized()
	# 画面の下向きの手がかりは上向きの逆（はじめは 3D の y、下）。それと同じ向きを見たときだけ手前（-z）を使う。
	var hint: Vector3 = -camera.up
	if hint.length() < 1e-6 or absf(forward.dot(hint.normalized())) >= 0.9999:
		hint = Vector3(0, 0, -1)
	var right := hint.cross(forward).normalized()
	var below := forward.cross(right).normalized()
	var roll := deg_to_rad(float(camera.roll) * TILT_SIGN)
	return {"eye": eye, "target": target, "forward": forward,
		"right": right * cos(roll) + below * sin(roll), "down": below * cos(roll) - right * sin(roll),
		"focal": float(camera.focal)}


# カメラの効果をひとつ掛ける（AviUtl2 に付いているカメラ効果の台本と同じ考え方。台本は写していない）。
static func _effect(camera: Dictionary, item: Dictionary, age: float, seed: int) -> void:
	match String(item.filter_name):
		"手ぶれ":
			# 目標点と傾きを揺らす。間隔 0 は毎コマばらばら、それ以外は間隔ごとの乱数の点を滑らかにつなぐ。
			var reach := _number(item, "effect_96_01")
			var swing := _number(item, "effect_96_02")
			var interval := _number(item, "effect_96_03")
			var shake := Vector4.ZERO
			if interval <= 0.0:
				var frame := floori(age * 60.0 + 1e-6)
				shake = Vector4(_random(0, frame, seed), _random(1, frame, seed), _random(2, frame, seed), _random(3, frame, seed))
			else:
				var t := age * 100.0 / interval
				var step := floori(t)
				var share := t - step
				for axis in 4:
					shake[axis] = catmull_rom(share, _random(axis, step, seed), _random(axis, step + 1, seed),
						_random(axis, step + 2, seed), _random(axis, step + 3, seed))
			camera.target += Vector3(shake.x, shake.y, shake.z) * reach
			camera.roll = float(camera.roll) + shake.w * swing
		"目標中心回転":
			# 目標点を中心に、距離を変えてから上向きの軸で水平に、横の軸で垂直に回す。
			var away: Vector3 = camera.eye - camera.target
			var length := away.length()
			if length <= 0.0:
				return
			away *= (length + _number(item, "effect_97_03")) / length
			var up: Vector3 = camera.up
			var level := Basis(up.normalized(), deg_to_rad(_number(item, "effect_97_01")))
			away = level * away
			if away.length() <= 0.0:
				return
			var side := away.normalized().cross(up)
			if side.length() <= 0.0:
				return
			var tilt := Basis(side.normalized(), deg_to_rad(_number(item, "effect_97_02")))
			camera.eye = camera.target + tilt * away
			camera.up = tilt * (level * up)
		"目標サイズ固定視野角":
			# 視野角を変えても目標点の大きさが変わらないように、焦点距離と一緒にカメラを前後させる。
			var toward: Vector3 = camera.target - camera.eye
			var length := toward.length()
			if length <= 0.0:
				return
			var lens := float(camera.focal)
			var view := clampf(rad_to_deg(atan(STAGE.y / (lens * 2.0))) * 2.0 + _number(item, "effect_98_01"), 1.0, 120.0)
			var changed := STAGE.y / (tan(deg_to_rad(view) / 2.0) * 2.0)
			camera.eye = camera.target - toward.normalized() * (length / lens * changed)
			camera.focal = changed


# 決まった乱数 -1〜1（軸と番号が同じなら同じ値）。
static func _random(axis: int, index: int, seed: int) -> float:
	return float(posmod(hash([seed, axis, index]), 2001) - 1000) / 1000.0


# 4つの点の 2番目と 3番目の間を滑らかにつなぐ（Catmull-Rom）。t は 0〜1。
static func catmull_rom(t: float, a: float, b: float, c: float, d: float) -> float:
	return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t)


static func _number(item: Dictionary, key: String) -> float:
	var spec: Array = Fields.NUMBERS[key]
	var value: Variant = item.get("properties", {}).get(key)
	if (value is float or value is int) and is_finite(value):
		return clampf(float(value), float(spec[1]), float(spec[2]))
	return float(spec[4])


# 3D の点を舞台の点へ。奥行きが NEAR 未満なら visible は偽。
static func project(camera: Dictionary, world: Vector3) -> Dictionary:
	var v: Vector3 = world - camera.eye
	var depth: float = v.dot(camera.forward)
	if depth < NEAR:
		return {"visible": false, "depth": depth, "point": MID}
	var scale: float = float(camera.focal) / depth
	return {"visible": true, "depth": depth, "point": MID + Vector2(v.dot(camera.right), v.dot(camera.down)) * scale}


# 舞台の点 anchor（奥行き z）のまわりで透視を近似する行列（舞台 → 舞台）。
# 3D の x・y 方向に置いた物の面を、透視の傾き（ヤコビ行列）でそのまま写す。
static func local_matrix(camera: Dictionary, anchor: Vector2, z: float) -> Dictionary:
	var world := world_of(anchor, z)
	var v: Vector3 = world - camera.eye
	var depth: float = v.dot(camera.forward)
	if depth < NEAR:
		return {"visible": false, "depth": depth, "transform": Transform2D.IDENTITY}
	var r: Vector3 = camera.right
	var d: Vector3 = camera.down
	var f: Vector3 = camera.forward
	var across := v.dot(r)
	var downward := v.dot(d)
	var k: float = float(camera.focal) / (depth * depth)
	var column_x := Vector2(r.x * depth - across * f.x, d.x * depth - downward * f.x) * k
	var column_y := Vector2(r.y * depth - across * f.y, d.y * depth - downward * f.y) * k
	var point: Vector2 = MID + Vector2(across, downward) * float(camera.focal) / depth
	var result := Transform2D(column_x, column_y, Vector2.ZERO)
	result.origin = point - result.basis_xform(anchor)
	return {"visible": true, "depth": depth, "transform": result}


# 対象レイヤーの範囲の終わり（その段まで含む）。0 は下の段すべて。下にカメラ制御があればその直前まで。
static func range_end(layer: int, count: int, next_layer: int) -> int:
	var last := layer + count if count > 0 else 1 << 30
	if next_layer > layer:
		last = mini(last, next_layer - 1)
	return last


# 標準描画の Z は、カメラ制御の対象では 3D の奥行きとして使うので、2D の拡大には使わない。
static func flat(pose: Dictionary) -> Dictionary:
	if float(pose.get("z", 0.0)) == 0.0:
		return pose
	var copy := pose.duplicate()
	copy.z = 0.0
	return copy


# 物の値にカメラを重ねる。value の種類は pose.draw_transform（舞台 → 舞台の行列）、
# GPU粒子は位置・拡大率・回転の値、行列の種類は返す matrix を描くときに掛ける。
# inner は行列の種類で、すでに掛かっている行列（グループ制御・標準描画）。
# options は物に付けた「カメラ制御オプション」（options_of）。向きと裏面の扱いを変える。
static func apply(kind: String, pose: Dictionary, camera: Dictionary, inner: Transform2D, z: float, options := {}) -> Dictionary:
	var local := anchor_of(kind, pose)
	var before: Transform2D = inner if kind in MATRIX_KINDS else pose.get("draw_transform", Transform2D.IDENTITY)
	if kind == "gpu_particle":
		before = Transform2D.IDENTITY
	var lens := local_matrix(camera, before * local, z)
	if not lens.visible:
		if pose.has("opacity"):
			pose.opacity = 0.0
		return {"matrix": inner, "depth": lens.depth}
	var transform: Transform2D = face(lens.transform, before * local, String(options.get("オブジェクトの向き", "標準")))
	# 裏面を表示しない：裏から見た物（向きが裏返った物）は描かない。
	if bool(options.get("裏面を表示しない", false)) and (transform * before).determinant() < 0.0 and pose.has("opacity"):
		pose.opacity = 0.0
	if kind in MATRIX_KINDS:
		return {"matrix": transform * inner, "depth": lens.depth}
	if kind == "gpu_particle":
		var point := transform * local
		pose.x = point.x
		pose.y = point.y
		pose.scale = float(pose.get("scale", 1.0)) * sqrt(absf(transform.determinant()))
		pose.rotation = float(pose.get("rotation", 0.0)) + rad_to_deg(transform.x.angle())
	else:
		pose.draw_transform = transform * before
	return {"matrix": inner, "depth": lens.depth}


# 物に付けた、有効な「カメラ制御オプション」の値。無ければ空。
static func options_of(track: Dictionary) -> Dictionary:
	var result := {}
	var items: Variant = track.get("attached_effects", [])
	if items is Array:
		for item: Variant in items:
			if item is Dictionary and item.get("enabled") == true and item.get("filter_name") == "カメラ制御オプション" \
					and item.get("filter_options") is Dictionary:
				result = item.filter_options
	return result


# オブジェクトの向き（推定）：カメラの方を向く物は、透視のゆがみを取り、基準点 anchor のまわりで同じ大きさのまま描く。
# カメラの方を向く＝画面に正対（回さない）。縦横方向のみ＝上下は世界の向きのまま（カメラの傾きで回って見える）。
# 横方向のみ＝縦はそのまま、横のつぶれだけを取る。
static func face(transform: Transform2D, anchor: Vector2, mode: String) -> Transform2D:
	if mode == "標準" or mode.is_empty():
		return transform
	var size := sqrt(absf(transform.determinant()))
	var result := transform
	match mode:
		"カメラの方を向く":
			result = Transform2D(0.0, Vector2(size, size), 0.0, Vector2.ZERO)
		"カメラの方を向く(縦横方向のみ)":
			result = Transform2D(transform.y.angle() - PI / 2.0, Vector2(size, size), 0.0, Vector2.ZERO)
		"カメラの方を向く(横方向のみ)":
			var up := transform.y
			result = Transform2D(Vector2(up.y, -up.x), up, Vector2.ZERO)
		_:
			return transform
	result.origin = transform * anchor - result.basis_xform(anchor)
	return result


# 右ドラッグで目標点のまわりを回る（推定）。yaw は左右、pitch は上下の角度（度）。
static func orbit(values: Dictionary, yaw_degrees: float, pitch_degrees: float) -> Dictionary:
	var target := Vector3(float(values.target_x), float(values.target_y), float(values.target_z))
	var offset := Vector3(float(values.x), float(values.y), float(values.z)) - target
	var radius := offset.length()
	if radius < 1e-6:
		return {}
	var yaw := atan2(offset.x, -offset.z) + deg_to_rad(yaw_degrees)
	var pitch := atan2(-offset.y, Vector2(offset.x, offset.z).length()) + deg_to_rad(pitch_degrees)
	pitch = clampf(pitch, -deg_to_rad(ORBIT_PITCH_LIMIT), deg_to_rad(ORBIT_PITCH_LIMIT))
	var eye := target + Vector3(sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch)) * radius
	return _clamped({"x": eye.x, "y": eye.y, "z": eye.z})


# Shift＋右ドラッグで、カメラと目標点をいっしょに画面と平行に動かす（推定）。
# shift は舞台の px で、目標点の面の物がポインターに付いてくる量だけ動かす。
static func pan(values: Dictionary, shift: Vector2) -> Dictionary:
	var target := Vector3(float(values.target_x), float(values.target_y), float(values.target_z))
	var camera := state(values, target)
	var distance := maxf(NEAR, (target - camera.eye).dot(camera.forward))
	var move: Vector3 = -(camera.right * shift.x + camera.down * shift.y) * distance / float(camera.focal)
	var eye: Vector3 = camera.eye + move
	var aim := target + move
	return _clamped({"x": eye.x, "y": eye.y, "z": eye.z, "target_x": aim.x, "target_y": aim.y, "target_z": aim.z})


static func _clamped(values: Dictionary) -> Dictionary:
	for prop: String in values:
		var spec: Array = FIELDS[prop]
		values[prop] = clampf(snappedf(float(values[prop]), 0.01), spec[1], spec[2])
	return values
