# MMD の段3：PMX/PMD の読み込みと、Godot の骨・メッシュ・表情・材質づくり。試験のモデルは自作の箱人形（tools/mmd/make_test_models.py）。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/mmd_loader.gd
extends SceneTree

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const Model := preload("res://scripts/strategy/mmd/mmd_model.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const PMD := "res://tests/data/mmd/box_doll.pmd"
const OUT := "user://mmd"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var pmx := Reader.load_file(PMX)
	_check(not pmx.has("problem"), "PMX を読める %s" % pmx.get("problem", ""))
	_check(pmx.format == "pmx" and is_equal_approx(pmx.version, 2.0) and pmx.name == "箱人形" and pmx.name_en == "box doll", "PMX：形式・版・名前（%s／%s）" % [pmx.name, pmx.name_en])
	_check(pmx.positions.size() == 384 and pmx.indices.size() == 576, "PMX：頂点 384、面の番号 576")
	var mat_total := 0
	for m: Dictionary in pmx.materials:
		mat_total += int(m.index_count)
	_check(pmx.materials.size() == 4 and mat_total == 576 and pmx.materials[1].name == "顔" and pmx.materials[0].double_sided and pmx.materials[0].edge, "PMX：材質 4 つ（名前・面の数・両面・輪郭）")
	var kinds := {}
	for k in pmx.skin_kinds:
		kinds[k] = true
	_check(kinds.has(0) and kinds.has(1) and kinds.has(2) and kinds.has(3) and pmx.sdef.size() == 24, "PMX：重み BDEF1・BDEF2・BDEF4・SDEF（SDEF の頂点 %d）" % pmx.sdef.size())
	var bones: Array = pmx.bones
	_check(bones.size() == 24 and bones[5].name == "頭" and bones[5].parent == 4 and bones[5].position.is_equal_approx(Vector3(0, 16, 0)), "PMX：骨 24 本、頭の親は首")
	var ik: Dictionary = bones[18].get("ik", {})
	_check(bones[18].name == "左足ＩＫ" and ik.get("target") == 14 and ik.get("loop") == 40 and ik.get("links", []).size() == 2, "PMX：左足ＩＫ（目標は左足首、40 回、つなぎ 2 本）")
	_check(ik.links[0].bone == 13 and ik.links[0].limited and is_equal_approx(ik.links[0].upper.x, deg_to_rad(-0.5)), "PMX：ひざは前にだけ曲がる制限")
	_check(bones[21].get("append", {}).get("parent") == 20 and bones[21].append.rotate and is_equal_approx(bones[21].append.ratio, 1.0), "PMX：左目は両目の回転を付与（100%）")
	_check(bones[23].get("fixed_axis", Vector3.ZERO).is_equal_approx(Vector3(1, 0, 0)), "PMX：左腕捩は固定軸")
	var morph_kinds: Array = pmx.morphs.map(func(m: Dictionary) -> String: return m.kind)
	_check(morph_kinds == ["vertex", "uv", "bone", "material", "group"], "PMX：表情 5 種（%s）" % str(morph_kinds))
	_check(pmx.morphs[0].name == "あ" and pmx.morphs[0].offsets.size() == 12, "PMX：「あ」は口の下の頂点 12 個を動かす")
	_check(pmx.morphs[2].offsets[0].bone == 5 and pmx.morphs[3].offsets[0].operation == "multiply", "PMX：骨の表情と材質の表情の中身")
	_check(pmx.frames.size() == 3 and pmx.rigid_bodies.size() == 2 and pmx.joints.size() == 1 and pmx.rigid_bodies[0].shape == "sphere", "PMX：表示枠 3、剛体 2、ジョイント 1")

	var pmd := Reader.load_file(PMD)
	_check(not pmd.has("problem") and pmd.format == "pmd" and pmd.name == "箱人形" and pmd.comment == "試験用の自作モデル", "PMD を読める（Shift_JIS の名前：%s）" % pmd.get("name", pmd.get("problem", "")))
	_check(pmd.positions.size() == 384 and pmd.indices.size() == 576 and pmd.materials.size() == 4, "PMD：頂点・面・材質の数")
	_check(pmd.bones.size() == 23 and pmd.bones[18].name == "左足ＩＫ" and is_equal_approx(pmd.bones[18].ik.limit, 2.0), "PMD：IK の制限角は 4 倍して PMX にそろえる（%.2f）" % pmd.bones[18].get("ik", {}).get("limit", 0.0))
	_check(pmd.bones[18].ik.links[0].limited, "PMD：名前に「ひざ」が入る骨は前にだけ曲がる")
	var pmx_a: Array = pmx.morphs[0].offsets.map(func(o: Dictionary) -> int: return o.vertex)
	var pmd_a: Array = pmd.morphs[0].offsets.map(func(o: Dictionary) -> int: return o.vertex)
	_check(pmd.morphs.size() == 1 and pmd.morphs[0].name == "あ" and pmx_a == pmd_a, "PMD：表情は base を引いた番号にそろえる（PMX と同じ頂点）")
	_check(pmd.frames.size() == 2 and pmd.frames[1].name == "体" and pmd.toon_textures.size() == 10, "PMD：表示枠とトゥーンの名前")
	_check(Reader.decode_sjis("ｱｲｳ全角".to_utf8_buffer()) != "" and Reader.decode_sjis(PackedByteArray([0x82, 0xa0, 0xb1])) == "あｱ", "Shift_JIS：ひらがなと半角カナ")

	var junk := Reader.new()
	_check(junk.parse("hello world".to_utf8_buffer()).is_empty() and junk.problem != "", "壊れたファイル：理由を返す（%s）" % junk.problem)
	var cut := Reader.new()
	var bytes := FileAccess.get_file_as_bytes(PMX)
	_check(cut.parse(bytes.slice(0, bytes.size() / 2)).is_empty() and cut.problem != "", "途中で切れたファイル：理由を返す（%s）" % cut.problem)

	# Godot の物にする。
	var doll: Node3D = Model.from_file(PMX, Model.DEFAULT_SCALE, "standard")
	_check(doll != null and doll.skeleton.get_bone_count() == 24 and doll.skeleton.find_bone("左足ＩＫ") == 18, "骨を Skeleton3D に（日本語の名前のまま）")
	var head_global: Transform3D = doll.skeleton.get_bone_global_rest(5)
	_check(head_global.origin.is_equal_approx(Vector3(0, 16, 0) * Model.DEFAULT_SCALE), "骨の位置：頭は 16 単位 × 0.08 m（%s）" % head_global.origin)
	var eye: Transform3D = doll.skeleton.get_bone_global_rest(21)
	_check(eye.origin.z > 0.0, "左手系から右手系へ：MMD の正面（-Z）は Godot の +Z（左目の z %.3f）" % eye.origin.z)
	var mesh: ArrayMesh = doll.mesh_instance.mesh
	_check(mesh.get_surface_count() == 4 and mesh.get_blend_shape_count() == 1 and mesh.get_blend_shape_name(0) == "あ", "メッシュ：材質ごとに 4 面、表情「あ」")

	# 面の表裏：Godot の表は「見る側から時計回り」＝外積が法線と逆を向く。すべての三角形がそうなっているか。
	var wrong := 0
	var total := 0
	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, tris.size(), 3):
			var cross := (verts[tris[t + 1]] - verts[tris[t]]).cross(verts[tris[t + 2]] - verts[tris[t]])
			total += 1
			if cross.dot(norms[tris[t]]) >= 0.0:
				wrong += 1
	_check(total == 192 and wrong == 0, "面の表が外を向く（裏向きの三角 %d／%d）" % [wrong, total])
	# 画面に置いて、前から見る。両面描画を切って、表が前を向いているかも確かめる。
	var vp := SubViewport.new()
	vp.size = Vector2i(480, 640)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#20242c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.3
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 20, 0)
	sun.light_energy = 0.5
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.75, 2.6)
	cam.fov = 40
	vp.add_child(cam)
	cam.look_at(Vector3(0, 0.75, 0))
	vp.add_child(doll)
	for i in mesh.get_surface_count():
		(mesh.surface_get_material(i) as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK
	var front := await _shot(vp)
	front.save_png(OUT.path_join("box_doll_front.png"))
	var bg := Color("#20242c")
	var face_px := front.get_pixel(240, 110)
	var body_px := front.get_pixel(240, 250)
	_check(_differs(face_px, bg) and _differs(body_px, bg) and face_px.g > body_px.g, "前から見える（裏を消しても表が前を向く）：顔と体（%s／%s）" % [face_px, body_px])
	var mouth_before := _reddish(front)
	doll.set_morph("あ", 1.0)
	var opened := await _shot(vp)
	var mouth_after := _reddish(opened)
	_check(mouth_after > mouth_before * 2, "表情「あ」で口が開く（口の画素 %d → %d）" % [mouth_before, mouth_after])
	doll.set_morph("あ", 0.0)
	doll.set_morph("あうなずき", 1.0)
	_check(is_equal_approx(doll.mesh_instance.get_blend_shape_value(0), 1.0), "グループの表情は中の表情を動かす")
	doll.set_morph("あうなずき", 0.0)
	doll.set_morph("目の色", 1.0)
	var eye_mat: StandardMaterial3D = doll._materials[2]
	_check(eye_mat.albedo_color.g < 0.01 and eye_mat.albedo_color.r > 0.05, "材質の表情：目の色に (1,0,0) を掛ける（%s）" % eye_mat.albedo_color)
	doll.set_morph("目の色", 0.0)
	# 骨を動かすと、重みのついた所が一緒に動く（段4の前に、手で骨を回して確かめる）。
	var arm: int = doll.skeleton.find_bone("左腕")
	doll.skeleton.set_bone_pose_rotation(arm, Quaternion(Vector3(0, 0, 1), deg_to_rad(-70)))
	var bent := await _shot(vp)
	bent.save_png(OUT.path_join("box_doll_arm.png"))
	var lowered := Rect2i(300, 200, 120, 120)
	_check(_not_bg(bent, bg, lowered) > 300 and _not_bg(front, bg, lowered) < 20, "骨を回すと腕が下がる（重みが効く）（%d と %d）" % [_not_bg(bent, bg, lowered), _not_bg(front, bg, lowered)])
	print("MMD の読み込み　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _shot(vp: SubViewport) -> Image:
	for i in 4:
		await process_frame
	return vp.get_texture().get_image()


func _differs(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.2


func _reddish(image: Image) -> int:
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.r > c.g + 0.3:
				n += 1
	return n


func _not_bg(image: Image, bg: Color, rect: Rect2i) -> int:
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if _differs(image.get_pixel(x, y), bg):
				n += 1
	return n


func _find(image: Image, color: Color, tolerance: float) -> Vector2i:
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if absf(c.r - color.r) + absf(c.g - color.g) + absf(c.b - color.b) < tolerance:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _count(image: Image, color: Color, tolerance: float, rect := Rect2i(0, 0, 0, 0)) -> int:
	if rect.size == Vector2i.ZERO:
		rect = Rect2i(Vector2i.ZERO, image.get_size())
	var n := 0
	for y in range(rect.position.y, mini(rect.end.y, image.get_height())):
		for x in range(rect.position.x, mini(rect.end.x, image.get_width())):
			var c := image.get_pixel(x, y)
			if absf(c.r - color.r) + absf(c.g - color.g) + absf(c.b - color.b) < tolerance:
				n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
