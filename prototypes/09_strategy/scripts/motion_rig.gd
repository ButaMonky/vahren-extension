# 編集画面とゲームで共通に使う、2D ボーン・絵・キーフレームのデータ。
extends RefCounted

const Keyframes = preload("res://scripts/keyframes.gd")
const FORMAT := "vahren-motion"
const VERSION := 1
const CHANNELS := ["x", "y", "rotation", "scale_x", "scale_y"]
const EASINGS := ["linear", "in", "out", "inout", "step", "curve"]
const CORNER_UVS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const MESH_UVS := [
	Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0),
	Vector2(0, 0.5), Vector2(0.5, 0.5), Vector2(1, 0.5),
	Vector2(0, 1), Vector2(0.5, 1), Vector2(1, 1),
]

const MESH_TRIANGLES := [[0, 1, 4], [0, 4, 3], [1, 2, 5], [1, 5, 4], [3, 4, 7], [3, 7, 6], [4, 5, 8], [4, 8, 7]]
const TOPOLOGY_MAX_VERTICES := 32
const TOPOLOGY_MAX_TRIANGLES := 64


const ANGLE_CORRECTION_LIMIT := 16
const PART_CORRECTION_RANGE := 2048.0
const VERTEX_CORRECTION_RANGE := 2.0
const ANGLE_CORRECTION_EASINGS := {
	"linear":"直線", "in":"ゆっくり始める", "out":"ゆっくり止める", "inout":"両端をゆっくり",
}


static func validate(data: Dictionary) -> String:
	if data.get("format") != FORMAT or data.get("version") != VERSION:
		return "モーションの形式または版が違います。"
	if not data.get("name") is String or not data.get("bones") is Array or not data.get("parts") is Array or not data.get("clips") is Dictionary:
		return "名前・ボーン・絵・動きの項目を確認してください。"
	var parents := {}
	for bone in data.bones:
		if not bone is Dictionary or not _valid_id(bone.get("id")):
			return "ボーンの ID が空です。"
		var id: String = bone.id
		if parents.has(id) or not bone.get("parent", "") is String or not _valid_transform(bone):
			return "ボーン %s の ID・親・座標を確認してください。" % id
		var problem := joint_limit_error(bone)
		if not problem.is_empty():
			return problem
		parents[id] = bone.get("parent", "")
	var checked := {}
	for id in parents:
		var chain := {}
		var current: String = id
		while not current.is_empty() and not checked.has(current):
			if not parents.has(current) or chain.has(current):
				return "ボーン %s の親が見つからないか、親子関係が輪になっています。" % id
			chain[current] = true
			current = parents[current]
		checked.merge(chain)
	var pairing := _mirror_pairs_problem(data.get("mirror_pairs", []), parents)
	if not pairing.is_empty():
		return pairing
	var poses := _saved_poses_problem(data.get("saved_poses", {}))
	if not poses.is_empty():
		return poses
	var part_ids := {}
	for part in data.parts:
		if not part is Dictionary or not _valid_id(part.get("id")):
			return "絵の ID が空です。"
		var id: String = part.id
		if part_ids.has(id) or not parents.has(part.get("bone")) or not _valid_transform(part):
			return "絵 %s の ID・ボーン・座標を確認してください。" % id
		if not part.get("image", "") is String or not part.get("image_far", "") is String or not _valid_point(part.get("pivot", [0, 0])):
			return "絵 %s の画像・原点を確認してください。" % id
		for key: String in ["pivot_near", "pivot_far"]:
			if part.has(key) and not _valid_point(part[key]):
				return "絵 %s の向きごとの支点を確認してください。" % id
		if not _finite_number(part.get("order_near", 0)) or not _finite_number(part.get("order_far", 0)):
			return "絵 %s の重ね順が数値ではありません。" % id
		if not part.get("visible_near", true) is bool or not part.get("visible_far", true) is bool:
			return "絵 %s の表示には、表示するか隠すかを指定してください。" % id
		if part.has("angle_correction"):
			var problem := angle_correction_problem(part.angle_correction, parents, PART_CORRECTION_RANGE)
			if not problem.is_empty():
				return "絵 %s の角度補正  %s" % [id, problem]
		if not _valid_corners(part, parents):
			return "絵 %s の四隅の骨またはずれを確認してください。" % id
		if part.has("mesh") and not _valid_mesh(part, parents):
			return "絵 %s の九点のボーン・ずれ・重みを確認してください。四隅と九点は同じ絵に指定できません。" % id
		if part.has("mesh_topology"):
			if part.has("mesh") or part.has("corner_bones") or part.has("corner_offsets"):
				return "絵 %s の変形方式は一つだけ選んでください。" % id
			var mesh_problem := topology_problem(part.mesh_topology, parents)
			if not mesh_problem.is_empty():
				return "絵 %s：%s" % [id, mesh_problem]
		part_ids[id] = true
	var issue := _validate_image_variants(data.get("expressions", {}), part_ids, "表情")
	if not issue.is_empty():
		return issue
	issue = _validate_image_variants(data.get("mouths", {}), part_ids, "口の形", true)
	if not issue.is_empty():
		return issue
	for id in data.clips:
		var clip: Variant = data.clips[id]
		if not _valid_id(id) or not clip is Dictionary:
			return "動きの ID または設定を確認してください。"
		var duration: Variant = clip.get("duration")
		if not _finite_number(duration) or float(duration) <= 0.0 or not clip.get("loop", false) is bool:
			return "動き %s の長さ・くり返しを確認してください。" % id
		if id in ["idle", "walk"] and clip.has("blend_seconds"):
			var seconds: Variant = clip.blend_seconds
			if not _finite_number(seconds) or float(seconds) < 0.0 or float(seconds) > 1.0:
				return "動き %s の切り替え時間には 0～1 秒を指定してください。" % id
		var tracks: Variant = clip.get("tracks", {})
		if not tracks is Dictionary:
			return "動き %s のキーフレームを確認してください。" % id
		for bone_id in tracks:
			var track: Variant = tracks[bone_id]
			if not parents.has(bone_id) or not track is Dictionary:
				return "動き %s のボーンが見つかりません。" % id
			for channel in track:
				if channel not in CHANNELS or not _valid_keys(track[channel], float(duration)):
					return "動き %s の %s / %s のキーフレームを確認してください。" % [id, bone_id, channel]
		if clip.has("spear") and not _valid_spear(clip.spear, parents, part_ids, float(duration)):
			return "動き %s の槍の始点・終点・当たり時間を確認してください。" % id
	return ""


static func _valid_id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


# 見本の名前と差し替え先を確かめる。口の形はパーツのPNG画像として保存する。
static func _validate_image_variants(variants: Variant, parts: Dictionary, label: String, png_only := false) -> String:
	if not variants is Dictionary:
		return label + "差分の形式を確認してください。"
	for id in variants:
		if not _valid_id(id) or not variants[id] is Dictionary:
			return label + "の名前と差し替える画像を確認してください。"
		for part in variants[id]:
			var image: Variant = variants[id][part]
			if not parts.has(part) or not _valid_id(image) or (png_only and image.get_extension().to_lower() != "png"):
				return "%s「%s」の差し替え先や画像を確認してください。" % [label, id]
	return ""


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


