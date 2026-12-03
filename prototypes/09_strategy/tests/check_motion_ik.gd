# 二関節の回転を、通常のモーションのキーに戻して先端の位置を確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const IK := preload("res://scripts/motion_ik.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_check_bends()
	_check_annulus()
	_check_parent()
	_check_existing_keys()
	_check_reflection()
	_check_invalid()
	print("二関節の逆運動学：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_bends() -> void:
	var data := _rig()
	var rest := Rig.sample(data, "", 0)
	var original := data.duplicate(true)
	var old_pose := rest.duplicate(true)
	for bend: int in [-1, 1]:
		var solved := IK.solve(data, rest, "hand", Vector2(6, 0), bend)
		var result := _resample(data, solved)
		if result.is_empty():
			_check(false, "曲げ方向を解ける")
			continue
		var elbow: Vector2 = result.bones.lower.origin
		_check(solved.reachable and solved.rotations.keys() == ["upper", "lower"]
			and elbow.y * bend > 0 and _near(elbow.x, 43.0 / 12.0)
			and _near(elbow.length(), 4.0) and _near(elbow.distance_to(result.bones.hand.origin), 3.0)
			and _near_point(result.bones.hand.origin, Vector2(6, 0)), "曲げ方向 %d で二本の長さを守り、先端を目標へ置く" % bend)
	_check(data == original and rest == old_pose, "骨の定義と元の姿勢は書き換えない")


func _check_annulus() -> void:
	var data := _rig()
	var pose := Rig.sample(data, "", 0)
	var far := IK.solve(data, pose, "hand", Vector2(20, 0), 1)
	var near := IK.solve(data, pose, "hand", Vector2.ZERO, -1)
	var extended := _resample(data, far)
	var folded := _resample(data, near)
	_check(not extended.is_empty() and not far.reachable and _near_point(far.tip, Vector2(7, 0))
		and _near_point(extended.bones.hand.origin, far.tip), "遠い目標は腕が伸び切る位置に止める")
	_check(not folded.is_empty() and not near.reachable and _near_point(near.tip, Vector2(1, 0))
		and _near_point(folded.bones.hand.origin, near.tip), "根元に近すぎる目標は長さの差だけ離す")
	data.bones[3].x = 4
	var result := IK.solve(data, Rig.sample(data, "", 0), "hand", Vector2.ZERO, 1)
	var fully_folded := _resample(data, result)
	_check(not fully_folded.is_empty() and result.reachable and _near_point(fully_folded.bones.hand.origin, Vector2.ZERO),
		"同じ長さの骨は根元まで折りたためる")


func _check_parent() -> void:
	var data := _rig()
	data.bones[0].merge({"x": 7, "y": -3, "rotation": 29, "scale_x": -1.8, "scale_y": 0.65}, true)
	data.bones[1].merge({"x": 1, "y": 2, "rotation": -47, "scale_x": 0.8, "scale_y": 0.8}, true)
	data.bones[2].merge({"y": 1, "rotation": 22, "scale_x": 1.1, "scale_y": 1.1}, true)
	data.bones[3].merge({"x": 2, "y": 2}, true)
	var pose := Rig.sample(data, "", 0)
	var parent: Transform2D = pose.bones.root
	var target := parent * Vector2(4.4, 3.8)
	var solved := IK.solve(data, pose, "hand", target, 1)
	var result := _resample(data, solved)
	_check(not result.is_empty() and solved.reachable and _near_point(result.bones.hand.origin, target),
		"親の移動、回転、縦横別の拡大と反転があっても画面の目標に届く")


func _check_existing_keys() -> void:
	const AT := 0.4
	var data := _rig()
	var tracks: Dictionary = data.clips.idle.tracks
	tracks.upper = {"rotation": [[0, 345, "linear"], [AT, 372, "inout"], [1, 388]], "y": [[0, 0], [1, 2]]}
	tracks.lower = {"rotation": [[0, -360], [AT, -340, "out"], [1, -325]], "x": [[0, 4], [1, 5]]}
	var old_pose := Rig.sample(data, "idle", AT)
	old_pose["local_rotations"] = {"upper": 372.0, "lower": -340.0}
	var start: Vector2 = old_pose.bones.upper.origin
	var target := start + Vector2(6, 0.75)
	var solved := IK.solve(data, old_pose, "hand", target, -1)
	if not solved.ok:
		_check(false, "途中の時刻でも回転キーが求まる")
		return
	var modified := data.duplicate(true)
	for id: String in solved.rotations:
		modified.clips.idle.tracks[id].rotation[1][1] = solved.rotations[id]
	var applied := Rig.sample(modified, "idle", AT)
	_check(Rig.validate(modified).is_empty() and _near_point(applied.bones.hand.origin, target)
		and absf(solved.rotations.upper - 372.0) <= 180 and absf(solved.rotations.lower + 340.0) <= 180,
		"現在の回転から近い角度で既存の回転キーを更新すると、同じ時刻に目標へ届く")
	_check(modified.clips.idle.tracks.upper.rotation[1][2] == "inout"
		and modified.clips.idle.tracks.lower.rotation[1][2] == "out"
		and modified.clips.idle.tracks.upper.y == tracks.upper.y and modified.clips.idle.tracks.lower.x == tracks.lower.x,
		"同じ時刻の回転キーを置き換えても、曲線の指定と他の値を保てる")


func _check_reflection() -> void:
	var data := _rig()
	data.bones[1].merge({"scale_x": -1.0, "scale_y": 1.0, "rotation": 22.0}, true)
	data.bones[2].merge({"scale_x": -0.75, "scale_y": -0.75, "rotation": -30.0}, true)
	var target := Vector2(-4.0, 2.0)
	var solved := IK.solve(data, Rig.sample(data, "", 0), "hand", target, 1)
	var rebuild := _resample(data, solved)
	_check(not rebuild.is_empty() and _near_point(rebuild.bones.hand.origin, target),
		"回転を変える骨自体の等倍率の反転にも対応する")
	data = _rig()
	data.clips.idle.tracks["upper"] = {"rotation": [[0, 15], [1, 30]], "scale_x": [[0, -1], [1, -1]]}
	const AT := 0.6
	var pose := Rig.sample(data, "idle", AT)
	pose["local_rotations"] = {"upper": 24.0, "lower": 0.0}
	solved = IK.solve(data, pose, "hand", target, -1)
	if not solved.ok:
		_check(false, "途中の反転を解ける")
		return
	for id: String in solved.rotations:
		if not data.clips.idle.tracks.has(id):
			data.clips.idle.tracks[id] = {}
		data.clips.idle.tracks[id].rotation = [[AT, solved.rotations[id]]]
	rebuild = Rig.sample(data, "idle", AT)
	_check(_near_point(rebuild.bones.hand.origin, target),
		"途中で反転した拡大も、現在の回転値を渡せば正しい回転キーになる")


func _check_invalid() -> void:
	var data := _rig()
	data.bones[1].scale_x = 2.0
	var scaled := IK.solve(data, Rig.sample(data, "", 0), "hand", Vector2(4, 2), 1)
	_check(not scaled.ok and not String(scaled.reason).is_empty(), "二本の骨の縦横倍率が違う場合は理由を返す")
	data.bones[1].scale_x = 1.0
	data.bones[0].scale_y = 0.0
	var flat := IK.solve(data, Rig.sample(data, "", 0), "hand", Vector2(4, 2), 1)
	_check(not flat.ok and not String(flat.reason).is_empty(), "親の骨の拡大が0の場合は理由を返す")
	data.bones[0].scale_y = 1.0
	data.bones[2].x = 0
	var zero := IK.solve(data, Rig.sample(data, "", 0), "hand", Vector2(4, 2), 1)
	var short := IK.solve(data, Rig.sample(data, "", 0), "upper", Vector2(4, 2), 1)
	_check(not zero.ok and not short.ok and not String(zero.reason).is_empty() and not String(short.reason).is_empty(),
		"長さのない骨や二関節そろわない骨は無理に解かない")


func _rig() -> Dictionary:
	return {"format": "vahren-motion", "version": 1, "name": "腕",
		"bones": [{"id": "root"}, {"id": "upper", "parent": "root"}, {"id": "lower", "parent": "upper", "x": 4},
			{"id": "hand", "parent": "lower", "x": 3}],
		"parts": [], "clips": {"idle": {"duration": 1.0, "tracks": {}}},
	}


func _resample(data: Dictionary, solved: Dictionary) -> Dictionary:
	if not solved.ok:
		return {}
	var changed := data.duplicate(true)
	for bone: Dictionary in changed.bones:
		if solved.rotations.has(bone.id):
			bone.rotation = solved.rotations[bone.id]
	return Rig.sample(changed, "", 0)


func _near(value: float, expected: float) -> bool:
	return absf(value - expected) < 0.001


func _near_point(value: Vector2, expected: Vector2) -> bool:
	return value.distance_to(expected) < 0.001


func _check(ok: bool, message: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print(("OK " if ok else "NG ") + message)
