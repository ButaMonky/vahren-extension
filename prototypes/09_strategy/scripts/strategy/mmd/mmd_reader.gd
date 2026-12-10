# MMD のモデル（PMX 2.0 / 2.1 と PMD）を読む。結果は同じ形の辞書（下の「モデルの形」）にそろえる。
# 座標は MMD のまま（左手系、Y が上、正面は -Z）。Godot に置くときの変換は mmd_model_builder.gd が行う。
# 原作や特定のモデルのデータ形式に合わせた作りではなく、MMD の公開されている形式（PMX / PMD）を読む。
#
# モデルの形：
#   format（"pmx"/"pmd"）・version・name・name_en・comment・comment_en
#   positions・normals（PackedVector3Array）・uvs（PackedVector2Array）・add_uvs（追加 UV の配列、各 PackedVector4Array）
#   skin_kinds（PackedByteArray：0 BDEF1・1 BDEF2・2 BDEF4・3 SDEF・4 QDEF）・skin_bones（PackedInt32Array、1頂点 4 つ）・
#   skin_weights（PackedFloat32Array、1頂点 4 つ）・sdef（頂点番号 → [C, R0, R1]）・edge_scale（PackedFloat32Array）
#   indices（PackedInt32Array）・textures（文字列の配列）・materials・bones・morphs・frames・rigid_bodies・joints
extends RefCounted

const SJIS_TABLE := "res://data/mmd/sjis_table.bin"

# 骨の印（PMX）
const BONE_TAIL_IS_BONE := 0x0001
const BONE_ROTATABLE := 0x0002
const BONE_MOVABLE := 0x0004
const BONE_VISIBLE := 0x0008
const BONE_OPERABLE := 0x0010
const BONE_IK := 0x0020
const BONE_APPEND_LOCAL := 0x0080
const BONE_APPEND_ROTATE := 0x0100
const BONE_APPEND_TRANSLATE := 0x0200
const BONE_FIXED_AXIS := 0x0400
const BONE_LOCAL_AXIS := 0x0800
const BONE_AFTER_PHYSICS := 0x1000
const BONE_EXTERNAL_PARENT := 0x2000

const MORPH_KINDS := ["group", "vertex", "bone", "uv", "uv1", "uv2", "uv3", "uv4", "material", "flip", "impulse"]

static var _sjis: PackedByteArray

var problem := ""
var _buf: StreamPeerBuffer
var _utf8 := false
var _sizes := {}


# ファイルを読む。失敗したら空の辞書を返し、problem に理由を入れる。
static func load_file(path: String) -> Dictionary:
	var reader := new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		reader.problem = "ファイルを開けません：%s" % path
		return {"problem": reader.problem}
	var model := reader.parse(bytes)
	if model.is_empty():
		return {"problem": reader.problem}
	model.path = path
	return model


func parse(bytes: PackedByteArray) -> Dictionary:
	_buf = StreamPeerBuffer.new()
	_buf.data_array = bytes
	_buf.big_endian = false
	var magic := bytes.slice(0, 4).get_string_from_ascii()
	if magic == "PMX ":
		return _guard(_read_pmx)
	if bytes.slice(0, 3).get_string_from_ascii() == "Pmd":
		return _guard(_read_pmd)
	problem = "PMX でも PMD でもないファイルです。"
	return {}


# 途中でデータが足りなくなったら（壊れたファイル）、空の辞書を返す。
func _guard(reader: Callable) -> Dictionary:
	var model: Dictionary = reader.call()
	if problem.is_empty() and _buf.get_available_bytes() < 0:
		problem = "ファイルが途中で切れています。"
	if problem.is_empty() and _buf.get_position() > _buf.get_size():
		problem = "ファイルが途中で切れています。"
	return {} if not problem.is_empty() else model


