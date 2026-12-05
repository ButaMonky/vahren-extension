# 読み込んだ MMD のモデル（mmd_reader.gd の辞書）から、Godot の 3D の物を作る。
#   Skeleton3D（骨）＋ MeshInstance3D（材質ごとの面、重み、表情＝ブレンドシェイプ）
# 座標の変換：MMD は左手系（正面が -Z）。Godot は右手系なので Z の向きを反転し、1 単位を scale メートルにする。
# 面の表裏：MMD の三角形は「外向きの法線と同じ向きに外積が向く」順で並ぶ。Z を反転すると外積の向きも逆になり、
# ちょうど Godot の表（見る側から時計回り）になるので、頂点の順番はそのままでよい。
# 骨の動き（付与・IK・固定軸・骨の表情）は MmdBoneSolver（mmd_bone_solver.gd）で計算して骨へ書く。
extends Node3D

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const Solver := preload("res://scripts/strategy/mmd/mmd_bone_solver.gd")
const Vpd := preload("res://scripts/strategy/mmd/mmd_vpd.gd")
# MMD の 1 単位はだいたい 8 cm（身長 20 単位前後のモデルが 1.6 m ほどになる）。
const DEFAULT_SCALE := 0.08

var model: Dictionary = {}
var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
var scale_factor := DEFAULT_SCALE
var solver: RefCounted
var _morph_weights := {}
var _materials := {}  # 材質の番号 → StandardMaterial3D（面の無い材質は入らない）
var _base_colors := {}


static func from_file(path: String, unit := DEFAULT_SCALE) -> Node3D:
	var data := Reader.load_file(path)
	if data.has("problem"):
		push_warning(data.problem)
		return null
	var node := new()
	node.build(data, unit)
	return node


static func to_godot(p: Vector3, unit: float) -> Vector3:
	return Vector3(p.x, p.y, -p.z) * unit


func build(data: Dictionary, unit := DEFAULT_SCALE) -> void:
	model = data
	scale_factor = unit
	name = String(data.get("name", "MMD")).validate_node_name()
	for child in get_children():
		child.queue_free()
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)
	_build_bones()
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	skeleton.add_child(mesh_instance)
	mesh_instance.mesh = _build_mesh()
	mesh_instance.skin = skeleton.create_skin_from_rest_transforms()
	mesh_instance.skeleton = mesh_instance.get_path_to(skeleton)
	solver = Solver.new(model)
	update_pose()


# 骨に移動と回転を付ける（MMD の座標と単位）。付けたら update_pose() で反映する。
func set_bone_pose(bone_name: String, move: Vector3, rotate: Quaternion) -> bool:
	return solver.set_bone_by_name(bone_name, move, rotate)


func clear_pose() -> void:
	solver.clear_pose()


# 付けた姿勢と表情から、MMD の手順で骨を計算して Skeleton3D へ書く。
func update_pose() -> void:
	solver.set_morph_weights(_morph_weights)
	solver.solve()
	solver.write_to(skeleton, scale_factor)


# VMD（動き）の frame（30 フレーム = 1 秒）の姿勢・表情・IK の入り切りを当てる。
func apply_vmd(vmd: RefCounted, frame: float) -> void:
	solver.clear_pose()
	for bone_name: String in vmd.bones:
		var value: Variant = vmd.sample_bone(bone_name, frame)
		if value != null:
			solver.set_bone_by_name(bone_name, value[0], value[1])
	for morph_name: String in vmd.morphs:
		_morph_weights[morph_name] = vmd.sample_morph(morph_name, frame)
	var ik: Dictionary = vmd.sample_ik(frame).ik
	solver.ik_enabled.clear()
	for ik_name: String in ik:
		var index: int = solver.find_bone(ik_name)
		if index >= 0:
			solver.ik_enabled[index] = ik[ik_name]
	_apply_morphs()
	update_pose()


# VPD（ポーズのファイル）を読んで当てる。見つからなかった骨・表情の名前を返す。
func apply_vpd(path: String) -> Dictionary:
	var pose := Vpd.load_file(path)
	if pose.has("problem"):
		return pose
	clear_pose()
	var missing := []
	for bone_name: String in pose.bones:
		var entry: Array = pose.bones[bone_name]
		if not set_bone_pose(bone_name, entry[0], entry[1]):
			missing.append(bone_name)
	for morph_name: String in pose.morphs:
		if model.morphs.any(func(m: Dictionary) -> bool: return m.name == morph_name):
			_morph_weights[morph_name] = float(pose.morphs[morph_name])
		else:
			missing.append(morph_name)
	_apply_morphs()
	update_pose()
	return {"missing": missing, "bones": pose.bones.size(), "morphs": pose.morphs.size()}


