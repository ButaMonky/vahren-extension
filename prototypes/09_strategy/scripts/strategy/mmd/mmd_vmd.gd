# VMD（MMD の動きのファイル）を読み、好きな時刻の値を取り出す（段5）。
#   骨（位置・回転、4 本のベジェ曲線で補間）・表情（まっすぐ補間）・カメラ（6 本の曲線）・光・セルフ影・IK の入り切りと表示。
# 時刻はフレーム（30 フレーム = 1 秒）。座標は MMD のまま（左手系）。名前は Shift_JIS。
#
# 補間の曲線：キーとキーの間の進み具合 t（0〜1）を、制御点 (x1,y1)・(x2,y2)（0〜127）のベジェ曲線で y に直す。
# x(s) = t となる s を探し、その時の y(s) を使う。(20,20)・(107,107) はまっすぐ。
extends RefCounted

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const FPS := 30.0

var problem := ""
var model_name := ""
var bones := {}      # 名前 → [{frame, move, rotate, curves: [x, y, z, r]（各 Vector4(x1,y1,x2,y2)）}]（フレーム順）
var morphs := {}     # 名前 → [{frame, weight}]
var camera := []     # [{frame, distance, interest, rotation, curves（6 本）, fov, perspective}]
var lights := []     # [{frame, color, direction}]
var shadows := []    # [{frame, mode, distance}]
var ik_keys := []    # [{frame, visible, ik: {名前: 入り切り}}]
var last_frame := 0


static func load_file(path: String) -> RefCounted:
	var v := new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		v.problem = "ファイルを開けません：%s" % path
	else:
		v.parse(bytes)
	return v


func parse(bytes: PackedByteArray) -> bool:
	var buf := StreamPeerBuffer.new()
	buf.data_array = bytes
	var magic := bytes.slice(0, 25).get_string_from_ascii()
	if not magic.begins_with("Vocaloid Motion Data"):
		problem = "VMD ではないファイルです。"
		return false
	var name_length := 20 if magic.contains("0002") else 10
	buf.seek(30)
	model_name = _text(buf, name_length)
	if not _read_section(buf, 111, func() -> void:
		var bone_name := _text(buf, 15)
		var key := {"frame": buf.get_u32(), "move": _vec3(buf), "rotate": Quaternion(buf.get_float(), buf.get_float(), buf.get_float(), buf.get_float()).normalized()}
		var raw: PackedByteArray = buf.get_data(64)[1]
		# 64 バイトのうち、最初の 16 バイトに 4 本（X・Y・Z・回転）の x1, y1, x2, y2 が 4 バイトおきに並ぶ。
		var curves := []
		for c in 4:
			curves.append(Vector4(raw[c], raw[4 + c], raw[8 + c], raw[12 + c]) / 127.0)
		key.curves = curves
		_add(bones, bone_name, key)):
		return _finish()
	if not _read_section(buf, 23, func() -> void:
		var morph_name := _text(buf, 15)
		_add(morphs, morph_name, {"frame": buf.get_u32(), "weight": buf.get_float()})):
		return _finish()
	if not _read_section(buf, 61, func() -> void:
		var key := {"frame": buf.get_u32(), "distance": buf.get_float(), "interest": _vec3(buf), "rotation": _vec3(buf)}
		var raw: PackedByteArray = buf.get_data(24)[1]
		# 6 本（X・Y・Z・回転・距離・視野角）。1 本ごとに x1, x2, y1, y2 の順に 4 バイト。
		var curves := []
		for c in 6:
			curves.append(Vector4(raw[c * 4], raw[c * 4 + 2], raw[c * 4 + 1], raw[c * 4 + 3]) / 127.0)
		key.curves = curves
		key.fov = buf.get_u32()
		key.perspective = buf.get_u8() == 0
		camera.append(key)):
		return _finish()
	if not _read_section(buf, 28, func() -> void:
		lights.append({"frame": buf.get_u32(), "color": _color(buf), "direction": _vec3(buf)})):
		return _finish()
	if not _read_section(buf, 9, func() -> void:
		shadows.append({"frame": buf.get_u32(), "mode": buf.get_u8(), "distance": buf.get_float()})):
		return _finish()
	if buf.get_available_bytes() >= 4:
		var n := buf.get_u32()
		for i in n:
			if buf.get_available_bytes() < 9:
				break
			var key := {"frame": buf.get_u32(), "visible": buf.get_u8() == 1, "ik": {}}
			for k in buf.get_u32():
				var ik_name := _text(buf, 20)
				key.ik[ik_name] = buf.get_u8() == 1
			ik_keys.append(key)
	return _finish()