# ---------------- PMX ----------------
func _read_pmx() -> Dictionary:
	_buf.seek(4)
	var version := _buf.get_float()
	var count := _buf.get_u8()
	if count < 8:
		problem = "PMX の設定の数が足りません（%d）。" % count
		return {}
	var g := []
	for i in count:
		g.append(_buf.get_u8())
	_utf8 = g[0] == 1
	_sizes = {"add_uv": g[1], "vertex": g[2], "texture": g[3], "material": g[4], "bone": g[5], "morph": g[6], "rigid": g[7]}
	var model := {"format": "pmx", "version": version, "name": _text(), "name_en": _text(), "comment": _text(), "comment_en": _text()}
	if not _read_pmx_vertices(model):
		return {}
	var index_count := _count("面", int(_sizes.vertex))
	var indices := PackedInt32Array()
	indices.resize(index_count)
	for i in index_count:
		indices[i] = _vertex_index()
	model.indices = indices
	var textures := []
	for i in _count("テクスチャ", 4):
		textures.append(_text().replace("\\", "/"))
	model.textures = textures
	model.materials = _read_pmx_materials()
	model.bones = _read_pmx_bones()
	model.morphs = _read_pmx_morphs()
	model.frames = _read_pmx_frames()
	model.rigid_bodies = _read_pmx_rigid_bodies()
	model.joints = _read_pmx_joints()
	# PMX 2.1 のソフトボディは読み飛ばす（物理の段で扱う）。
	return model


func _read_pmx_vertices(model: Dictionary) -> bool:
	var n := _count("頂点", 36)
	if not problem.is_empty():
		return false
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var kinds := PackedByteArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var edges := PackedFloat32Array()
	positions.resize(n)
	normals.resize(n)
	uvs.resize(n)
	kinds.resize(n)
	bones.resize(n * 4)
	weights.resize(n * 4)
	edges.resize(n)
	var add_uvs := []
	for k in int(_sizes.add_uv):
		var arr := PackedVector4Array()
		arr.resize(n)
		add_uvs.append(arr)
	var sdef := {}
	for i in n:
		positions[i] = _vec3()
		normals[i] = _vec3()
		uvs[i] = Vector2(_buf.get_float(), _buf.get_float())
		for k in add_uvs.size():
			add_uvs[k][i] = Vector4(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())
		var kind := _buf.get_u8()
		kinds[i] = kind
		var o := i * 4
		match kind:
			0:  # BDEF1：1 本の骨に全部
				bones[o] = _bone_index()
				weights[o] = 1.0
				bones[o + 1] = -1
				bones[o + 2] = -1
				bones[o + 3] = -1
			1, 3:  # BDEF2 / SDEF：2 本の骨に w と 1-w
				bones[o] = _bone_index()
				bones[o + 1] = _bone_index()
				var w := _buf.get_float()
				weights[o] = w
				weights[o + 1] = 1.0 - w
				bones[o + 2] = -1
				bones[o + 3] = -1
				if kind == 3:
					sdef[i] = [_vec3(), _vec3(), _vec3()]
			2, 4:  # BDEF4 / QDEF：4 本
				for k in 4:
					bones[o + k] = _bone_index()
				for k in 4:
					weights[o + k] = _buf.get_float()
			_:
				problem = "頂点 %d の重みの種類（%d）が分かりません。" % [i, kind]
				return false
		edges[i] = _buf.get_float()
	model.positions = positions
	model.normals = normals
	model.uvs = uvs
	model.add_uvs = add_uvs
	model.skin_kinds = kinds
	model.skin_bones = bones
	model.skin_weights = weights
	model.sdef = sdef
	model.edge_scale = edges
	return true