# 保存時と手足の姿勢の計算時に、同じ範囲を受け付ける。
static func joint_limit_error(bone: Dictionary) -> String:
	if not bone.has("limit_min_deg") and not bone.has("limit_max_deg"):
		return ""
	var id: String = bone.get("id", "")
	if not _finite_number(bone.get("limit_min_deg")) or not _finite_number(bone.get("limit_max_deg")):
		return "ボーン %s の角度制限には下限と上限を数値で指定してください。" % id
	if bone.limit_min_deg > bone.limit_max_deg:
		return "ボーン %s の角度制限は下限を上限以下にしてください。" % id
	return ""


static func _valid_point(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _finite_number(value[0]) and _finite_number(value[1])


# 時計回りの四隅には、存在する骨と有限のずれだけを指定できる。
static func _valid_corners(part: Dictionary, bones: Dictionary) -> bool:
	if part.has("corner_bones"):
		var pins: Variant = part.corner_bones
		if not pins is Array or pins.size() != CORNER_UVS.size():
			return false
		for pin in pins:
			if not pin is String or (not pin.is_empty() and not bones.has(pin)):
				return false
	if part.has("corner_offsets"):
		var offsets: Variant = part.corner_offsets
		if not offsets is Array or offsets.size() != CORNER_UVS.size():
			return false
		for pair in offsets:
			if not _valid_point(pair) or not _point(pair).is_finite():
				return false
	return true


# 九点は上の行から順に置く。空のボーンは絵本来の位置を使う。
static func _valid_mesh(part: Dictionary, bones: Dictionary) -> bool:
	if part.has("corner_bones") or part.has("corner_offsets"):
		return false
	var mesh: Variant = part.mesh
	if not mesh is Array or mesh.size() != MESH_UVS.size():
		return false
	for pin in mesh:
		if not _valid_mesh_pin(pin, bones):
			return false
	return true


static func _valid_mesh_pin(pin: Variant, bones: Dictionary) -> bool:
	if not pin is Dictionary:
		return false
	var bone: Variant = pin.get("bone", "")
	var offset: Variant = pin.get("offset", [0, 0])
	return bone is String and (bone.is_empty() or bones.has(bone)) \
		and _valid_point(offset) and _point(offset).is_finite() \
		and (not pin.has("blend") or _valid_mesh_blend(pin.blend, bones)) \
		and (not pin.has("angle_correction") or angle_correction_problem(pin.angle_correction, bones,
			VERTEX_CORRECTION_RANGE).is_empty())


# X・Y は画像パーツでは px、頂点では画像寸法を1とするずれ。
static func angle_correction_problem(rule: Variant, bones: Dictionary, limit: float) -> String:
	if not rule is Dictionary or not rule.get("bone") is String or not bones.has(rule.bone):
		return "角度に使う骨を選んでください。"
	var keys: Variant = rule.get("keys")
	if not keys is Array or keys.size() < 2 or keys.size() > ANGLE_CORRECTION_LIMIT:
		return "補正の点を2〜%d個指定してください。" % ANGLE_CORRECTION_LIMIT
	var last := -INF
	for entry: Variant in keys:
		if not entry is Array or entry.size() != 3 or not _finite_number(entry[0]) or not _valid_point(entry[1]):
			return "各点に角度と横・縦のずれを指定してください。"
		var angle := float(entry[0])
		if angle < -180.0 or angle > 180.0 or angle <= last:
			return "角度は −180〜180° の範囲で、重複せず小さい順に指定してください。"
		var offset := _point(entry[1])
		if absf(offset.x) > limit or absf(offset.y) > limit or not ANGLE_CORRECTION_EASINGS.has(entry[2]):
			return "横・縦のずれと補正曲線のつなぎ方を確認してください。"
		last = angle
	return ""


# 元のピンと重みを残し、元の三角形と同じ向きに切る。
static func topology_from_part(part: Dictionary) -> Dictionary:
	var vertices: Array = []
	if part.has("mesh"):
		for i in MESH_UVS.size():
			var vertex: Dictionary = part.mesh[i].duplicate(true)
			var uv: Vector2 = MESH_UVS[i]
			vertex.uv = [uv.x, uv.y]
			vertices.append(vertex)
		return {"vertices":vertices, "triangles":MESH_TRIANGLES.duplicate(true)}
	var bones: Array = part.get("corner_bones", ["", "", "", ""])
	var offsets: Array = part.get("corner_offsets", [[0, 0], [0, 0], [0, 0], [0, 0]])
	for i in CORNER_UVS.size():
		var uv: Vector2 = CORNER_UVS[i]
		vertices.append({"uv":[uv.x, uv.y], "bone":bones[i], "offset":offsets[i].duplicate()})
	return {"vertices":vertices, "triangles":[[0, 1, 2], [0, 2, 3]]}


# 編集中の図形もファイルと同じ検査に通す。面積は元画像の UV で調べる。
static func topology_problem(topology: Variant, bones: Dictionary) -> String:
	if not topology is Dictionary:
		return "メッシュの頂点と面を確認してください。"
	var vertices: Variant = topology.get("vertices")
	var triangles: Variant = topology.get("triangles")
	if not vertices is Array or vertices.size() < 3 or vertices.size() > TOPOLOGY_MAX_VERTICES:
		return "頂点は3〜%d個にしてください。" % TOPOLOGY_MAX_VERTICES
	if not triangles is Array or triangles.is_empty() or triangles.size() > TOPOLOGY_MAX_TRIANGLES:
		return "三角形の面を1〜%d枚にしてください。" % TOPOLOGY_MAX_TRIANGLES
	var uvs := PackedVector2Array()
	for i in vertices.size():
		var vertex: Variant = vertices[i]
		if not _valid_mesh_pin(vertex, bones) or not _valid_point(vertex.get("uv")):
			return "頂点 %d の画像座標・骨・ずれ・重みを確認してください。" % (i + 1)
		var uv := _point(vertex.uv)
		if not uv.is_finite() or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
			return "頂点 %d の画像座標は0〜100％にしてください。" % (i + 1)
		uvs.append(uv)
	var seen := {}
	for face_index in triangles.size():
		var triangle: Variant = triangles[face_index]
		if not triangle is Array or triangle.size() != 3:
			return "面 %d には頂点を3つ指定してください。" % (face_index + 1)
		var corners: Array[int] = []
		for index in triangle:
			if not _finite_number(index) or float(index) != floorf(float(index)) or index < 0 or index >= uvs.size():
				return "面 %d に存在しない頂点があります。" % (face_index + 1)
			corners.append(int(index))
		var area := (uvs[corners[1]] - uvs[corners[0]]).cross(uvs[corners[2]] - uvs[corners[0]])
		if absf(area) <= 0.00000001:
			return "面 %d の面積がゼロです。" % (face_index + 1)
		corners.sort()
		var key := Vector3i(corners[0], corners[1], corners[2])
		if seen.has(key):
			return "面 %d と面 %d が重複しています。" % [seen[key], face_index + 1]
		seen[key] = face_index + 1
	return ""


static func topology_indices(triangles: Array) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for triangle: Array in triangles:
		for vertex in triangle:
			indices.append(int(vertex))
	return indices


# 副ボーンと重みを両方確認する。空文字の副ボーンは絵本来の姿勢を指す。
static func _valid_mesh_blend(blend: Variant, bones: Dictionary) -> bool:
	if not blend is Dictionary:
		return false
	var bone: Variant = blend.get("bone")
	var weight: Variant = blend.get("weight")
	return bone is String and (bone.is_empty() or bones.has(bone)) \
		and _finite_number(weight) and float(weight) >= 0.0 and float(weight) <= 1.0


# 既存の2骨をそのまま読み、同じ骨が両方に入っている場合は合計する。
static func pin_weight(pin: Dictionary, bone: String) -> float:
	var primary: String = pin.get("bone", "")
	var blend: Dictionary = pin.get("blend", {})
	var secondary: String = blend.get("bone", primary)
	var weight: float = blend.get("weight", 0.0)
	return (1.0 - weight if primary == bone else 0.0) + (weight if secondary == bone else 0.0)


# 3本目を選ぶ場合は重い方の既存骨を残す。同率なら主骨を残す。
static func set_pin_weight(pin: Dictionary, bone: String, value: float, fallback: String) -> bool:
	if not is_finite(value):
		return false
	var weight := clampf(value, 0.0, 1.0)
	if is_equal_approx(pin_weight(pin, bone), weight):
		return false
	var primary: String = pin.get("bone", "")
	var blend: Dictionary = pin.get("blend", {})
	var secondary: String = blend.get("bone", primary)
	if primary == bone and secondary != bone:
		blend.weight = 1.0 - weight
	elif secondary == bone and primary != bone:
		blend.weight = weight
	else:
		var other: String = primary if float(blend.get("weight", 0.0)) <= 0.5 else secondary
		if other == bone:
			other = fallback
		if other == bone:
			return false
		pin.bone = other
		pin.blend = {"bone":bone, "weight":weight}
	return true


# 三角形の辺で接する頂点だけを均す。面を共有する辺も一度だけ数える。
static func pin_neighbours(topology: Dictionary) -> Array:
	var links: Array = []
	for i in topology.vertices.size():
		links.append({})
	for face: Array in topology.triangles:
		for i in 3:
			var a := int(face[i])
			var b := int(face[(i + 1) % 3])
			links[a][b] = true
			links[b][a] = true
	return links


# UV の中心線に対する相互の最寄りを対にする。重なった頂点を多重に塗らない。
static func pin_mirrors(vertices: Array) -> PackedInt32Array:
	var nearest := PackedInt32Array()
	nearest.resize(vertices.size())
	nearest.fill(-1)
	for i in vertices.size():
		var uv := _point(vertices[i].uv)
		var opposite := Vector2(1.0 - uv.x, uv.y)
		var distance := 0.015 * 0.015
		for j in vertices.size():
			var gap := opposite.distance_squared_to(_point(vertices[j].uv))
			if gap < distance:
				nearest[i] = j
				distance = gap
	var paired := nearest.duplicate()
	for i in nearest.size():
		if nearest[i] >= 0 and nearest[nearest[i]] != i:
			paired[i] = -1
	return paired


static func _valid_transform(value: Dictionary) -> bool:
	for channel in CHANNELS:
		if value.has(channel) and not _finite_number(value[channel]):
			return false
	return true


static func _valid_keys(keys: Variant, duration: float) -> bool:
	if not keys is Array:
		return false
	var previous := -1.0
	for key in keys:
		if not key is Array or key.size() < 2 or key.size() > 4:
			return false
		if not _finite_number(key[0]) or not _finite_number(key[1]):
			return false
		var time := float(key[0])
		if time < 0.0 or time > duration or time <= previous:
			return false
		previous = time
		var kind: Variant = key[2] if key.size() > 2 else "linear"
		if kind not in EASINGS:
			return false
		if kind == "curve":
			if key.size() != 4 or not key[3] is Array or key[3].size() != 4:
				return false
			for handle in key[3]:
				if not _finite_number(handle) or float(handle) < 0.0 or float(handle) > 1.0:
					return false
	return true


static func _valid_spear(spear: Variant, parents: Dictionary, part_ids: Dictionary, duration: float) -> bool:
	if not spear is Dictionary or not parents.has(spear.get("bone")):
		return false
	if spear.has("part") and not part_ids.has(spear.part):
		return false
	if not _valid_point(spear.get("from")) or not _valid_point(spear.get("to")):
		return false
	if not _finite_number(spear.get("tip_offset", 0)) or float(spear.get("tip_offset", 0)) < 0.0:
		return false
	if not _finite_number(spear.get("hit_start")) or not _finite_number(spear.get("hit_end")):
		return false
	var start := float(spear.hit_start)
	var end := float(spear.hit_end)
	return start >= 0.0 and start < end and end <= duration and _valid_keys(spear.get("keys"), duration)


static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and validate(parsed).is_empty():
		return parsed
	return {}


static func save_file(path: String, data: Dictionary) -> Error:
	if not validate(data).is_empty():
		return ERR_INVALID_DATA
	var destination := ProjectSettings.globalize_path(path)
	var temporary := "%s.%s.tmp" % [destination, Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t", false, true) + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temporary, destination)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result


static func image_path(document_path: String, image: String) -> String:
	return image if image.is_absolute_path() else document_path.get_base_dir().path_join(image).simplify_path()


static func read_image(document_path: String, image: String) -> Texture2D:
	if image.is_empty():
		return null
	var path := image_path(document_path, image)
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	if not FileAccess.file_exists(path):
		return null
	var drawable := Image.new()
	if drawable.load(path) != OK:
		return null
	return ImageTexture.create_from_image(drawable)


# 付け替える骨の基準姿勢を新しい親の座標へ変換し、表現できる場合だけ反映する。
static func reparent_rest(rig: Dictionary, bone_id: String, parent_id: String) -> String:
	var records: Variant = rig.get("bones")
	if not records is Array:
		return "ボーンの一覧を確認してください。"
	var definitions := {}
	for bone: Variant in records:
		if not bone is Dictionary or not _valid_id(bone.get("id")) or definitions.has(bone.id) \
				or not bone.get("parent", "") is String or not _valid_transform(bone):
			return "ボーンの ID・親・座標を確認してください。"
		definitions[bone.id] = bone
	if not definitions.has(bone_id):
		return "付け替えるボーンが見つかりません。"
	if not parent_id.is_empty() and not definitions.has(parent_id):
		return "付け替え先の親が見つかりません。"
	var bone: Dictionary = definitions[bone_id]
	var ancestor := parent_id
	var seen := {}
	var singular_parent := false
	while not ancestor.is_empty():
		if ancestor == bone_id:
			return "親子関係が循環するため、この親には付け替えられません。"
		if seen.has(ancestor) or not definitions.has(ancestor):
			return "付け替え先の親子関係を確認してください。"
		seen[ancestor] = true
		var definition: Dictionary = definitions[ancestor]
		singular_parent = singular_parent or float(definition.get("scale_x", 1.0)) == 0.0 \
			or float(definition.get("scale_y", 1.0)) == 0.0
		ancestor = definition.get("parent", "")
	if bone.get("parent", "") == parent_id:
		return ""

	var bones := {}
	var invalid := {}
	_sample_chain(bone_id, definitions, {}, 0.0, bones, invalid)
	if not parent_id.is_empty():
		_sample_chain(parent_id, definitions, {}, 0.0, bones, invalid)
	if not bones.has(bone_id) or (not parent_id.is_empty() and not bones.has(parent_id)):
		return "基準姿勢の位置を計算できません。親子関係を確認してください。"
	var parent_pose: Transform2D = bones.get(parent_id, Transform2D.IDENTITY)
	var original: Transform2D = bones[bone_id]
	var determinant := parent_pose.determinant()
	if not parent_pose.is_finite() or not is_finite(determinant):
		return "付け替え先の親の基準姿勢を計算できません。"
	if singular_parent or determinant == 0.0:
		return "付け替え先の親の拡縮がゼロのため、位置を保てません。"

	var local := parent_pose.affine_inverse() * original
	if not local.is_finite():
		return "付け替え後の基準姿勢を計算できません。"
	var values := _local_channels(local, float(bone.get("scale_x", 1.0)))
	values.parent = parent_id
	var reconstructed := _sample_transform(values, {}, 0.0)
	if not reconstructed.is_finite() or not _reparent_basis_matches(local, reconstructed):
		return "せん断が発生するため、位置と角度を保って付け替えられません。"
	var world_pose := parent_pose * reconstructed
	if not world_pose.is_finite() or not _reparent_basis_matches(original, world_pose):
		return "付け替え後の軸の精度を保てません。"
	if world_pose.origin.distance_to(original.origin) > 0.001:
		return "付け替え後の座標の精度を保てません。"
	bone.merge(values, true)
	return ""


# X 軸がつぶれていても、Y 軸が残っていれば回転を求められる。
static func _local_channels(local: Transform2D, signed_scale: float) -> Dictionary:
	var rotation := local.x.angle()
	if local.x == Vector2.ZERO and local.y != Vector2.ZERO:
		rotation = local.y.angle() - PI * 0.5
	var scale_x := sqrt(local.x.x * local.x.x + local.x.y * local.x.y)
	if scale_x > 0.0 and signed_scale < 0.0:
		rotation = wrapf(rotation + PI, -PI, PI)
		scale_x = -scale_x
	var scale_y := -sin(rotation) * local.y.x + cos(rotation) * local.y.y
	return {"x": local.origin.x, "y": local.origin.y, "rotation": rad_to_deg(rotation),
		"scale_x": scale_x, "scale_y": scale_y}


# 短い軸でも、軸自体の大きさに対する誤差からせん断を判定する。
static func _reparent_basis_matches(reference: Transform2D, result: Transform2D) -> bool:
	for axis in 2:
		var expected: Vector2 = reference[axis]
		var actual: Vector2 = result[axis]
		var magnitude := maxf(absf(expected.x), absf(expected.y))
		var error := maxf(absf(expected.x - actual.x), absf(expected.y - actual.y))
		if error > magnitude * 0.00001:
			return false
	return true


static func mirror_pairs_problem(data: Dictionary, pairs: Variant) -> String:
	var bones := {}
	for bone: Dictionary in data.bones:
		bones[bone.id] = true
	return _mirror_pairs_problem(pairs, bones)


static func _mirror_pairs_problem(pairs: Variant, bones: Dictionary) -> String:
	if not pairs is Array:
		return "左右の骨の組を確認してください。"
	var used := {}
	for pair: Variant in pairs:
		if not pair is Array or pair.size() != 2:
			return "一組につき左と右の骨を一つずつ指定してください。"
		for id: Variant in pair:
			if not id is String or not bones.has(id):
				return "左右の両方に作品内の骨を指定してください。"
			if used.has(id):
				return "同じ骨を二度指定することはできません。"
			used[id] = true
	return ""


# 反対側の親の変換も含めて計算する。文書への書き込みは呼び出し側でまとめて行う。
static func mirror_pose(data: Dictionary, clip_id: String, seconds: float, direction: String) -> Dictionary:
	var clip: Dictionary = data.get("clips", {}).get(clip_id, {})
	var pairs: Variant = data.get("mirror_pairs", [])
	var problem := mirror_pairs_problem(data, pairs)
	if not problem.is_empty():
		return {"problem": problem}
	if pairs.is_empty():
		return {"problem": "先に左右の骨の組を指定してください。"}
	if clip.is_empty() or not is_finite(seconds) or not direction in ["left_to_right", "right_to_left", "swap"]:
		return {"problem": "動きと反転する方向を選んでください。"}
	var time := clampf(seconds, 0.0, float(clip.duration))
	var definitions := {}
	for bone: Dictionary in data.bones:
		definitions[bone.id] = bone
	var tracks: Dictionary = clip.get("tracks", {})
	var original := {}
	var invalid := {}
	for id: String in definitions:
		_sample_chain(id, definitions, tracks, time, original, invalid)
	if not invalid.is_empty():
		return {"problem": "骨の親子関係を確認してください。"}

	var targets := {}
	var paired := {}
	for pair: Array in pairs:
		paired[pair[0]] = true
		paired[pair[1]] = true
		if direction != "right_to_left":
			targets[pair[1]] = pair[0]
		if direction != "left_to_right":
			targets[pair[0]] = pair[1]
	if direction != "swap":
		for source: String in targets.values():
			var parent: String = definitions[source].get("parent", "")
			while not parent.is_empty():
				if targets.has(parent):
					return {"problem": "写し元の親が反対側の組にあります。左右の組を確認してください。"}
				parent = definitions[parent].get("parent", "")

	var axis := 0.0
	for bone: Dictionary in data.bones:
		if bone.get("parent", "").is_empty() and not paired.has(bone.id):
			var center: Transform2D = original[bone.id]
			axis = center.origin.x
			break
	var reverse := Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2.ZERO)
	var across := Transform2D(reverse.x, reverse.y, Vector2(2.0 * axis, 0.0))
	var mirrored := {}
	for id: String in targets:
		mirrored[id] = across * original[targets[id]] * reverse
	var values := {}
	for id: String in targets:
		var bone: Dictionary = definitions[id]
		var parent: String = bone.get("parent", "")
		_sample_chain(parent, definitions, tracks, time, mirrored, invalid)
		var base: Transform2D = mirrored.get(parent, Transform2D.IDENTITY)
		var desired: Transform2D = mirrored[id]
		if not base.is_finite() or base.determinant() == 0.0:
			return {"problem": "反転先の親の拡縮をゼロ以外にしてください。"}
		var local := base.affine_inverse() * desired
		var lanes: Dictionary = tracks.get(id, {})
		var channels := _local_channels(local, _channel(bone, lanes, "scale_x", time, 1.0))
		var old_angle := _channel(bone, lanes, "rotation", time)
		channels.rotation = old_angle + wrapf(float(channels.rotation) - old_angle, -180.0, 180.0)
		var rebuilt := _sample_transform(channels, {}, 0.0)
		if not local.is_finite() or not rebuilt.is_finite() or not _reparent_basis_matches(local, rebuilt):
			return {"problem": "縦横の倍率と親の回転が合わず、反転した形を位置・回転・拡縮のキーで表せません。"}
		var changed := {}
		for channel: String in CHANNELS:
			var old := _channel(bone, lanes, channel, time, 1.0 if channel.begins_with("scale") else 0.0)
			if not is_equal_approx(old, float(channels[channel])):
				changed[channel] = channels[channel]
		if not changed.is_empty():
			values[id] = changed
	return {"problem": "", "values": values}


# 名前付きの姿勢は、同じ骨組みで再利用できる親座標の値を持つ。
static func local_pose(data: Dictionary, clip_id: String, seconds: float) -> Dictionary:
	var clip: Dictionary = data.get("clips", {}).get(clip_id, {})
	var tracks: Dictionary = clip.get("tracks", {})
	var time := clampf(seconds, 0.0, float(clip.get("duration", 0.0)))
	var result := {}
	for bone: Dictionary in data.get("bones", []):
		var lanes: Dictionary = tracks.get(bone.id, {})
		var values := {}
		for channel: String in CHANNELS:
			values[channel] = _channel(bone, lanes, channel, time, 1.0 if channel.begins_with("scale") else 0.0)
		result[bone.id] = values
	return result


static func _saved_poses_problem(poses: Variant) -> String:
	if not poses is Dictionary:
		return "保存した姿勢の一覧を確認してください。"
	for title: Variant in poses:
		if not _valid_id(title) or not poses[title] is Dictionary:
			return "保存した姿勢の名前と内容を確認してください。"
		var pose: Dictionary = poses[title]
		for id: Variant in pose:
			var values: Variant = pose[id]
			if not _valid_id(id) or not values is Dictionary or values.size() != CHANNELS.size():
				return "姿勢「%s」に入っている骨と値を確認してください。" % title
			for channel: String in CHANNELS:
				if not _finite_number(values.get(channel)):
					return "姿勢「%s」の位置・回転・拡縮に数値を入れてください。" % title
	return ""


# 描く位置は transform に、画像の支点は pivot に返す。向きは絵と重ね順で表す。
# locked_target は呼び出し側が技の開始時に固定した、リグ原点からの位置。
static func sample(data: Dictionary, clip_id: String, time: float, facing: String = "near", locked_target: Variant = null, expression := "", mouth := "",
		corrections := true, expression_driver: Dictionary = {}, expression_axes: Array[Dictionary] = []) -> Dictionary:
	var clips: Dictionary = data.get("clips", {})
	var clip: Dictionary = clips.get(clip_id, {}) if not clip_id.is_empty() else {}
	var elapsed := _clip_time(clip, time)
	if not expression_driver.get("clip", "").is_empty() or not expression_axes.is_empty():
		var drivers: Array[Dictionary] = [expression_driver]
		drivers.append_array(expression_axes)
		clip = _overlay_expression(clip, clips, drivers)
	return _sample_pose(data, clip, elapsed, facing, locked_target, expression, mouth, corrections)


# 同じ骨でも、別々の項目であれば複数の表情の動きを同時に使える。
static func _overlay_expression(body: Dictionary, clips: Dictionary, drivers: Array[Dictionary]) -> Dictionary:
	var overrides := _expression_overrides(clips, drivers)
	if overrides.is_empty():
		return body
	var result := body.duplicate()
	var tracks: Dictionary = body.get("tracks", {}).duplicate()
	for id: String in overrides:
		var lanes: Dictionary = tracks.get(id, {}).duplicate()
		lanes.merge(overrides[id], true)
		tracks[id] = lanes
	result.tracks = tracks
	return result


# 出生点だけを読む場合は、発生器の骨とその親の動きだけを調べる。
static func _expression_overrides(clips: Dictionary, drivers: Array[Dictionary], bone_ids: Array[String] = []) -> Dictionary:
	var overrides := {}
	for driver: Dictionary in drivers:
		var motion: Dictionary = clips.get(driver.get("clip", ""), {})
		var time := float(motion.get("duration", 0.0)) * clampf(driver.get("progress", 0.0), 0.0, 100.0) / 100.0
		var motion_tracks: Dictionary = motion.get("tracks", {})
		var affected: Array = motion_tracks.keys() if bone_ids.is_empty() else bone_ids
		for id: String in affected:
			if not motion_tracks.has(id):
				continue
			var lanes: Dictionary = overrides.get_or_add(id, {})
			for channel: String in motion_tracks[id]:
				var keys: Array = motion_tracks[id][channel]
				if not keys.is_empty():
					lanes[channel] = [[0.0, Keyframes.sample(keys, time)]]
	return overrides


# 一つの骨までの親子の順を前もって取り出す。絵やメッシュはこの計算には要らない。
static func bone_chain(data: Dictionary, bone_id: String) -> Array[Dictionary]:
	var definitions := {}
	for bone: Dictionary in data.get("bones", []):
		definitions[bone.id] = bone
	var chain: Array[Dictionary] = []
	var seen := {}
	while not bone_id.is_empty():
		if not definitions.has(bone_id) or seen.has(bone_id):
			return []
		seen[bone_id] = true
		var bone: Dictionary = definitions[bone_id]
		chain.append(bone)
		bone_id = bone.get("parent", "")
	chain.reverse()
	return chain


# クリップの間に動かない骨は、出生時刻ごとに計算し直さず元と同じ順に掛ける。
static func prepare_bone_transform(data: Dictionary, clip_id: String, chain: Array[Dictionary]) -> Dictionary:
	var clip: Dictionary = data.get("clips", {}).get(clip_id, {})
	var tracks: Dictionary = clip.get("tracks", {})
	var samples := []
	var bone_ids: Array[String] = []
	for bone: Dictionary in chain:
		bone_ids.append(bone.id)
		var lanes: Dictionary = tracks.get(bone.id, {})
		if lanes.is_empty():
			samples.append(_sample_transform(bone, lanes, 0.0))
		else:
			samples.append([bone, lanes])
	return {"clip":clip, "samples":samples, "chain":chain, "bone_ids":bone_ids}


# 姿勢全体の描画と同じ補間・拡大・回転で、親から先端までの変換を積む。
static func sample_bone_transform(prepared: Dictionary, time: float, clips: Dictionary = {},
		drivers: Array[Dictionary] = []) -> Transform2D:
	var elapsed := _clip_time(prepared.clip, time)
	if not drivers.is_empty():
		var overrides := _expression_overrides(clips, drivers, prepared.bone_ids)
		if not overrides.is_empty():
			return _sample_expression_chain(prepared, elapsed, overrides)
	var transform := Transform2D.IDENTITY
	for step: Variant in prepared.samples:
		if step is Transform2D:
			transform *= step
		else:
			transform *= _sample_transform(step[0], step[1], elapsed)
	return transform


# 表情が当たった項目を上書きし、体の残りの動きを同じ時刻で評価する。
static func _sample_expression_chain(prepared: Dictionary, time: float, overrides: Dictionary) -> Transform2D:
	var transform := Transform2D.IDENTITY
	var tracks: Dictionary = prepared.clip.get("tracks", {})
	for bone: Dictionary in prepared.chain:
		var lanes: Dictionary = tracks.get(bone.id, {})
		if overrides.has(bone.id):
			lanes = lanes.merged(overrides[bone.id], true)
		transform *= _sample_transform(bone, lanes, time)
	return transform


# 待機と歩行はそれぞれの長さで進め、骨を親につなぐ前に姿勢を混ぜる。
static func sample_locomotion(data: Dictionary, time: float, facing: String, walk_weight: float) -> Dictionary:
	if not is_finite(walk_weight) or walk_weight <= 0.0:
		return sample(data, "idle", time, facing)
	if walk_weight >= 1.0:
		return sample(data, "walk", time, facing)
	var idle: Dictionary = data.get("clips", {}).get("idle", {})
	var walk: Dictionary = data.get("clips", {}).get("walk", {})
	return _sample_pose(data, idle, _clip_time(idle, time), facing, null, "", "",
		true, walk, _clip_time(walk, time), walk_weight)


# 経過秒を一つの動きの再生位置に直す。
static func _clip_time(clip: Dictionary, time: float) -> float:
	var duration := float(clip.get("duration", 0))
	var elapsed := time if is_finite(time) else 0.0
	if duration > 0.0:
		return fposmod(elapsed, duration) if clip.get("loop", false) else clampf(elapsed, 0.0, duration)
	return elapsed


static func visibility_field(facing: String) -> String:
	return "visible_far" if facing == "far" else "visible_near"


static func part_visible(part: Dictionary, facing: String) -> bool:
	return part.get(visibility_field(facing), true)


static func part_order(part: Dictionary, facing: String) -> int:
	var near: int = int(part.get("order_near", 0))
	return int(part.get("order_far", near)) if facing == "far" else near


# 奥専用の素材を持たないときは、表示する手前の素材と支点を一緒に使う。
static func part_image_slot(part: Dictionary, facing: String) -> String:
	return "far" if facing == "far" and not str(part.get("image_far", "")).is_empty() else "near"


# 骨を評価し、通常の絵・四隅・九点メッシュで同じ骨の姿勢を共有する。
static func _sample_pose(data: Dictionary, clip: Dictionary, elapsed: float, facing: String,
		locked_target: Variant, expression: String, mouth: String, corrections := true, walk: Dictionary = {},
		walk_time := 0.0, walk_weight := 0.0) -> Dictionary:
	var tracks: Dictionary = clip.get("tracks", {})
	var walk_tracks: Dictionary = walk.get("tracks", {})
	var definitions := {}
	for bone in data.get("bones", []):
		definitions[bone.id] = bone
	var bones := {}
	var invalid := {}
	for id in definitions:
		_sample_chain(id, definitions, tracks, elapsed, bones, invalid, walk_tracks, walk_time, walk_weight)
	var driver_angles := {}
	var driver := func(id: String) -> float:
		if not driver_angles.has(id):
			var rest: Dictionary = definitions[id]
			var lanes: Dictionary = tracks.get(id, {})
			var degrees := _channel(rest, lanes, "rotation", elapsed)
			if walk_weight > 0.0:
				var walking := _channel(rest, walk_tracks.get(id, {}), "rotation", walk_time)
				var turn := fmod(walking - degrees, 360.0)
				# 本体と同じ回り方を使い、補正に渡す度数の境目は往復変換で越えない。
				var rendered_turn := rad_to_deg(angle_difference(deg_to_rad(degrees), deg_to_rad(walking)))
				turn += roundf((rendered_turn - turn) / 360.0) * 360.0
				degrees += turn * walk_weight
			driver_angles[id] = correction_angle(degrees, float(rest.get("rotation", 0.0)))
		return driver_angles[id]
	var spear_config: Dictionary = clip.get("spear", {})
	var spear := _sample_spear(spear_config, bones, elapsed, locked_target)
	var walk_config: Dictionary = walk.get("spear", {})
	var walk_spear := _sample_spear(walk_config, bones, walk_time, null) if not walk_config.is_empty() else {}
	var mix_spear_art := walk_weight > 0.0 and (not spear.is_empty() or not walk_spear.is_empty())
	var parts := []
	var part_hidden := false
	var rest_bones: Variant = null
	var rest_invalid: Variant = null
	var replacements: Dictionary = data.get("expressions", {}).get(expression, {})
	var mouth_images: Dictionary = {} if mouth.is_empty() else data.get("mouths", {}).get(mouth, {})
	for part in data.get("parts", []):
		if not part_visible(part, facing):
			part_hidden = true
			continue
		if not bones.has(part.bone):
			continue
		var local := _sample_transform(part, {}, elapsed)
		var transform: Transform2D = bones[part.bone] * local
		var bone_transform := transform
		if not spear.is_empty() and part.id == spear_config.get("part", ""):
			transform = _spear_art(spear_config, spear)
		if mix_spear_art:
			var destination := bone_transform
			if not walk_spear.is_empty() and part.id == walk_config.get("part", ""):
				destination = _spear_art(walk_config, walk_spear)
			if transform != destination:
				transform = transform.interpolate_with(destination, walk_weight)
		var slot := part_image_slot(part, facing)
		var image: String = part.get("image_far" if slot == "far" else "image", "")
		var shared_pivot: Array = part.get("pivot", [0, 0])
		var pivot := _point(shared_pivot if replacements.has(part.id) else part.get("pivot_" + slot, shared_pivot))
		var drawn := {
			"id": part.id, "bone": part.bone, "image": replacements.get(part.id, image),
			"transform": transform, "pivot": pivot,
			"order": part_order(part, facing),
			"_index": parts.size(),
		}
		if mouth_images.has(part.id):
			drawn.mouth_fallback = drawn.image
			drawn.mouth_fallback_pivot = drawn.pivot
			drawn.image = mouth_images[part.id]
			drawn.pivot = _point(shared_pivot)
		var mesh: Variant = part.get("mesh")
		var has_mesh: bool = mesh is Array and mesh.size() == MESH_UVS.size()
		var topology: Variant = part.get("mesh_topology")
		var custom: bool = topology is Dictionary and topology.get("vertices") is Array
		if custom or has_mesh or part.has("corner_bones") or part.has("corner_offsets"):
			if rest_bones == null:
				rest_bones = {}
				rest_invalid = {}
			if custom:
				_sample_mesh(topology.vertices, drawn, local, definitions, bones, rest_bones, rest_invalid,
					true, driver if corrections else Callable())
				drawn.topology_indices = topology_indices(topology.triangles)
			elif has_mesh:
				_sample_mesh(mesh, drawn, local, definitions, bones, rest_bones, rest_invalid,
					false, driver if corrections else Callable())
			else:
				_sample_corners(part, drawn, local, definitions, bones, rest_bones, rest_invalid)
		if corrections and part.has("angle_correction"):
			var rule: Dictionary = part.angle_correction
			_shift_part_geometry(drawn, _correction_at(rule.keys, driver.call(rule.bone)))
		parts.append(drawn)
	parts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order if a.order != b.order else a._index < b._index)
	for part in parts:
		part.erase("_index")
	var pose := {"bones": bones, "parts": parts, "spear": spear}
	if part_hidden:
		pose.has_hidden_parts = true
	return pose


