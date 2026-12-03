# 親を付け替えても基準姿勢を保ち、失敗しても文書を変更しない。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var api: Variant = Rig
	if _check(api.has_method("reparent_rest"), "基準姿勢を保つ付け替えの操作がある"):
		_preserves_pose(api)
		_rejects_without_edit(api)
		_signed_and_zero_scales(api)
		_numeric_precision(api)
	print("骨の親の付け替え OK=%d NG=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _preserves_pose(api: Variant) -> void:
	var rig := _fixture()
	var saved := rig.duplicate(true)
	var before := Rig.sample(rig, "", 0.0)
	_check(Rig.validate(rig).is_empty(), "付け替え前のモーションを検査できる")
	var problem: String = api.reparent_rest(rig, "child", "new")
	_check(problem.is_empty() and rig.bones[2].parent == "new", "回転した親へ付け替える")
	_check(_same_pose(before, Rig.sample(rig, "", 0.0)), "子・子孫・画像の位置と軸を保つ")
	_check(rig.clips == saved.clips and rig.parts == saved.parts and rig.bones[3] == saved.bones[3],
		"既存のキー・画像・子孫の設定はコピーや変更を要しない")
	var path := "user://bone-reparent-%d.json" % Time.get_ticks_usec()
	if _check(Rig.save_file(path, rig) == OK, "付け替えた文書を通常の保存で書き出す"):
		var loaded := Rig.load_file(path)
		_check(not loaded.is_empty() and loaded.bones[2].parent == "new"
			and _same_pose(before, Rig.sample(loaded, "", 0.0)), "保存と再読込で基準姿勢が一致する")
		DirAccess.remove_absolute(path)
	problem = api.reparent_rest(rig, "child", "")
	_check(problem.is_empty() and rig.bones[2].parent.is_empty()
		and _same_pose(before, Rig.sample(rig, "", 0.0)), "親を外しても基準姿勢を保つ")


func _rejects_without_edit(api: Variant) -> void:
	var rig := _fixture()
	var previous := rig.duplicate(true)
	_check(api.reparent_rest(rig, "child", "old").is_empty() and rig == previous, "既存の親を選んでも編集しない")
	for parent: String in ["child", "leaf"]:
		var problem: String = api.reparent_rest(rig, "child", parent)
		_check(problem.contains("循環") and rig == previous, "循環を拒否し、文書を編集しない")
	_check(not api.reparent_rest(rig, "child", "missing").is_empty() and rig == previous, "存在しない親を拒否する")
	_check(not api.reparent_rest(rig, "missing", "new").is_empty() and rig == previous, "存在しない子を拒否する")
	rig.bones[1].scale_x = 2.0
	rig.bones[1].scale_y = 0.5
	previous = rig.duplicate(true)
	var skew_problem: String = api.reparent_rest(rig, "child", "new")
	_check(skew_problem.contains("せん断") and rig == previous, "せん断になる付け替えを拒否する")
	rig.bones[1].scale_x = 0.0
	previous = rig.duplicate(true)
	var singular_problem: String = api.reparent_rest(rig, "child", "new")
	_check(not singular_problem.is_empty() and singular_problem != skew_problem and rig == previous,
		"拡縮がゼロの親を区別して拒否する")


func _signed_and_zero_scales(api: Variant) -> void:
	for child_scale_x: float in [0.7, 0.0]:
		var rig := _fixture()
		rig.bones[1].scale_x = -1.2
		rig.bones[1].scale_y = 1.2
		rig.bones[2].scale_x = child_scale_x
		var before := Rig.sample(rig, "", 0.0)
		var problem: String = api.reparent_rest(rig, "child", "new")
		_check(problem.is_empty() and _same_pose(before, Rig.sample(rig, "", 0.0)),
			"反転した親へ付け替えても子の拡縮 %.1f を保つ" % child_scale_x)
	var rig := _fixture()
	rig.bones[0].rotation = 0.0
	rig.bones[1].rotation = 0.0
	rig.bones[1].scale_x = 2.0
	rig.bones[1].scale_y = 0.5
	rig.bones[2].rotation = 0.0
	var before := Rig.sample(rig, "", 0.0)
	_check(api.reparent_rest(rig, "child", "new").is_empty()
		and _same_pose(before, Rig.sample(rig, "", 0.0)), "軸がそろった不均等な拡縮は保存できる")

	# 同じ基準姿勢の親へ替えるときも、負の X 拡縮と絶対回転キーを同じ形で使う。
	rig = _fixture()
	rig.bones[1].merge({"x": 13.0, "y": -2.0, "rotation": 18.0}, true)
	rig.bones[2].scale_x = -0.7
	rig.clips.walk.tracks.child.rotation = [[0.0, 15.0], [1.0, 90.0]]
	var animated := Rig.sample(rig, "walk", 0.5)
	_check(api.reparent_rest(rig, "child", "new").is_empty() and rig.bones[2].scale_x < 0.0
		and _same_pose(animated, Rig.sample(rig, "walk", 0.5)), "負の X 拡縮と既存の回転キーの向きを保つ")


func _numeric_precision(api: Variant) -> void:
	var rig := _fixture()
	rig.bones[0].merge({"x": 0.0, "y": 0.0, "rotation": 0.0}, true)
	rig.bones[1].merge({"x": 4096.0, "y": 0.0, "rotation": 0.0}, true)
	rig.bones[2].merge({"x": 0.1, "y": 0.0, "rotation": 0.0}, true)
	var original: Transform2D = Rig.sample(rig, "", 0.0).bones.child
	var problem: String = api.reparent_rest(rig, "child", "new")
	var after: Transform2D = Rig.sample(rig, "", 0.0).bones.child
	_check(problem.is_empty() and rig.bones[2].parent == "new"
		and original.origin.distance_to(after.origin) < 0.001,
		"遠い親への付け替えでサブピクセルの丸め誤差を許容する")

	rig = _fixture()
	rig.bones[1].scale_x = 2.0
	rig.bones[1].scale_y = 0.5
	rig.bones[2].scale_x = 0.0000001
	rig.bones[2].scale_y = 0.0000001
	rig.bones[3].scale_x = 10000000.0
	rig.bones[3].scale_y = 10000000.0
	var saved := rig.duplicate(true)
	problem = api.reparent_rest(rig, "child", "new")
	_check(problem.contains("せん断") and rig == saved, "小さい軸のせん断も子孫に影響するため拒否する")


func _fixture() -> Dictionary:
	return {
		"format": Rig.FORMAT, "version": Rig.VERSION, "name": "付け替えの見本",
		"bones": [
			{"id": "old", "parent": "", "x": 13.0, "y": -2.0, "rotation": 18.0},
			{"id": "new", "parent": "", "x": -20.0, "y": 11.0, "rotation": 62.0},
			{"id": "child", "parent": "old", "x": 6.0, "y": 9.0, "rotation": 23.0, "scale_x": 0.7, "scale_y": 1.4},
			{"id": "leaf", "parent": "child", "x": -2.0, "y": 13.0, "rotation": 13.0},
		],
		"parts": [
			{"id": "coat", "bone": "child", "image": "coat.png", "x": -3.0, "y": 4.0, "pivot": [5, 6]},
			{"id": "hand", "bone": "leaf", "image": "hand.png", "x": 2.0, "y": -4.0, "rotation": 13.0},
		],
		"clips": {"walk": {"duration": 2.0, "tracks": {"child": {"x": [[0.0, 5.0], [1.0, 10.0]]}}}},
	}


func _same_pose(before: Dictionary, after: Dictionary) -> bool:
	for id: String in before.bones:
		var basis: Transform2D = before.bones[id]
		if not after.bones.has(id) or not basis.is_equal_approx(after.bones[id]):
			return false
	if before.parts.size() != after.parts.size():
		return false
	for i in before.parts.size():
		var part: Dictionary = before.parts[i]
		var other: Dictionary = after.parts[i]
		var basis: Transform2D = part.transform
		if part.id != other.id or not basis.is_equal_approx(other.transform) or part.pivot != other.pivot:
			return false
	return true


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("NG: ", label)
	return condition
