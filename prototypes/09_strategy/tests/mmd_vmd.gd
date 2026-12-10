# MMD の段5：VMD（動き・表情・カメラ・光・IK の入り切り）。試験の動きは自作（tools/mmd/make_test_models.py）。
# 画面なしで動かす：godot --headless --path . --script res://tests/mmd_vmd.gd
extends SceneTree

const Vmd := preload("res://scripts/strategy/mmd/mmd_vmd.gd")
const Model := preload("res://scripts/strategy/mmd/mmd_model.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const VMD := "res://tests/data/mmd/box_doll_motion.vmd"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	# MMD_NATIVE=0 で GDScript 版、それ以外は C++ 版（あれば）で骨を計算する。
	preload("res://scripts/strategy/mmd/mmd_bone_solver.gd").use_native = OS.get_environment("MMD_NATIVE") != "0"
	var v: RefCounted = Vmd.load_file(VMD)
	_check(v.problem == "" and v.model_name == "箱人形", "VMD を読める（モデル名 %s）" % v.model_name)
	_check(v.bones.size() == 3 and v.bones["左腕"].size() == 3 and v.morphs["あ"].size() == 2, "骨のキー（3 本の骨、左腕 3 つ）と表情のキー")
	_check(v.camera.size() == 2 and v.lights.size() == 2 and v.ik_keys.size() == 2 and v.last_frame == 30, "カメラ・光・IK のキー、最後のフレーム 30")

	# ベジェ曲線：(20,20)-(107,107) はまっすぐ、(127,0)-(127,127) はゆっくり始まる。
	_check(is_equal_approx(Vmd.bezier(Vector4(20, 20, 107, 107) / 127.0, 0.3), 0.3), "補間：まっすぐの曲線")
	var eased: float = Vmd.bezier(Vector4(127, 0, 127, 127) / 127.0, 0.5)
	_check(eased < 0.3, "補間：ゆっくり始まる曲線は真ん中でまだ少し（%.3f）" % eased)
	_check(is_equal_approx(Vmd.bezier(Vector4(127, 0, 127, 127) / 127.0, 1.0), 1.0) and is_equal_approx(Vmd.bezier(Vector4(127, 0, 127, 127) / 127.0, 0.0), 0.0), "補間：端は 0 と 1")

	# 左腕：0→15 はまっすぐ -30 度まで、15→30 はゆっくり始まって -60 度まで。
	var a75: Array = v.sample_bone("左腕", 7.5)
	_check(absf(_deg(a75[1]) - 15.0) < 0.05, "骨：7.5 フレームで 15 度（まっすぐ）（%.2f）" % _deg(a75[1]))
	var a225: Array = v.sample_bone("左腕", 22.5)
	_check(_deg(a225[1]) > 30.0 and _deg(a225[1]) < 40.0, "骨：22.5 フレームはゆっくり始まる曲線で 45 度より手前（%.2f）" % _deg(a225[1]))
	_check(absf(_deg(v.sample_bone("左腕", 100)[1]) - 60.0) < 0.01 and absf(_deg(v.sample_bone("左腕", -5)[1])) < 0.01, "骨：範囲の外は端のキーのまま")
	_check((v.sample_bone("センター", 15)[0] as Vector3).is_equal_approx(Vector3(0, 1.5, 0)), "骨：位置もまっすぐ補間")
	_check(v.sample_bone("頭", 10) == null, "キーの無い骨は null")
	_check(is_equal_approx(v.sample_morph("あ", 15), 0.5) and is_equal_approx(v.sample_morph("い", 15), 0.0), "表情：15 フレームで 0.5、無い表情は 0")
	var light: Dictionary = v.sample_light(15)
	_check((light.color as Color).is_equal_approx(Color(0.8, 0.5, 0.4)) and (light.direction as Vector3).is_equal_approx(Vector3(0, -1, 0.5)), "光：色と向きを補間")
	_check(v.sample_ik(10).ik.get("左足ＩＫ") == true and v.sample_ik(25).ik.get("左足ＩＫ") == false and v.sample_ik(25).ik.get("右足ＩＫ") == true, "IK の入り切り：20 フレームで左足ＩＫを切る")

	# カメラ：注目点 (0,10,0) から 30 手前（MMD の -Z）。Godot では +Z 側から -Z を見る。
	var cam0 := Vmd.camera_transform(v.sample_camera(0), Model.DEFAULT_SCALE)
	_check(cam0.origin.is_equal_approx(Vector3(0, 0.8, 2.4)) and (-cam0.basis.z).is_equal_approx(Vector3(0, 0, -1)), "カメラ：正面から見る（%s）" % cam0.origin)
	var cam15: Dictionary = v.sample_camera(15)
	_check(absf(rad_to_deg(cam15.rotation.y) - 45.0) < 0.01 and is_equal_approx(cam15.fov, 35.0), "カメラ：回転と視野角を補間")
	var cam30 := Vmd.camera_transform(v.sample_camera(30), Model.DEFAULT_SCALE)
	_check(is_equal_approx(cam30.origin.length(), Vector3(0, 0.8, 2.4).length()) and absf(cam30.origin.z) < 1e-4, "カメラ：90 度回ると横から見る（%s）" % cam30.origin)

	# 人形に当てる。
	var doll: Node3D = Model.from_file(PMX)
	root.add_child(doll)
	doll.apply_vmd(v, 10)
	var s: RefCounted = doll.solver
	var ankle: Vector3 = s.global_xf[14].origin
	var goal: Vector3 = s.global_xf[18].origin
	_check(ankle.distance_to(goal) < 0.05, "人形：10 フレームでは左足ＩＫが効く（離れ %.3f）" % ankle.distance_to(goal))
	_check(absf(s.global_xf[1].origin.y - (8.0 + 1.0)) < 1e-4, "人形：センターが 10 フレームで 1 上がる")
	_check(is_equal_approx(doll.mesh_instance.get_blend_shape_value(0), 1.0 / 3.0), "人形：表情「あ」が 1/3")
	doll.apply_vmd(v, 25)
	_check(s.global_xf[14].origin.distance_to(s.global_xf[13].origin + Vector3(0, -4, 0)) < 1e-3, "人形：25 フレームでは左足ＩＫが切れて、足はまっすぐ下")

	var junk: RefCounted = Vmd.new()
	_check(not junk.parse("not a motion".to_utf8_buffer()) and junk.problem != "", "VMD でないファイルは弾く")
	var cut: RefCounted = Vmd.new()
	var bytes := FileAccess.get_file_as_bytes(VMD)
	_check(not cut.parse(bytes.slice(0, 200)) and cut.problem != "", "途中で切れたファイルは理由を返す（%s）" % cut.problem)
	print("MMD の VMD　成功 %d、失敗 %d" % [_passed, _failed])
	doll.queue_free()
	quit(0 if _failed == 0 else 1)


func _deg(q: Quaternion) -> float:
	return rad_to_deg(2.0 * acos(clampf(absf(q.normalized().w), 0.0, 1.0)))


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