# 行列ではなく局所回転を使う。親や負の倍率によって基準が変わることはない。
static func correction_angle(degrees: float, rest_degrees: float) -> float:
	var difference := fmod(degrees - rest_degrees, 360.0)
	if difference > 180.0:
		return difference - 360.0
	if difference < -180.0:
		return difference + 360.0
	return difference


static func _correction_at(keys: Array, angle: float) -> Vector2:
	if angle <= float(keys[0][0]):
		return _point(keys[0][1])
	for i in range(1, keys.size()):
		var right: Array = keys[i]
		if angle < float(right[0]):
			var left: Array = keys[i - 1]
			var t := inverse_lerp(float(left[0]), float(right[0]), angle)
			return _point(left[1]).lerp(_point(right[1]), Keyframes.ease_t(left[2], t))
	return _point(keys[-1][1])


# 絵全体のずれは、骨に固定した頂点を含めて同じだけ移動する。
static func _shift_part_geometry(part: Dictionary, local_delta: Vector2) -> void:
	if local_delta == Vector2.ZERO:
		return
	var transform: Transform2D = part.transform
	var delta := transform.basis_xform(local_delta)
	part.transform = transform.translated(delta)
	for key: String in ["corner_transforms", "mesh_transforms", "topology_transforms"]:
		if part.has(key):
			var transforms: Array[Transform2D] = part[key]
			for i in transforms.size():
				transforms[i] = transforms[i].translated(delta)