# 数（u32）と、1 つ fixed_size バイトの物を読む。数が残りより多ければ壊れている。
func _read_section(buf: StreamPeerBuffer, fixed_size: int, read_one: Callable) -> bool:
	if buf.get_available_bytes() < 4:
		return false
	var n := buf.get_u32()
	if n * fixed_size > buf.get_available_bytes():
		problem = "ファイルが途中で切れています。"
		return false
	for i in n:
		read_one.call()
	return true


func _finish() -> bool:
	for list: Array in bones.values():
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame)
	for list: Array in morphs.values():
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame)
	for list: Array in [camera, lights, shadows, ik_keys]:
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame)
	last_frame = 0
	for list: Array in bones.values() + morphs.values() + [camera, lights, ik_keys]:
		if not list.is_empty():
			last_frame = maxi(last_frame, int(list.back().frame))
	return problem.is_empty()


func _add(table: Dictionary, key_name: String, key: Dictionary) -> void:
	if not table.has(key_name):
		table[key_name] = []
	table[key_name].append(key)


# ---- 時刻の値 ----
# 骨の位置と回転（どのキーも無ければ null）。
func sample_bone(bone_name: String, frame: float) -> Variant:
	var list: Array = bones.get(bone_name, [])
	if list.is_empty():
		return null
	var pair := _pair(list, frame)
	var a: Dictionary = pair[0]
	var b: Dictionary = pair[1]
	if a == b:
		return [a.move, a.rotate]
	var t: float = (frame - float(a.frame)) / float(b.frame - a.frame)
	var c: Array = b.curves  # 補間の曲線は「次の」キーが持つ
	var move := Vector3(
		lerpf(a.move.x, b.move.x, bezier(c[0], t)),
		lerpf(a.move.y, b.move.y, bezier(c[1], t)),
		lerpf(a.move.z, b.move.z, bezier(c[2], t)))
	var rotate: Quaternion = (a.rotate as Quaternion).slerp(b.rotate, bezier(c[3], t))
	return [move, rotate]


func sample_morph(morph_name: String, frame: float) -> float:
	var list: Array = morphs.get(morph_name, [])
	if list.is_empty():
		return 0.0
	var pair := _pair(list, frame)
	var a: Dictionary = pair[0]
	var b: Dictionary = pair[1]
	if a == b:
		return a.weight
	return lerpf(a.weight, b.weight, (frame - a.frame) / float(b.frame - a.frame))


# カメラ：注目点・回転（ラジアン）・距離・視野角（度）・遠近。キーが 1 フレーム差なら飛ぶ（カット）。
func sample_camera(frame: float) -> Dictionary:
	if camera.is_empty():
		return {}
	var pair := _pair(camera, frame)
	var a: Dictionary = pair[0]
	var b: Dictionary = pair[1]
	if a == b or b.frame - a.frame <= 1:
		return {"interest": a.interest, "rotation": a.rotation, "distance": a.distance, "fov": float(a.fov), "perspective": a.perspective}
	var t: float = (frame - float(a.frame)) / float(b.frame - a.frame)
	var c: Array = b.curves
	return {
		"interest": Vector3(lerpf(a.interest.x, b.interest.x, bezier(c[0], t)), lerpf(a.interest.y, b.interest.y, bezier(c[1], t)), lerpf(a.interest.z, b.interest.z, bezier(c[2], t))),
		"rotation": (a.rotation as Vector3).lerp(b.rotation, bezier(c[3], t)),
		"distance": lerpf(a.distance, b.distance, bezier(c[4], t)),
		"fov": lerpf(float(a.fov), float(b.fov), bezier(c[5], t)),
		"perspective": a.perspective,
	}