func _read_pmx_materials() -> Array:
	var list := []
	for i in _count("材質", 80):
		var m := {"name": _text(), "name_en": _text()}
		m.diffuse = Color(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())
		m.specular = Color(_buf.get_float(), _buf.get_float(), _buf.get_float())
		m.specularity = _buf.get_float()
		m.ambient = Color(_buf.get_float(), _buf.get_float(), _buf.get_float())
		var flags := _buf.get_u8()
		m.flags = flags
		m.double_sided = flags & 0x01 != 0
		m.ground_shadow = flags & 0x02 != 0
		m.self_shadow_map = flags & 0x04 != 0
		m.self_shadow = flags & 0x08 != 0
		m.edge = flags & 0x10 != 0
		m.edge_color = Color(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())
		m.edge_size = _buf.get_float()
		m.texture = _index(_sizes.texture)
		m.sphere = _index(_sizes.texture)
		m.sphere_mode = _buf.get_u8()  # 0 なし・1 乗算・2 加算・3 サブテクスチャ
		m.toon_shared = _buf.get_u8() == 1
		m.toon = _buf.get_u8() if m.toon_shared else _index(_sizes.texture)
		m.memo = _text()
		m.index_count = _buf.get_32()
		list.append(m)
	return list


func _read_pmx_bones() -> Array:
	var list := []
	for i in _count("骨", 24):
		var b := {"name": _text(), "name_en": _text(), "position": _vec3(), "parent": _bone_index(), "layer": _buf.get_32()}
		var flags := _buf.get_u16()
		b.flags = flags
		if flags & BONE_TAIL_IS_BONE:
			b.tail_bone = _bone_index()
		else:
			b.tail_offset = _vec3()
		b.rotatable = flags & BONE_ROTATABLE != 0
		b.movable = flags & BONE_MOVABLE != 0
		b.visible = flags & BONE_VISIBLE != 0
		b.operable = flags & BONE_OPERABLE != 0
		b.after_physics = flags & BONE_AFTER_PHYSICS != 0
		if flags & (BONE_APPEND_ROTATE | BONE_APPEND_TRANSLATE):
			b.append = {"parent": _bone_index(), "ratio": _buf.get_float(), "rotate": flags & BONE_APPEND_ROTATE != 0,
				"translate": flags & BONE_APPEND_TRANSLATE != 0, "local": flags & BONE_APPEND_LOCAL != 0}
		if flags & BONE_FIXED_AXIS:
			b.fixed_axis = _vec3()
		if flags & BONE_LOCAL_AXIS:
			b.local_axis = {"x": _vec3(), "z": _vec3()}
		if flags & BONE_EXTERNAL_PARENT:
			b.external_key = _buf.get_32()
		if flags & BONE_IK:
			var ik := {"target": _bone_index(), "loop": _buf.get_32(), "limit": _buf.get_float(), "links": []}
			for k in _buf.get_32():
				var link := {"bone": _bone_index(), "limited": _buf.get_u8() == 1}
				if link.limited:
					link.lower = _vec3()
					link.upper = _vec3()
				ik.links.append(link)
			b.ik = ik
		list.append(b)
	return list


func _read_pmx_morphs() -> Array:
	var list := []
	for i in _count("表情", 14):
		var m := {"name": _text(), "name_en": _text(), "panel": _buf.get_u8()}
		var kind := _buf.get_u8()
		m.kind = MORPH_KINDS[kind] if kind < MORPH_KINDS.size() else "unknown"
		var offsets := []
		for k in _buf.get_32():
			match kind:
				0, 9:  # グループ・フリップ：表情の番号と割合
					offsets.append({"morph": _index(_sizes.morph), "ratio": _buf.get_float()})
				1:
					offsets.append({"vertex": _vertex_index(), "offset": _vec3()})
				2:
					offsets.append({"bone": _bone_index(), "move": _vec3(), "rotate": Quaternion(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())})
				3, 4, 5, 6, 7:
					offsets.append({"vertex": _vertex_index(), "offset": Vector4(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())})
				8:
					var mo := {"material": _index(_sizes.material), "operation": "add" if _buf.get_u8() == 1 else "multiply"}
					mo.diffuse = _color4()
					mo.specular = _color3()
					mo.specularity = _buf.get_float()
					mo.ambient = _color3()
					mo.edge_color = _color4()
					mo.edge_size = _buf.get_float()
					mo.texture_tint = _color4()
					mo.sphere_tint = _color4()
					mo.toon_tint = _color4()
					offsets.append(mo)
				10:  # インパルス（物理の段で使う）
					offsets.append({"rigid": _index(_sizes.rigid), "local": _buf.get_u8() == 1, "velocity": _vec3(), "torque": _vec3()})
				_:
					problem = "表情「%s」の種類（%d）が分かりません。" % [m.name, kind]
					return list
		m.offsets = offsets
		list.append(m)
	return list