# 絵の寸法から左上・右上・右下・左下を求め、リグの座標で返す。硬い絵にも使える。
static func corner_positions(part: Dictionary, texture_size: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(CORNER_UVS.size())
	var pivot: Vector2 = part.pivot
	if part.has("corner_transforms"):
		var offsets: PackedVector2Array = part.corner_offsets
		var transforms: Array[Transform2D] = part.corner_transforms
		for i in CORNER_UVS.size():
			result[i] = transforms[i] * ((CORNER_UVS[i] + offsets[i]) * texture_size - pivot)
	else:
		var basis: Transform2D = part.transform
		for i in CORNER_UVS.size():
			result[i] = basis * (CORNER_UVS[i] * texture_size - pivot)
	return result


# 角は骨の基準姿勢からの変化だけを受ける。指定した瞬間に角の元位置は変わらない。
static func _sample_corners(part: Dictionary, drawn: Dictionary, local: Transform2D, definitions: Dictionary,
		bones: Dictionary, rest_bones: Dictionary, rest_invalid: Dictionary) -> void:
	var pins: Variant = part.get("corner_bones")
	var offsets: Variant = part.get("corner_offsets")
	var has_pins: bool = pins is Array and pins.size() == CORNER_UVS.size()
	var has_offsets: bool = offsets is Array and offsets.size() == CORNER_UVS.size()
	var transforms: Array[Transform2D] = []
	var positions := PackedVector2Array()
	var deformed := false
	for i in CORNER_UVS.size():
		var basis: Transform2D = drawn.transform
		var offset := _point(offsets[i]) if has_offsets and _valid_point(offsets[i]) else Vector2.ZERO
		if not offset.is_finite():
			offset = Vector2.ZERO
		deformed = deformed or offset != Vector2.ZERO
		if has_pins and pins[i] is String:
			var pinned: Variant = _pin_basis(pins[i], part.bone, local, definitions, bones, rest_bones, rest_invalid)
			if pinned is Transform2D:
				basis = pinned
				deformed = true
		transforms.append(basis)
		positions.append(offset)
	if deformed:
		drawn.corner_transforms = transforms
		drawn.corner_offsets = positions


# 四隅と九点で同じ基準姿勢を使い、結び直しただけでは画像が跳ねないようにする。
static func _pin_basis(pin: String, owner: String, local: Transform2D, definitions: Dictionary, bones: Dictionary,
		rest_bones: Dictionary, rest_invalid: Dictionary) -> Variant:
	if not bones.has(pin):
		return null
	if not rest_bones.has(pin):
		_sample_chain(pin, definitions, {}, 0.0, rest_bones, rest_invalid)
	if not rest_bones.has(owner):
		_sample_chain(owner, definitions, {}, 0.0, rest_bones, rest_invalid)
	if not rest_bones.has(pin) or not rest_bones.has(owner):
		return null
	var rest: Transform2D = rest_bones[pin]
	if rest.determinant() == 0.0:
		return null
	var delta: Transform2D = bones[pin] * rest.affine_inverse()
	var pinned: Transform2D = delta * rest_bones[owner] * local
	return pinned if pinned.is_finite() else null


# 九点をそのまま並べるので、まだ何も動かしていない絵にも編集位置がある。
static func _sample_mesh(mesh: Array, drawn: Dictionary, local: Transform2D, definitions: Dictionary,
		bones: Dictionary, rest_bones: Dictionary, rest_invalid: Dictionary, custom := false,
		driver := Callable()) -> void:
	var transforms: Array[Transform2D] = []
	var offsets := PackedVector2Array()
	var uvs := PackedVector2Array()
	for pin in mesh:
		var basis: Transform2D = drawn.transform
		var offset := Vector2.ZERO
		if pin is Dictionary:
			var saved_offset: Variant = pin.get("offset")
			if _valid_point(saved_offset):
				var point := _point(saved_offset)
				if point.is_finite():
					offset = point
			var id: Variant = pin.get("bone")
			if id is String and not id.is_empty():
				var pinned: Variant = _pin_basis(id, drawn.bone, local, definitions, bones, rest_bones, rest_invalid)
				if pinned is Transform2D:
					basis = pinned
			var blend: Variant = pin.get("blend")
			if blend is Dictionary:
				var amount: Variant = blend.get("weight")
				var weight := clampf(float(amount), 0.0, 1.0) if _finite_number(amount) else 0.0
				if weight > 0.0:
					var other: Transform2D = drawn.transform
					var other_id: Variant = blend.get("bone")
					if other_id is String and not other_id.is_empty():
						var pinned: Variant = _pin_basis(other_id, drawn.bone, local, definitions, bones, rest_bones, rest_invalid)
						if pinned is Transform2D:
							other = pinned
					basis = _mix_pin_bases(basis, other, weight)
			var rule: Variant = pin.get("angle_correction")
			if rule is Dictionary and driver.is_valid():
				offset += _correction_at(rule.keys, driver.call(rule.bone))
		transforms.append(basis)
		offsets.append(offset)
		if custom:
			uvs.append(_point(pin.uv))
	if custom:
		drawn.topology_transforms = transforms
		drawn.topology_offsets = offsets
		drawn.topology_uvs = uvs
	else:
		drawn.mesh_transforms = transforms
		drawn.mesh_offsets = offsets


# 同じピンを両方の姿勢へ置いた結果が、重みに沿って直線で移るよう軸と原点を混ぜる。
static func _mix_pin_bases(primary: Transform2D, secondary: Transform2D, weight: float) -> Transform2D:
	if weight == 1.0:
		return secondary
	if primary == secondary:
		return primary
	var primary_weight := 1.0 - weight
	return Transform2D(primary.x * primary_weight + secondary.x * weight,
		primary.y * primary_weight + secondary.y * weight,
		primary.origin * primary_weight + secondary.origin * weight)


# 九点を左上から行ごとに並べ、描画や入力に使うリグの座標で返す。
static func mesh_positions(part: Dictionary, texture_size: Vector2) -> PackedVector2Array:
	return _mesh_positions(part.pivot, texture_size, part.mesh_transforms, part.mesh_offsets, MESH_UVS)


static func topology_positions(part: Dictionary, texture_size: Vector2) -> PackedVector2Array:
	return _mesh_positions(part.pivot, texture_size, part.topology_transforms, part.topology_offsets, part.topology_uvs)


static func _mesh_positions(pivot: Vector2, texture_size: Vector2, transforms: Array[Transform2D],
		offsets: PackedVector2Array, uvs: Variant) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(uvs.size())
	for i in uvs.size():
		result[i] = transforms[i] * ((uvs[i] + offsets[i]) * texture_size - pivot)
	return result


# 配列の並び順に頼らず親から積む。不完全な親子関係も編集画面を止めない。
static func _sample_chain(id: String, definitions: Dictionary, tracks: Dictionary, time: float, bones: Dictionary,
		invalid: Dictionary, walk_tracks: Dictionary = {}, walk_time := 0.0, walk_weight := 0.0) -> void:
	var chain: Array[String] = []
	var seen := {}
	var current := id
	var base := Transform2D.IDENTITY
	while not current.is_empty():
		if bones.has(current):
			base = bones[current]
			break
		if invalid.has(current) or not definitions.has(current) or seen.has(current):
			for bone_id in chain:
				invalid[bone_id] = true
			return
		seen[current] = true
		chain.append(current)
		current = definitions[current].get("parent", "")
	for index in range(chain.size() - 1, -1, -1):
		var bone_id := chain[index]
		var other: Dictionary = walk_tracks.get(bone_id, {}) if walk_weight > 0.0 else walk_tracks
		var local := _sample_transform(definitions[bone_id], tracks.get(bone_id, {}), time, other, walk_time, walk_weight)
		base = base * local
		bones[bone_id] = base


static func _sample_transform(rest: Dictionary, tracks: Dictionary, time: float, walk_tracks: Dictionary = {},
		walk_time := 0.0, walk_weight := 0.0) -> Transform2D:
	var position := Vector2(_channel(rest, tracks, "x", time), _channel(rest, tracks, "y", time))
	var scale := Vector2(_channel(rest, tracks, "scale_x", time, 1.0), _channel(rest, tracks, "scale_y", time, 1.0))
	var angle := _sample_rotation(rest, tracks, time, walk_tracks, walk_time, walk_weight)
	# 行列から分解すると反転や倍率ゼロで向きが変わるため、作者の値を先に補間する。
	if walk_weight > 0.0:
		var walk_position := Vector2(_channel(rest, walk_tracks, "x", walk_time), _channel(rest, walk_tracks, "y", walk_time))
		var walk_scale := Vector2(_channel(rest, walk_tracks, "scale_x", walk_time, 1.0), _channel(rest, walk_tracks, "scale_y", walk_time, 1.0))
		position = position.lerp(walk_position, walk_weight)
		scale = scale.lerp(walk_scale, walk_weight)
	return Transform2D(angle, scale, 0.0, position)


static func _sample_rotation(rest: Dictionary, tracks: Dictionary, time: float, walk_tracks: Dictionary,
		walk_time: float, walk_weight: float) -> float:
	var angle := deg_to_rad(_channel(rest, tracks, "rotation", time))
	if walk_weight > 0.0:
		return lerp_angle(angle, deg_to_rad(_channel(rest, walk_tracks, "rotation", walk_time)), walk_weight)
	return angle


static func _channel(rest: Dictionary, tracks: Dictionary, id: String, time: float, fallback: float = 0.0) -> float:
	var keys: Array = tracks.get(id, [])
	return float(rest.get(id, fallback)) if keys.is_empty() else float(Keyframes.sample(keys, time))


static func _point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


# 槍の絵を穂先の位置と向きに合わせる。
static func _spear_art(config: Dictionary, spear: Dictionary) -> Transform2D:
	var heading: Vector2 = spear.heading
	return Transform2D(heading.angle(), spear.tip - heading * float(config.get("tip_offset", 0)))


static func _sample_spear(config: Dictionary, bones: Dictionary, time: float, locked_target: Variant) -> Dictionary:
	if config.is_empty() or not bones.has(config.get("bone")):
		return {}
	var bone: Transform2D = bones[config.bone]
	var origin := bone * _point(config.from)
	var target: Vector2 = locked_target if locked_target is Vector2 else _point(config.to)
	var heading := origin.direction_to(target)
	if heading.is_zero_approx():
		heading = bone.x.normalized()
		if heading.is_zero_approx():
			heading = Vector2.RIGHT
	var extension := clampf(float(Keyframes.sample(config.keys, time)), 0.0, 1.0)
	var rest_tip := origin + heading * float(config.get("tip_offset", 0))
	return {
		"origin": origin, "target": target, "tip": rest_tip.lerp(target, extension),
		"heading": heading, "extension": extension,
		"active": time >= float(config.hit_start) and time < float(config.hit_end),
	}