func sample_light(frame: float) -> Dictionary:
	if lights.is_empty():
		return {}
	var pair := _pair(lights, frame)
	var a: Dictionary = pair[0]
	var b: Dictionary = pair[1]
	if a == b:
		return {"color": a.color, "direction": a.direction}
	var t: float = (frame - float(a.frame)) / float(b.frame - a.frame)
	return {"color": (a.color as Color).lerp(b.color, t), "direction": (a.direction as Vector3).lerp(b.direction, t)}


# IK の入り切りと表示（キーの時刻から次のキーまでそのまま）。
func sample_ik(frame: float) -> Dictionary:
	var current := {}
	var visible := true
	for key: Dictionary in ik_keys:
		if key.frame > frame:
			break
		visible = key.visible
		current.merge(key.ik, true)
	return {"visible": visible, "ik": current}


# frame をはさむ前後のキー（範囲の外なら端のキーを 2 つ）。二分探し。
static func _pair(list: Array, frame: float) -> Array:
	if frame <= float(list[0].frame):
		return [list[0], list[0]]
	if frame >= float(list.back().frame):
		return [list.back(), list.back()]
	var lo := 0
	var hi := list.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(list[mid].frame) <= frame:
			lo = mid
		else:
			hi = mid
	return [list[lo], list[hi]]


# ベジェ曲線の補間。p は (x1, y1, x2, y2)（0〜1）。
static func bezier(p: Vector4, t: float) -> float:
	if is_equal_approx(p.x, p.y) and is_equal_approx(p.z, p.w):
		return t
	var lo := 0.0
	var hi := 1.0
	var s := t
	for i in 24:
		var x := _cubic(p.x, p.z, s)
		if absf(x - t) < 1e-5:
			break
		if x < t:
			lo = s
		else:
			hi = s
		s = (lo + hi) * 0.5
	return _cubic(p.y, p.w, s)


static func _cubic(c1: float, c2: float, s: float) -> float:
	var r := 1.0 - s
	return 3.0 * r * r * s * c1 + 3.0 * r * s * s * c2 + s * s * s


static func _vec3(buf: StreamPeerBuffer) -> Vector3:
	return Vector3(buf.get_float(), buf.get_float(), buf.get_float())


static func _color(buf: StreamPeerBuffer) -> Color:
	return Color(buf.get_float(), buf.get_float(), buf.get_float())


static func _text(buf: StreamPeerBuffer, length: int) -> String:
	var raw: PackedByteArray = buf.get_data(length)[1]
	var end := raw.find(0)
	if end >= 0:
		raw = raw.slice(0, end)
	return Reader.decode_sjis(raw)


# ---- カメラを Godot へ ----
# MMD のカメラ：注目点を中心に、回転（X は上下、Y は左右、Z はひねり）してから距離だけ離れた所に置く。
# 距離はふつう負（-45 など）で、注目点より手前（MMD の -Z 側）にいる。返すのは Godot の座標の Transform3D。
static func camera_transform(cam: Dictionary, unit: float) -> Transform3D:
	var r: Vector3 = cam.rotation
	# MMD の回転は Y → X → Z の順で、X は上向きが正なので符号を反転する。
	var basis_mmd := Basis(Vector3.UP, r.y) * Basis(Vector3.RIGHT, -r.x) * Basis(Vector3.BACK, r.z)
	var eye_mmd: Vector3 = cam.interest + basis_mmd * Vector3(0, 0, float(cam.distance))
	var up_mmd := basis_mmd * Vector3.UP
	var eye := Vector3(eye_mmd.x, eye_mmd.y, -eye_mmd.z) * unit
	var target := Vector3(cam.interest.x, cam.interest.y, -cam.interest.z) * unit
	var up := Vector3(up_mmd.x, up_mmd.y, -up_mmd.z)
	if eye.is_equal_approx(target):
		return Transform3D(Basis.IDENTITY, eye)
	return Transform3D(Basis.looking_at(target - eye, up), eye)