func _read_pmx_frames() -> Array:
	var list := []
	for i in _count("表示枠", 13):
		var f := {"name": _text(), "name_en": _text(), "special": _buf.get_u8() == 1, "items": []}
		for k in _buf.get_32():
			var is_morph := _buf.get_u8() == 1
			f.items.append({"morph": _index(_sizes.morph)} if is_morph else {"bone": _bone_index()})
		list.append(f)
	return list


func _read_pmx_rigid_bodies() -> Array:
	var list := []
	for i in _count("剛体", 66):
		var r := {"name": _text(), "name_en": _text(), "bone": _bone_index(), "group": _buf.get_u8(), "no_collision": _buf.get_u16()}
		r.shape = ["sphere", "box", "capsule"][mini(_buf.get_u8(), 2)]
		r.size = _vec3()
		r.position = _vec3()
		r.rotation = _vec3()
		r.mass = _buf.get_float()
		r.linear_damping = _buf.get_float()
		r.angular_damping = _buf.get_float()
		r.restitution = _buf.get_float()
		r.friction = _buf.get_float()
		r.mode = ["follow_bone", "physics", "physics_with_bone"][mini(_buf.get_u8(), 2)]
		list.append(r)
	return list


func _read_pmx_joints() -> Array:
	var list := []
	for i in _count("ジョイント", 100):
		var j := {"name": _text(), "name_en": _text(), "type": _buf.get_u8(), "a": _index(_sizes.rigid), "b": _index(_sizes.rigid)}
		j.position = _vec3()
		j.rotation = _vec3()
		j.move_lower = _vec3()
		j.move_upper = _vec3()
		j.rotate_lower = _vec3()
		j.rotate_upper = _vec3()
		j.spring_move = _vec3()
		j.spring_rotate = _vec3()
		list.append(j)
	return list