func _build_bones() -> void:
	var bones: Array = model.bones
	for b: Dictionary in bones:
		skeleton.add_bone(_unique_bone_name(String(b.name)))
	for i in bones.size():
		var b: Dictionary = bones[i]
		var parent := int(b.parent)
		# 親が自分より後ろにある骨もある（MMD では許される）。Skeleton3D は親の番号が小さい必要は無い。
		if parent >= 0 and parent < bones.size() and parent != i:
			skeleton.set_bone_parent(i, parent)
		var local: Vector3 = b.position - (bones[parent].position if parent >= 0 and parent < bones.size() else Vector3.ZERO)
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, to_godot(local, scale_factor)))
	skeleton.reset_bone_poses()


func _unique_bone_name(base: String) -> String:
	var label := base if base != "" else "bone"
	label = label.replace(":", "_").replace("/", "_")
	var candidate := label
	var n := 2
	while skeleton.find_bone(candidate) >= 0:
		candidate = "%s_%d" % [label, n]
		n += 1
	return candidate


func _build_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# 表情の形は「動かした後の位置」で渡し、重みで元の形との間を混ぜる（NORMALIZED）。
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var vertex_morphs: Array = model.morphs.filter(func(m: Dictionary) -> bool: return m.kind == "vertex")
	var shape_names := {}
	for m: Dictionary in vertex_morphs:
		var label := String(m.name)
		while shape_names.has(label):
			label += "_"
		shape_names[label] = true
		m["_shape"] = label
		mesh.add_blend_shape(label)
	var positions: PackedVector3Array = model.positions
	var normals: PackedVector3Array = model.normals
	var uvs: PackedVector2Array = model.uvs
	var skin_bones: PackedInt32Array = model.skin_bones
	var skin_weights: PackedFloat32Array = model.skin_weights
	var indices: PackedInt32Array = model.indices
	var base_dir := String(model.get("path", "")).get_base_dir()
	var start := 0
	for mi in model.materials.size():
		var mat: Dictionary = model.materials[mi]
		var count := int(mat.index_count)
		var remap := {}
		var sv := PackedVector3Array()
		var sn := PackedVector3Array()
		var su := PackedVector2Array()
		var sb := PackedInt32Array()
		var sw := PackedFloat32Array()
		var si := PackedInt32Array()
		var originals := PackedInt32Array()
		for k in range(start, mini(start + count, indices.size()), 3):
			for idx: int in [indices[k], indices[k + 1], indices[k + 2]]:
				if not remap.has(idx):
					remap[idx] = sv.size()
					originals.append(idx)
					sv.append(to_godot(positions[idx], scale_factor))
					sn.append(Vector3(normals[idx].x, normals[idx].y, -normals[idx].z))
					su.append(uvs[idx])
					var total := 0.0
					for j in 4:
						total += maxf(skin_weights[idx * 4 + j], 0.0) if skin_bones[idx * 4 + j] >= 0 else 0.0
					for j in 4:
						var bone := skin_bones[idx * 4 + j]
						var w := skin_weights[idx * 4 + j] if bone >= 0 else 0.0
						sb.append(maxi(bone, 0))
						sw.append(maxf(w, 0.0) / total if total > 0.0 else (1.0 if j == 0 else 0.0))
				si.append(remap[idx])
		start += count
		if si.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = sv
		arrays[Mesh.ARRAY_NORMAL] = sn
		arrays[Mesh.ARRAY_TEX_UV] = su
		arrays[Mesh.ARRAY_BONES] = sb
		arrays[Mesh.ARRAY_WEIGHTS] = sw
		arrays[Mesh.ARRAY_INDEX] = si
		# 表情（頂点）：この面に入っている頂点だけを動かした形。
		var blends := []
		for m: Dictionary in vertex_morphs:
			var moved := sv.duplicate()
			for o: Dictionary in m.offsets:
				var at: Variant = remap.get(int(o.vertex))
				if at != null:
					var d: Vector3 = o.offset
					moved[at] = sv[at] + Vector3(d.x, d.y, -d.z) * scale_factor
			var blend := []
			blend.resize(Mesh.ARRAY_MAX)
			blend[Mesh.ARRAY_VERTEX] = moved
			blend[Mesh.ARRAY_NORMAL] = sn
			blends.append(blend)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, blends)
		var surface := mesh.get_surface_count() - 1
		mesh.surface_set_name(surface, String(mat.name))
		var made := _make_material(mat, base_dir, mi)
		_materials[mi] = made
		_base_colors[mi] = made.albedo_color
		mesh.surface_set_material(surface, made)
	return mesh


# 材質（この段は基本の色・透明・両面・絵だけ。トゥーン・スフィア・輪郭は段6の MMD 用の描き方で）。
func _make_material(mat: Dictionary, base_dir: String, order: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var diffuse: Color = mat.diffuse
	var ambient: Color = mat.get("ambient", Color.BLACK)
	# MMD の色は「拡散色＋環境色」で明るさが決まる。近い見た目になるよう足して 1 で切る。
	m.albedo_color = Color(minf(diffuse.r + ambient.r * 0.5, 1.0), minf(diffuse.g + ambient.g * 0.5, 1.0), minf(diffuse.b + ambient.b * 0.5, 1.0), diffuse.a)
	m.roughness = clampf(1.0 - float(mat.get("specularity", 5.0)) / 100.0, 0.2, 1.0)
	m.metallic_specular = 0.2
	if diffuse.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	if bool(mat.get("double_sided", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tex := int(mat.get("texture", -1))
	if tex >= 0 and tex < model.textures.size():
		var image := _load_texture(base_dir, String(model.textures[tex]))
		if image != null:
			m.albedo_texture = ImageTexture.create_from_image(image)
			if _has_translucency(image):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		# MMD は材質を番号の順に、混ぜながら（奥行きも書きながら）描く。顔の影・頬の赤み・まつ毛などが
		# 順番どおりに重なるよう、透明な材質は奥行きを書き、描く順を材質の番号で決める。
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		m.render_priority = clampi(order - 128, -128, 127)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


static var _texture_cache := {}


# 絵を読む（同じ絵は 1 回だけ）。大文字小文字が違う名前（Windows で作られたモデル）も探す。
static func _load_texture(base_dir: String, relative: String) -> Image:
	var path := base_dir.path_join(relative)
	if _texture_cache.has(path):
		return _texture_cache[path]
	var image: Image = null
	if FileAccess.file_exists(path):
		image = Image.load_from_file(path)
	else:
		var dir := path.get_base_dir()
		var wanted := path.get_file().to_lower()
		for file in DirAccess.get_files_at(dir):
			if file.to_lower() == wanted:
				image = Image.load_from_file(dir.path_join(file))
				break
	if image != null and image.is_empty():
		image = null
	if image != null:
		image.generate_mipmaps()
	_texture_cache[path] = image
	return image


# 半透明（透明でも不透明でもない）の画素がある絵か。
static func _has_translucency(image: Image) -> bool:
	if not image.detect_alpha() == Image.ALPHA_BLEND:
		return image.detect_alpha() == Image.ALPHA_BIT
	return true


# 表情の重みを決める（頂点の表情・グループ・材質の表情）。骨・UV の表情は段4で。
func set_morph(morph_name: String, weight: float) -> void:
	_morph_weights[morph_name] = weight
	_apply_morphs()
	if solver != null and _touches_bones(morph_name):
		update_pose()


func _touches_bones(morph_name: String) -> bool:
	for m: Dictionary in model.morphs:
		if m.name == morph_name:
			return m.kind == "bone" or m.kind == "group"
	return false


func morph_names() -> PackedStringArray:
	var out := PackedStringArray()
	for m: Dictionary in model.morphs:
		out.append(m.name)
	return out


func _apply_morphs() -> void:
	var vertex := {}
	var material := {}
	for i in model.morphs.size():
		var m: Dictionary = model.morphs[i]
		var w := float(_morph_weights.get(m.name, 0.0))
		if w != 0.0:
			_collect(i, w, vertex, material, 0)
	for m: Dictionary in model.morphs:
		if m.kind == "vertex":
			var idx := mesh_instance.find_blend_shape_by_name(m._shape)
			if idx >= 0:
				mesh_instance.set_blend_shape_value(idx, float(vertex.get(m._shape, 0.0)))
	for i: int in _materials:
		var color: Color = _base_colors[i]
		for entry: Array in material.get(i, []):
			var o: Dictionary = entry[0]
			var w: float = entry[1]
			var d: Color = o.diffuse
			if o.operation == "multiply":
				color = Color(color.r * lerpf(1.0, d.r, w), color.g * lerpf(1.0, d.g, w), color.b * lerpf(1.0, d.b, w), color.a * lerpf(1.0, d.a, w))
			else:
				color = Color(color.r + d.r * w, color.g + d.g * w, color.b + d.b * w, color.a + d.a * w)
		_materials[i].albedo_color = color


# グループの表情は中の表情へ割合を掛けて広げる（深さ 8 まで。自分を含むと止める）。
func _collect(index: int, weight: float, vertex: Dictionary, material: Dictionary, depth: int) -> void:
	if depth > 8 or index < 0 or index >= model.morphs.size():
		return
	var m: Dictionary = model.morphs[index]
	match String(m.kind):
		"vertex":
			vertex[m._shape] = float(vertex.get(m._shape, 0.0)) + weight
		"group":
			for o: Dictionary in m.offsets:
				_collect(int(o.morph), weight * float(o.ratio), vertex, material, depth + 1)
		"material":
			for o: Dictionary in m.offsets:
				var targets: Array = _materials.keys() if int(o.material) < 0 else [int(o.material)]
				for t: int in targets:
					if not material.has(t):
						material[t] = []
					material[t].append([o, weight])
