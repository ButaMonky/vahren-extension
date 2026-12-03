extends SceneTree

const Rig = preload("res://scripts/motion_rig.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var data := {
		"format": "vahren-motion", "version": 1, "name": "Motion test",
		"bones": [
			{"id": "hand", "parent": "root", "x": 10},
			{"id": "root", "y": 3},
		],
		"parts": [
			{"id": "blade", "bone": "hand", "image": "blade.png", "pivot": [3, 2], "order_near": 4, "order_far": -4},
			{"id": "body", "bone": "root", "image": "body.png"},
			{"id": "shirt", "bone": "root", "image": "shirt.png"},
		],
		"clips": {
			"idle": {"duration": 1, "loop": true, "tracks": {
				"root": {"x": [[0, 0, "in"], [1, 8]], "y": [[0, 3, "step"], [1, 10]], "rotation": [[0, 90], [1, 90]], "scale_x": [[0, 2], [1, 2]]},
				"hand": {"scale_y": [[0, 3], [1, 5]]},
			}},
			"spear": {"duration": 1, "loop": false, "tracks": {
				"root": {"x": [[0, 0], [1, 12]]},
			}, "spear": {
				"bone": "hand", "part": "blade", "from": [1, 0], "to": [31, 3], "tip_offset": 5,
				"keys": [[0, 0], [0.5, 1], [1, 0]], "hit_start": 0.2, "hit_end": 0.6,
			}},
			"walk": {"duration": 1, "tracks": {"hand": {"x": [[0, 0, "curve", [0.4, 0.0, 0.6, 0.5]], [1, 20]]}}},
		},
	}
	_check(Rig.validate(data).is_empty(), "valid rig")
	var rest := Rig.sample(data, "", 0)
	_check((rest.bones.hand as Transform2D).origin.is_equal_approx(Vector2(10, 3)), "child before parent resolves in rest")
	_check(rest.parts[2].pivot == Vector2(3, 2), "drawable image pivot")
	var idle := Rig.sample(data, "idle", 0.5)
	_check(idle.bones.hand.origin.is_equal_approx(Vector2(1, 23)), "position/rotation/scale compose across parent and child")
	_check(is_equal_approx(idle.bones.hand.y.length(), 4.0), "scale y track independent")
	_check(Rig.sample(data, "idle", 1.5).bones == idle.bones, "idle loops")
	_check(idle.parts[0].id == "body" and idle.parts[1].id == "shirt" and idle.parts[2].id == "blade", "near order is stable")
	_check(Rig.sample(data, "idle", 0.5, "far").parts[0].id == "blade", "far order")
	_check(is_equal_approx(Rig.sample(data, "walk", 0.5).bones.hand.origin.x, 6.25), "custom easing")
	var attack := Rig.sample(data, "spear", 0.5, "near", Vector2(70, 25))
	_check(attack.spear.active and attack.spear.origin.is_equal_approx(Vector2(17, 3)), "spear reads animated hand and hit interval")
	_check(attack.spear.target == Vector2(70, 25) and attack.spear.tip.is_equal_approx(Vector2(70, 25)), "spear sticks to locked target")
	_check((attack.parts[2].transform * Vector2(5, 0)).is_equal_approx(attack.spear.tip), "spear art aligns with evaluated tip")
	_check(not Rig.sample(data, "spear", 0.6).spear.active and not Rig.sample(data, "spear", 2.0).spear.active, "hit interval ends before clip")
	_check(Rig.sample(data, "spear", 0.5).spear.tip.is_equal_approx(Vector2(31, 3)), "authored preview target")
	var loop: Dictionary = data.duplicate(true)
	loop.bones[1].parent = "hand"
	_check(not Rig.validate(loop).is_empty() and Rig.sample(loop, "", 0).bones.is_empty(), "bad parent cycle rejected and safe to sample")
	var broken: Dictionary = data.duplicate(true)
	broken.bones[0].parent = "missing"
	_check(not Rig.validate(broken).is_empty(), "missing parent rejected")
	broken = data.duplicate(true)
	broken.clips.idle.tracks.root.x[1][0] = 0
	_check(not Rig.validate(broken).is_empty(), "duplicate key time rejected")
	var user_path := "user://test_motion_rig_%s.json" % OS.get_process_id()
	_check(Rig.save_file(user_path, data) == OK, "save rig")
	var reopened := Rig.load_file(user_path)
	_check(Rig.sample(reopened, "idle", 0.5) == idle, "reopen with same motion")
	_check(Rig.save_file(user_path, broken) == ERR_INVALID_DATA and Rig.load_file(user_path) == reopened, "invalid save preserves document")
	data.name = "Rewritten motion"
	_check(Rig.save_file(user_path, data) == OK and Rig.load_file(user_path).name == data.name, "overwrite document")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))
	print("ボーンの評価　成功 %d、失敗 %d" % [_passed, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)