# ---------------- PMD ----------------
func _read_pmd() -> Dictionary:
	_buf.seek(3)
	var model := {"format": "pmd", "version": _buf.get_float(), "name": _sjis_text(20), "comment": _sjis_text(256), "name_en": "", "comment_en": ""}
	var n := _buf.get_u32()
	if n > 10000000:
		problem = "頂点の数がおかしいです（%d）。" % n
		return {}
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var kinds := PackedByteArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var edges := PackedFloat32Array()
	positions.resize(n)
	normals.resize(n)
	uvs.resize(n)
	kinds.resize(n)
	bones.resize(n * 4)
	weights.resize(n * 4)
	edges.resize(n)
	for i in n:
		positions[i] = _vec3()
		normals[i] = _vec3()
		uvs[i] = Vector2(_buf.get_float(), _buf.get_float())
		var b0 := _buf.get_u16()
		var b1 := _buf.get_u16()
		var w := _buf.get_u8() / 100.0
		var o := i * 4
		kinds[i] = 1
		bones[o] = b0
		bones[o + 1] = b1
		weights[o] = w
		weights[o + 1] = 1.0 - w
		bones[o + 2] = -1
		bones[o + 3] = -1
		edges[i] = 0.0 if _buf.get_u8() == 1 else 1.0  # PMD は「輪郭なし」の印
	model.positions = positions
	model.normals = normals
	model.uvs = uvs
	model.add_uvs = []
	model.skin_kinds = kinds
	model.skin_bones = bones
	model.skin_weights = weights
	model.sdef = {}
	model.edge_scale = edges
	var index_count := _buf.get_u32()
	var indices := PackedInt32Array()
	indices.resize(index_count)
	for i in index_count:
		indices[i] = _buf.get_u16()
	model.indices = indices
	var textures := []
	var materials := []
	for i in _buf.get_u32():
		var m := {"name": "材質%d" % (i + 1), "name_en": "", "memo": ""}
		var rgb := _vec3()
		m.diffuse = Color(rgb.x, rgb.y, rgb.z, _buf.get_float())
		m.specularity = _buf.get_float()
		m.specular = _color3()
		m.ambient = _color3()
		var toon := _buf.get_u8()
		var edge := _buf.get_u8()
		m.index_count = _buf.get_u32()
		var file := _sjis_text(20)
		m.toon_shared = true
		m.toon = toon if toon != 255 else -1
		m.edge = edge == 1
		m.edge_color = Color(0, 0, 0, 1)
		m.edge_size = 1.0
		m.double_sided = m.diffuse.a < 1.0
		m.flags = 0
		# 「絵.bmp*スフィア.sph」の形。.sph は乗算、.spa は加算のスフィア。
		m.texture = -1
		m.sphere = -1
		m.sphere_mode = 0
		for part: String in file.split("*", false):
			var lower := part.to_lower()
			textures.append(part.replace("\\", "/"))
			if lower.ends_with(".sph") or lower.ends_with(".spa"):
				m.sphere = textures.size() - 1
				m.sphere_mode = 2 if lower.ends_with(".spa") else 1
			else:
				m.texture = textures.size() - 1
		materials.append(m)
	model.textures = textures
	model.materials = materials
	var bone_list := []
	var bone_count := _buf.get_u16()
	for i in bone_count:
		var b := {"name": _sjis_text(20), "name_en": "", "layer": 0, "flags": 0}
		var parent := _buf.get_u16()
		var tail := _buf.get_u16()
		var kind := _buf.get_u8()
		var ik_parent := _buf.get_u16()
		b.position = _vec3()
		b.parent = -1 if parent == 0xFFFF else parent
		if tail != 0 and tail != 0xFFFF and kind != 9:
			b.tail_bone = tail
		else:
			b.tail_offset = Vector3.ZERO
		b.pmd_type = kind
		b.rotatable = kind != 7 and kind != 6
		b.movable = kind == 1 or kind == 2
		b.visible = kind != 7 and kind != 4 and kind != 6
		b.operable = kind in [0, 1, 2, 8, 9]
		b.after_physics = false
		if kind == 5 and ik_parent != 0xFFFF:
			# 回転影響下：ik_parent の骨の回転をそのまま受ける。
			b.append = {"parent": ik_parent, "ratio": 1.0, "rotate": true, "translate": false, "local": false}
		elif kind == 9 and ik_parent != 0xFFFF:
			# 回転連動：tail の値が割合（%）。
			b.append = {"parent": ik_parent, "ratio": tail / 100.0, "rotate": true, "translate": false, "local": false}
		bone_list.append(b)
	for b: Dictionary in bone_list:
		if b.pmd_type == 8 and b.has("tail_bone"):
			# 捩り：先端の骨への向きを固定の軸にする。
			b.fixed_axis = (bone_list[b.tail_bone].position - b.position).normalized()
	for i in _buf.get_u16():
		var ik_bone := _buf.get_u16()
		var target := _buf.get_u16()
		var chain := _buf.get_u8()
		var loop := _buf.get_u16()
		var limit := _buf.get_float()
		var links := []
		for k in chain:
			var link_bone := _buf.get_u16()
			var link := {"bone": link_bone, "limited": false}
			# PMD には角度の制限が無い。名前に「ひざ」が入る骨は前にだけ曲がる（MMD と同じ扱い）。
			if link_bone < bone_list.size() and String(bone_list[link_bone].name).contains("ひざ"):
				link.limited = true
				link.lower = Vector3(deg_to_rad(-180.0), 0, 0)
				link.upper = Vector3(deg_to_rad(-0.5), 0, 0)
			links.append(link)
		if ik_bone < bone_list.size():
			# PMD の制限角は「1 回あたりの角度÷4」で書かれている（PMX にそろえて 4 倍する）。
			bone_list[ik_bone].ik = {"target": target, "loop": loop, "limit": limit * 4.0, "links": links}
	model.bones = bone_list
	var morphs := []
	var base_indices := PackedInt32Array()
	var morph_count := _buf.get_u16()
	for i in morph_count:
		var name := _sjis_text(20)
		var count := _buf.get_u32()
		var panel := _buf.get_u8()
		if i == 0 and panel == 0:
			# base：表情で動く頂点の番号の一覧（ほかの表情はこの一覧の何番目かで指す）。
			base_indices.resize(count)
			for k in count:
				base_indices[k] = _buf.get_u32()
				_vec3()
			continue
		var offsets := []
		for k in count:
			var local := _buf.get_u32()
			var offset := _vec3()
			if local < base_indices.size():
				offsets.append({"vertex": base_indices[local], "offset": offset})
		morphs.append({"name": name, "name_en": "", "panel": panel, "kind": "vertex", "offsets": offsets})
	model.morphs = morphs
	var frames := [{"name": "表情", "name_en": "Exp", "special": true, "items": []}]
	for i in _buf.get_u8():
		var mi := _buf.get_u16() - 1  # base を除いた番号にそろえる
		if mi >= 0:
			frames[0].items.append({"morph": mi})
	var frame_names := []
	for i in _buf.get_u8():
		frame_names.append(_sjis_text(50).strip_edges())
		frames.append({"name": frame_names.back(), "name_en": "", "special": false, "items": []})
	for i in _buf.get_u32():
		var bone := _buf.get_u16()
		var frame := _buf.get_u8()
		if frame < frames.size():
			frames[frame].items.append({"bone": bone})
	model.frames = frames
	model.rigid_bodies = []
	model.joints = []
	if _buf.get_available_bytes() <= 0:
		return model
	# ここから先は拡張（英名・トゥーン・剛体・ジョイント）。無いファイルもある。
	if _buf.get_u8() == 1:
		model.name_en = _sjis_text(20)
		model.comment_en = _sjis_text(256)
		for b: Dictionary in bone_list:
			b.name_en = _sjis_text(20)
		for m: Dictionary in morphs:
			m.name_en = _sjis_text(20)
		for k in frame_names.size():
			frames[k + 1].name_en = _sjis_text(50)
	if _buf.get_available_bytes() >= 1000:
		var toons := []
		for i in 10:
			toons.append(_sjis_text(100))
		model.toon_textures = toons
	if _buf.get_available_bytes() >= 4:
		for i in _buf.get_u32():
			var r := {"name": _sjis_text(20), "name_en": ""}
			var bone := _buf.get_u16()
			r.bone = -1 if bone == 0xFFFF else bone
			r.group = _buf.get_u8()
			r.no_collision = _buf.get_u16()
			r.shape = ["sphere", "box", "capsule"][mini(_buf.get_u8(), 2)]
			r.size = _vec3()
			# PMD の剛体の位置は骨からの相対。PMX にそろえて絶対の位置にする。
			r.position = _vec3() + (bone_list[r.bone].position if r.bone >= 0 and r.bone < bone_list.size() else Vector3.ZERO)
			r.rotation = _vec3()
			r.mass = _buf.get_float()
			r.linear_damping = _buf.get_float()
			r.angular_damping = _buf.get_float()
			r.restitution = _buf.get_float()
			r.friction = _buf.get_float()
			r.mode = ["follow_bone", "physics", "physics_with_bone"][mini(_buf.get_u8(), 2)]
			model.rigid_bodies.append(r)
	if _buf.get_available_bytes() >= 4:
		for i in _buf.get_u32():
			var j := {"name": _sjis_text(20), "name_en": "", "type": 0, "a": _buf.get_u32(), "b": _buf.get_u32()}
			j.position = _vec3()
			j.rotation = _vec3()
			j.move_lower = _vec3()
			j.move_upper = _vec3()
			j.rotate_lower = _vec3()
			j.rotate_upper = _vec3()
			j.spring_move = _vec3()
			j.spring_rotate = _vec3()
			model.joints.append(j)
	return model


