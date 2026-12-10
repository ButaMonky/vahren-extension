# MMD の骨の計算：C++ 版（MmdSolverNative）と GDScript 版が同じ答えになるか。
# 画面なしで動かす：godot --headless --path . --script res://tests/mmd_solver_native.gd
# MMD_MODEL=<PMX の場所> と MMD_MOTION=<VMD の場所> で、手元のモデルとモーションでも比べられる（リポジトリには入れない）。
extends SceneTree

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const Solver := preload("res://scripts/strategy/mmd/mmd_bone_solver.gd")
const Vmd := preload("res://scripts/strategy/mmd/mmd_vmd.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const VMD := "res://tests/data/mmd/box_doll_motion.vmd"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	if not ClassDB.class_exists("MmdSolverNative"):
		print("  NG  C++ 版（MmdSolverNative）がありません")
		quit(1)
		return
	var model := OS.get_environment("MMD_MODEL")
	var motion := OS.get_environment("MMD_MOTION")
	var data := Reader.load_file(model if not model.is_empty() else PMX)
	var vmd: RefCounted = Vmd.load_file(motion if not motion.is_empty() else VMD)
	Solver.use_native = false
	var slow: RefCounted = Solver.new(data)
	Solver.use_native = true
	var fast: RefCounted = Solver.new(data)
	_check(slow.native == null and fast.native != null, "GDScript 版と C++ 版を用意")
	_check(Array(slow.order) == Array(fast.native.get_order()), "計算の順が同じ")

	# いろいろな姿勢（乱数で、骨ごとに回転と移動）、表情、IK の入り切り。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	var worst := 0.0
	for trial in 40:
		for s: RefCounted in [slow, fast]:
			s.clear_pose()
		for i in slow.count:
			if rng.randf() < 0.5:
				var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				if axis.length() < 0.01:
					continue
				var q := Quaternion(axis.normalized(), rng.randf_range(-1.2, 1.2))
				var move := Vector3(rng.randf_range(-2, 2), rng.randf_range(-2, 2), rng.randf_range(-2, 2)) if rng.randf() < 0.3 else Vector3.ZERO
				slow.set_bone(i, move, q)
				fast.set_bone(i, move, q)
		var weights := {}
		for m: Dictionary in data.morphs:
			if rng.randf() < 0.5:
				weights[m.name] = rng.randf()
		var ik := {}
		for i in slow.count:
			if data.bones[i].has("ik") and rng.randf() < 0.3:
				ik[i] = false
		for s: RefCounted in [slow, fast]:
			s.set_morph_weights(weights)
			s.ik_enabled = ik.duplicate()
			s.solve()
		worst = maxf(worst, _difference(slow, fast))
	_check(worst < 1e-5, "いろいろな姿勢・表情・IK で同じ（いちばん大きな差 %.6f）" % worst)

	# モーション（VMD）を流して同じ。
	worst = 0.0
	var last := 0
	for list: Array in vmd.bones.values():
		last = maxi(last, int(list.back().frame))
	for f in range(0, mini(last, 600) + 1):
		for s: RefCounted in [slow, fast]:
			s.clear_pose()
			for bone_name: String in vmd.bones:
				var value: Variant = vmd.sample_bone(bone_name, f)
				if value != null:
					s.set_bone_by_name(bone_name, value[0], value[1])
			s.solve()
		worst = maxf(worst, _difference(slow, fast))
	_check(worst < 1e-5, "モーションを流して同じ（%d コマ、いちばん大きな差 %.6f）" % [mini(last, 600) + 1, worst])

	# VMD の補間（C++ 版 MmdMotionNative）：骨と表情の値が GDScript 版と同じ（半端なフレームも）。
	var native_motion: RefCounted = ClassDB.instantiate("MmdMotionNative")
	var names: Array = vmd.bones.keys()
	var tracks := []
	for n: String in names:
		tracks.append(vmd.bones[n])
	var morph_names: Array = vmd.morphs.keys()
	var morph_tracks := []
	for n: String in morph_names:
		morph_tracks.append(vmd.morphs[n])
	native_motion.setup(tracks, PackedInt32Array(), morph_tracks)
	var sample_worst := 0.0
	var morph_worst := 0.0
	var fr := -2.0
	while fr <= mini(last, 600) + 3:
		for t in names.size():
			var want: Variant = vmd.sample_bone(names[t], fr)
			var got: Array = native_motion.sample_bone(t, fr)
			if want == null:
				continue
			sample_worst = maxf(sample_worst, (want[0] as Vector3).distance_to(got[0]))
			var qa: Quaternion = want[1]
			var qb: Quaternion = got[1]
			sample_worst = maxf(sample_worst, Vector4(qa.x - qb.x, qa.y - qb.y, qa.z - qb.z, qa.w - qb.w).length())
		var w: PackedFloat32Array = native_motion.sample_morphs(fr)
		for i in morph_names.size():
			morph_worst = maxf(morph_worst, absf(vmd.sample_morph(morph_names[i], fr) - w[i]))
		fr += 0.37
	_check(sample_worst < 1e-5 and morph_worst < 1e-5, "VMD の補間：骨・表情の値が同じ（差 %.7f・%.7f）" % [sample_worst, morph_worst])

	# 物理も一緒に：髪の房の付いた箱人形を、両方の版で同じように動かして同じ揺れになる。
	var hair: Array = []
	for use: bool in [false, true]:
		Solver.use_native = use
		var doll: Node3D = preload("res://scripts/strategy/mmd/mmd_model.gd").from_file("res://tests/data/mmd/box_doll_hair.pmx")
		root.add_child(doll)
		doll.enable_physics()
		var path := []
		for f in 60:
			doll.set_bone_pose("センター", Vector3(sin(f * 0.3) * 3.0, 0, -f * 0.1), Quaternion(Vector3.UP, f * 0.05))
			doll.update_pose(1.0 / 30.0)
			path.append(doll.solver.global_xf[doll.solver.find_bone("髪先")].origin)
		hair.append(path)
		doll.free()
	Solver.use_native = true
	var drift := 0.0
	for f in 60:
		drift = maxf(drift, (hair[0][f] as Vector3).distance_to(hair[1][f]))
	_check(drift < 1e-3, "物理と一緒でも同じ揺れ（髪先の差 いちばん大きくて %.6f）" % drift)

	# 速さ（参考）：同じ姿勢を 100 回計算する。
	var t0 := Time.get_ticks_usec()
	for k in 100:
		slow.solve()
	var t1 := Time.get_ticks_usec()
	for k in 100:
		fast.solve()
	var t2 := Time.get_ticks_usec()
	var gd_ms := (t1 - t0) / 100000.0
	var cpp_ms := (t2 - t1) / 100000.0
	print("  骨 %d 本：GDScript 版 %.3f ms、C++ 版 %.3f ms（%.0f 倍）" % [slow.count, gd_ms, cpp_ms, gd_ms / maxf(cpp_ms, 1e-6)])
	_check(cpp_ms < gd_ms, "C++ 版のほうが速い")
	print("MMD の骨（C++ 版）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 全部の骨の全体の姿勢の差（位置と回転の行列の成分）のいちばん大きな値。
func _difference(a: RefCounted, b: RefCounted) -> float:
	var worst := 0.0
	var ga: Array[Transform3D] = a.global_xf
	var gb: Array[Transform3D] = b.global_xf
	for i in ga.size():
		var x: Transform3D = ga[i]
		var y: Transform3D = gb[i]
		worst = maxf(worst, (x.origin - y.origin).length())
		for c in 3:
			worst = maxf(worst, (x.basis[c] - y.basis[c]).length())
	return worst


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
