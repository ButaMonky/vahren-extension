# MMD の段4：骨を動かす（変形の順番・付与・固定軸・IK・骨の表情）と VPD。試験のモデルは自作の箱人形。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/mmd_bone_solver.gd
extends SceneTree

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const Solver := preload("res://scripts/strategy/mmd/mmd_bone_solver.gd")
const Vpd := preload("res://scripts/strategy/mmd/mmd_vpd.gd")
const Model := preload("res://scripts/strategy/mmd/mmd_model.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const VPD := "res://tests/data/mmd/box_doll_pose.vpd"
const OUT := "user://mmd"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# MMD_NATIVE=0 で GDScript 版、それ以外は C++ 版（あれば）で試す。
	Solver.use_native = OS.get_environment("MMD_NATIVE") != "0"
	var data := Reader.load_file(PMX)
	var s := Solver.new(data)
	print("骨の計算：", "C++ 版" if s.native != null else "GDScript 版")
	s.solve()
	_check(_pos(s, "左手首").is_equal_approx(Vector3(8, 14.5, 0)) and _pos(s, "頭").is_equal_approx(Vector3(0, 16, 0)), "姿勢なし：骨は元の位置")
	_check(s.order[0] == 0 and s.order[s.order.size() - 2] == 18 and s.order[s.order.size() - 1] == 19, "計算の順：変形階層 → 番号（階層 1 の IK の骨は最後）")

	# 回転：左腕を Z 軸の回りに -60 度 → 手首は肩を中心に回る。
	var q := Quaternion(Vector3(0, 0, 1), deg_to_rad(-60))
	s.set_bone_by_name("左腕", Vector3.ZERO, q)
	s.solve()
	var expected := Vector3(2, 14.5, 0) + Basis(q) * Vector3(6, 0, 0)
	_check(_pos(s, "左手首").is_equal_approx(expected), "回転：手首は肩の回りに回る（%s）" % _pos(s, "左手首"))
	s.clear_pose()

	# 付与：両目を回すと、左目・右目が同じだけ回る（割合 100%）。
	var look := Quaternion(Vector3(0, 1, 0), deg_to_rad(25))
	s.set_bone_by_name("両目", Vector3.ZERO, look)
	s.solve()
	_check(_rot(s, "左目").is_equal_approx(look) and _rot(s, "右目").is_equal_approx(look), "付与：両目の回転を左目・右目が受け取る")
	data.bones[22].append.ratio = 0.5
	s.reload_model()
	s.solve()
	_check(_angle(_rot(s, "右目")) > deg_to_rad(12.4) and _angle(_rot(s, "右目")) < deg_to_rad(12.6), "付与の割合 50%%：半分だけ回る（%.1f 度）" % rad_to_deg(_angle(_rot(s, "右目"))))
	data.bones[22].append.ratio = -1.0
	s.reload_model()
	s.solve()
	_check(_rot(s, "右目").is_equal_approx(look.inverse()), "付与の割合 -100%：逆に回る")
	data.bones[22].append.ratio = 1.0
	data.bones[22].append.translate = true
	s.reload_model()
	s.set_bone_by_name("両目", Vector3(0.3, 0, 0), look)
	s.solve()
	_check((_local(s, "右目").origin - (data.bones[22].position - data.bones[5].position)).is_equal_approx(Vector3(0.3, 0, 0)), "付与（移動）：両目の移動を右目が受け取る")
	data.bones[22].append.translate = false
	s.reload_model()
	s.clear_pose()

	# 固定軸：左腕捩は X 軸の回りにしか回らない。
	s.set_bone_by_name("左腕捩", Vector3.ZERO, Quaternion(Vector3(1, 1, 0).normalized(), deg_to_rad(40)))
	s.solve()
	var twist := _rot(s, "左腕捩")
	_check(absf(twist.y) < 1e-5 and absf(twist.z) < 1e-5 and absf(twist.x) > 0.1, "固定軸：X 軸の回りだけ残る（%s）" % twist)
	s.clear_pose()

	# IK：左足ＩＫを上げて前（MMD は -Z が前）へ出すと、足首が届き、ひざが前に曲がる。
	s.set_bone_by_name("左足ＩＫ", Vector3(0, 3, -2), Quaternion.IDENTITY)
	s.solve()
	var ankle := _pos(s, "左足首")
	var goal := _pos(s, "左足ＩＫ")
	_check(ankle.distance_to(goal) < 0.05, "IK：足首が IK の位置に届く（離れ %.3f）" % ankle.distance_to(goal))
	var knee := _pos(s, "左ひざ")
	_check(knee.z < -0.5, "IK：ひざは前に曲がる（ひざの z %.2f、前は -Z）" % knee.z)
	_check(absf(knee.x - 1.0) < 0.05, "IK：ひざは横に曲がらない（x %.3f）" % knee.x)
	var thigh := _pos(s, "左足").distance_to(knee)
	_check(absf(thigh - 5.0) < 1e-3, "IK：骨の長さは変わらない（太もも %.3f）" % thigh)
	var right_ankle := _pos(s, "右足首")
	_check(right_ankle.is_equal_approx(Vector3(-1, 1, 0)), "IK：動かしていない右足はそのまま")
	# 届かない所：足が伸びきって、その向きを指す（壊れない）。
	s.set_bone_by_name("左足ＩＫ", Vector3(0, -20, 0), Quaternion.IDENTITY)
	s.solve()
	var far_ankle := _pos(s, "左足首")
	_check(far_ankle.is_finite() and absf(_pos(s, "左足").distance_to(far_ankle) - 9.0) < 0.01, "IK：届かない所でも壊れず、足は伸びきる")
	# IK を切る。
	s.set_bone_by_name("左足ＩＫ", Vector3(0, 3, -2), Quaternion.IDENTITY)
	s.ik_enabled[18] = false
	s.solve()
	_check(_pos(s, "左足首").is_equal_approx(Vector3(1, 1, 0)), "IK を切ると足首は動かない")
	s.ik_enabled.erase(18)
	# 変形階層：階層 1 の骨は IK の後に計算されるので、IK で曲がったひざの回転を付与で受け取れる（足D の仕組み）。
	data.bones[22].append.parent = 13
	data.bones[22].layer = 1
	var s2 := Solver.new(data)
	s2.set_bone_by_name("左足ＩＫ", Vector3(0, 3, -2), Quaternion.IDENTITY)
	s2.solve()
	_check(_rot(s2, "右目").is_equal_approx(_rot(s2, "左ひざ")) and _angle(_rot(s2, "左ひざ")) > 0.2, "変形階層：IK の後の骨は、IK の回転を付与で受け取る")
	data.bones[22].append.parent = 20
	data.bones[22].layer = 0
	s.clear_pose()

	# 骨の表情：「うなずき」は頭を X 軸の回りに 20 度。グループ「あうなずき」は半分（割合 0.5）。
	s.set_morph_weights({"うなずき": 1.0})
	s.solve()
	_check(absf(rad_to_deg(_angle(_rot(s, "頭"))) - 20.0) < 0.01, "骨の表情：頭が 20 度回る")
	s.set_morph_weights({"あうなずき": 1.0})
	s.solve()
	_check(absf(rad_to_deg(_angle(_rot(s, "頭"))) - 10.0) < 0.01, "グループの中の骨の表情：割合 0.5 で 10 度")
	s.set_morph_weights({})
	s.solve()
	var first := _pos(s, "左ひざ")
	s.solve()
	_check(_pos(s, "左ひざ") == first, "同じ入力なら同じ姿勢")

	# VPD。
	var pose := Vpd.load_file(VPD)
	_check(not pose.has("problem") and pose.model == "箱人形" and pose.bones.size() == 3 and is_equal_approx(pose.morphs.get("あ", 0.0), 0.5), "VPD を読める（Shift_JIS、骨 3、表情 1）")
	_check((pose.bones["センター"][0] as Vector3).is_equal_approx(Vector3(0, -1, 0)), "VPD：センターの移動")
	_check(Vpd.parse("hello".to_utf8_buffer()).has("problem"), "VPD でないファイルは弾く")

	# Godot の骨へ：VPD を当てて、Skeleton3D の姿勢が MMD の計算と合う（Z を反転、0.08 倍）。
	var doll: Node3D = Model.from_file(PMX)
	root.add_child(doll)
	var applied: Dictionary = doll.apply_vpd(VPD)
	_check(applied.get("missing", ["?"]).is_empty(), "VPD を人形に当てる（見つからない名前なし）")
	var wrist_mmd: Vector3 = doll.solver.global_xf[8].origin
	var wrist_godot: Vector3 = doll.skeleton.get_bone_global_pose(8).origin
	_check(wrist_godot.is_equal_approx(Vector3(wrist_mmd.x, wrist_mmd.y, -wrist_mmd.z) * Model.DEFAULT_SCALE), "Godot の骨の位置が MMD の計算と合う（%s）" % wrist_godot)
	var knee_godot: Vector3 = doll.skeleton.get_bone_global_pose(13).origin
	_check(knee_godot.z > 0.02, "Godot ではひざは +Z（前）へ出る")
	_check(is_equal_approx(doll.mesh_instance.get_blend_shape_value(0), 0.5), "VPD の表情「あ」0.5")
	await _render(doll)
	print("MMD の骨　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _render(doll: Node3D) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 480)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#20242c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = 0.4
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 40, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	vp.add_child(cam)
	doll.get_parent().remove_child(doll)
	vp.add_child(doll)
	cam.position = Vector3(2.2, 0.9, 1.8)
	cam.look_at(Vector3(0, 0.7, 0))
	for i in 5:
		await process_frame
	vp.get_texture().get_image().save_png(OUT.path_join("box_doll_pose.png"))


func _pos(s: RefCounted, bone_name: String) -> Vector3:
	return s.global_xf[s.find_bone(bone_name)].origin


func _rot(s: RefCounted, bone_name: String) -> Quaternion:
	return s.local_xf[s.find_bone(bone_name)].basis.get_rotation_quaternion()


func _local(s: RefCounted, bone_name: String) -> Transform3D:
	return s.local_xf[s.find_bone(bone_name)]


func _rest(data: Dictionary, index: int) -> Vector3:
	return data.bones[index].position


func _angle(q: Quaternion) -> float:
	return 2.0 * acos(clampf(absf(q.normalized().w), 0.0, 1.0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