# ---------------- 小さな読み方 ----------------
# 数 count の物を読む前に、1 つあたり最低 each バイトとして、残りが足りるか確かめる（切れたファイルを見つける）。
func _need(count: int, each: int, label: String) -> bool:
	if count < 0 or count * each > _buf.get_available_bytes():
		if problem.is_empty():
			problem = "ファイルが途中で切れています（%s の所）。" % label
		return false
	return true


func _count(label: String, each: int) -> int:
	if _buf.get_available_bytes() < 4:
		if problem.is_empty():
			problem = "ファイルが途中で切れています（%s の数の所）。" % label
		return 0
	var n := _buf.get_32()
	return n if _need(n, each, label) else 0
func _vec3() -> Vector3:
	return Vector3(_buf.get_float(), _buf.get_float(), _buf.get_float())


func _color3() -> Color:
	return Color(_buf.get_float(), _buf.get_float(), _buf.get_float())


func _color4() -> Color:
	return Color(_buf.get_float(), _buf.get_float(), _buf.get_float(), _buf.get_float())


func _text() -> String:
	var length := _buf.get_32()
	if length <= 0:
		return ""
	if length > _buf.get_available_bytes():
		problem = "文字の長さがおかしいです（%d）。" % length
		_buf.seek(_buf.get_size())
		return ""
	var raw: PackedByteArray = _buf.get_data(length)[1]
	return raw.get_string_from_utf8() if _utf8 else raw.get_string_from_utf16()


