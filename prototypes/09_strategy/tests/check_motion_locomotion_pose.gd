# 待機と歩行の間で骨・四隅・メッシュが同じ姿勢になり、古い設定も読めるかを確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
var _failed := 0
var _passed := 0


func _initialize() -> void:
	var mesh := []
	for i in 9:
		mesh.append({"bone": "foot"})
	var data := {
		"format": "vahren-motion", "version": 1, "name": "歩きと待機",
		"bones": [{"id": "foot", "parent": "root", "x": 10}, {"id": "root"}],
		"parts": [
			{"id": "body", "bone": "root", "image": "表.png", "image_far": "裏.png"},
			{"id": "cloth", "bone": "root", "corner_bones": ["foot", "", "", ""]},
			{"id": "net", "bone": "root", "mesh": mesh},
		],
		"clips": {
			"idle": {"duration": 1, "loop": true, "tracks": {
				"root": {"rotation": [[0, 170]], "x": [[0, 0], [1, 8]]},
				"foot": {"scale_x": [[0, -2]]},
			}},
			"walk": {"duration": 2, "tracks": {
				"root": {"rotation": [[0, -170]], "x": [[0, 0], [2, 20]]},
				"foot": {"y": [[0, 0], [2, 8]], "scale_x": [[0, 0]]},
			}},
		},
	}
	_check(Rig.validate(data).is_empty(), "補間時間を省いた旧作品")
	for id in ["idle", "walk"]:
		for valid in [0, 0.25, 1]:
			data.clips[id].blend_seconds = valid
			_check(Rig.validate(data).is_empty(), "有効な補間時間 %s %s" % [id, valid])
		for invalid in [-0.01, 1.01, NAN, INF, "0.1", true]:
			data.clips[id].blend_seconds = invalid
			_check(not Rig.validate(data).is_empty(), "無効な補間時間 %s %s" % [id, invalid])
		data.clips[id].erase("blend_seconds")
	_check_pose(data)
	_check_spear_art(data)
	print("待機と歩行の姿勢　成功 %d、失敗 %d" % [_passed, _failed])
	quit(1 if _failed else 0)


# 異なる長さのクリップを同じ秒数で評価し、子のローカル座標から親子を組み立てる。
func _check_pose(data: Dictionary) -> void:
	for facing in ["near", "far"]:
		for endpoint in [0, 1]:
			var expected := Rig.sample(data, ["idle", "walk"][endpoint], 2.5, facing)
			_check(Rig.sample_locomotion(data, 2.5, facing, endpoint) == expected, "端点は従来の評価と一致")
	var pose := Rig.sample_locomotion(data, 2.5, "far", 0.5)
	var root := Transform2D(PI, Vector2(12, 0))
	var foot := root * Transform2D(0, Vector2(-1, 1), 0, Vector2(10, 4))
	_check(root.is_equal_approx(pose.bones.root), "短い向きへ回転・個別の繰り返しと停止")
	_check(foot.is_equal_approx(pose.bones.foot), "親子関係と反転・ゼロ倍率を保つ")
	_check(root.is_equal_approx(pose.parts[0].transform) and pose.parts[0].image == "裏.png", "絵の姿勢と向き")
	var pin := foot * Transform2D(0, Vector2(-10, 0))
	_check(Rig.corner_positions(pose.parts[1], Vector2(8, 8))[0].is_equal_approx(pin.origin), "補間後の骨に四隅が追従")
	_check(Rig.mesh_positions(pose.parts[2], Vector2(8, 8))[0].is_equal_approx(pin.origin), "補間後の骨にメッシュが追従")


# 待機や歩行に槍を取り付けた作品でも、切り替えの最後に絵が跳ねない。
func _check_spear_art(data: Dictionary) -> void:
	for id in ["idle", "walk"]:
		var clip: Dictionary = data.clips[id]
		clip.spear = {"bone": "root", "part": "body", "from": [0, 0], "to": [40, 20],
			"tip_offset": 0, "keys": [[0, 1]], "hit_start": 0, "hit_end": 0.5}
		_check(Rig.validate(data).is_empty(), id + " に槍を付けた有効な作品")
		var pose := Rig.sample_locomotion(data, 2.5, "near", 0.5)
		_check(pose.parts[0].transform.origin.is_equal_approx(Vector2(26, 10)), id + " の槍の絵を連続して移動")
		clip.erase("spear")


func _check(ok: bool, title: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗 ", title)
