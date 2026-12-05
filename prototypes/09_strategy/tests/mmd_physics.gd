# MMD の段8：物理（剛体・ジョイント）。試験のモデルは自作の箱人形に髪の房 3 本を足した物（box_doll_hair.pmx）。
# 画面なしで動かす：godot --headless --path . --script res://tests/mmd_physics.gd
extends SceneTree

const Model := preload("res://scripts/strategy/mmd/mmd_model.gd")
const Physics := preload("res://scripts/strategy/mmd/mmd_physics.gd")
const PMX := "res://tests/data/mmd/box_doll_hair.pmx"
const DT := 1.0 / 30.0

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# MMD_NATIVE=0 で GDScript 版、それ以外は C++ 版（あれば）で骨を計算する。
	preload("res://scripts/strategy/mmd/mmd_bone_solver.gd").use_native = OS.get_environment("MMD_NATIVE") != "0"
	_check(Physics.available(), "C++ の物理（MmdPhysicsNative）が読み込まれている")
	var doll := _doll()
	var s: RefCounted = doll.solver
	var h1: int = s.find_bone("髪1")
	var h2: int = s.find_bone("髪2")
	var h3: int = s.find_bone("髪3")
	var tip: int = s.find_bone("髪先")
	var head: int = s.find_bone("頭")
	var p: RefCounted = doll.physics
	_check(p != null and p.count == 5 and p.driven.size() == 3 and p.driven[h1] == 2 and p.driven[h3] == 1, "剛体 5（骨追従 2・物理 3）、物理で動く骨は髪 3 本")

	# 止まっていれば、髪は休みの形のまま垂れている。
	var rest_tip: Vector3 = s.global_xf[tip].origin
	_check(rest_tip.distance_to(Vector3(0, 11, 1.6)) < 0.3, "止まっているとき：髪先はほぼ休みの位置（%s）" % rest_tip)

	# 体を前（MMD の -Z）へ速く動かすと、髪は遅れて後ろへなびく。
	var lag := 0.0
	for f in 10:
		doll.set_bone_pose("センター", Vector3(0, 0, -0.8 * (f + 1)), Quaternion.IDENTITY)
		doll.update_pose(DT)
		lag = maxf(lag, s.global_xf[tip].origin.z - s.global_xf[head].origin.z)
	_check(lag > 1.8, "速く前へ動くと髪が後ろへなびく（頭より %.2f 後ろ、休みは 1.6）" % lag)
	# 止めてしばらくすると、元の垂れた形へ戻る。
	for f in 150:
		doll.update_pose(DT)
	var back: Vector3 = s.global_xf[tip].origin - s.global_xf[head].origin
	_check(absf(back.z - 1.6) < 0.35 and back.y < -4.0, "止めると元の形へ戻る（頭からの差 %s）" % back)

	# 骨位置合わせ（髪1・髪2）：骨の長さが伸び縮みしない。物理だけ（髪3）も、ジョイントでつながったまま。
	var len12: float = s.global_xf[h1].origin.distance_to(s.global_xf[h2].origin)
	var len23: float = s.global_xf[h2].origin.distance_to(s.global_xf[h3].origin)
	_check(absf(len12 - 2.0) < 0.01 and absf(len23 - 2.0) < 0.3, "骨位置合わせは長さが変わらない（%.3f）、物理の房もつながったまま（%.2f）" % [len12, len23])
	# 物理の後で動く骨（髪先）は、物理で動いた髪3 に付いていく。
	var tip_local: Transform3D = s.global_xf[h3].affine_inverse() * s.global_xf[tip]
	_check(tip_local.origin.distance_to(Vector3(0, -2, 0)) < 0.01, "物理の後の骨は、物理で動いた親に付いていく")

	# 体を横に 60 度倒すと、骨追従なら髪も倒れるが、物理の髪は重さで下へ垂れる。
	doll.clear_pose()
	doll.set_bone_pose("センター", Vector3.ZERO, Quaternion(Vector3.BACK, deg_to_rad(60)))
	doll.reset_physics(3.0)
	var hang: Vector3 = (s.global_xf[tip].origin - s.global_xf[h1].origin).normalized()
	var stiff: Vector3 = (s.global_xf[head].basis * Vector3.DOWN).normalized()
	_check(hang.y < -0.85 and hang.angle_to(stiff) > deg_to_rad(25), "倒れても髪は重さで下へ垂れる（向き %s）" % hang)

	# 同じ動かし方なら同じ結果（新しく作った人形で 2 回）。
	var a := _sequence()
	var b := _sequence()
	_check(a == b and not a.is_empty(), "同じ動かし方なら、物理の結果も同じ")

	# 巻き戻し：reset_physics で今の姿勢に置き直すと、続きもはじめと同じになる。
	var d2 := _doll()
	d2.set_bone_pose("センター", Vector3(0, 0, -3), Quaternion.IDENTITY)
	d2.update_pose(DT)
	d2.clear_pose()
	d2.reset_physics()
	var after_reset: Vector3 = d2.solver.global_xf[tip].origin
	_check(after_reset.distance_to(rest_tip) < 0.05, "巻き戻すと止まったときの形に戻る")

	# 物理を切ると、髪は頭にそのまま付いていく。
	doll.disable_physics()
	var rigid: Transform3D = s.global_xf[head].affine_inverse() * s.global_xf[tip]
	_check(rigid.origin.distance_to(Vector3(0, 11, 1.6) - Vector3(0, 16, 0)) < 0.01, "物理を切ると、髪は頭に付いて動く")

	# 剛体が無いモデルでは物理を入れられない（入れなくても動く）。
	var plain: Node3D = Model.from_file("res://tests/data/mmd/box_doll.pmd")
	root.add_child(plain)
	_check(not plain.enable_physics(), "剛体の無いモデルは物理なし")
	print("MMD の物理　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _doll() -> Node3D:
	var doll: Node3D = Model.from_file(PMX)
	root.add_child(doll)
	doll.enable_physics()
	return doll


func _sequence() -> Array:
	var doll := _doll()
	var out := []
	for f in 40:
		doll.set_bone_pose("センター", Vector3(sin(f * 0.3) * 3.0, 0, 0), Quaternion(Vector3.UP, f * 0.05))
		doll.update_pose(DT)
		out.append(doll.solver.global_xf[doll.solver.find_bone("髪先")])
	doll.queue_free()
	return out


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