# 番号（大きさ 1・2・4）。符号つきで、-1 は「なし」。
func _index(size: int) -> int:
	match size:
		1:
			return _buf.get_8()
		2:
			return _buf.get_16()
	return _buf.get_32()


func _bone_index() -> int:
	return _index(_sizes.get("bone", 4))


# 頂点の番号だけは、大きさ 1・2 のとき符号なし。
func _vertex_index() -> int:
	match int(_sizes.vertex):
		1:
			return _buf.get_u8()
		2:
			return _buf.get_u16()
	return _buf.get_32()


# Shift_JIS の固定長の文字（0 で終わる）。
func _sjis_text(length: int) -> String:
	var raw: PackedByteArray = _buf.get_data(length)[1]
	var end := raw.find(0)
	if end >= 0:
		raw = raw.slice(0, end)
	return decode_sjis(raw)


static func decode_sjis(raw: PackedByteArray) -> String:
	if _sjis.is_empty():
		_sjis = FileAccess.get_file_as_bytes(SJIS_TABLE)
	var out := ""
	var i := 0
	while i < raw.size():
		var c := raw[i]
		if c < 0x80:
			out += char(c)
			i += 1
		elif c >= 0xA1 and c <= 0xDF:
			out += char(0xFF61 + c - 0xA1)  # 半角カナ
			i += 1
		elif i + 1 < raw.size() and ((c >= 0x81 and c <= 0x9F) or (c >= 0xE0 and c <= 0xFC)):
			var lead := c - 0x81 if c <= 0x9F else c - 0xE0 + 31
			var at := (lead * 256 + raw[i + 1]) * 2
			var code := _sjis[at] | (_sjis[at + 1] << 8) if at + 1 < _sjis.size() else 0
			out += char(code) if code != 0 else "?"
			i += 2
		else:
			out += "?"
			i += 1
	return out
