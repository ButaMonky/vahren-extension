# 骨の角度制限を保存でき、不正な制限では既存の保存先を上書きしない。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var path := "user://motion_joint_limits_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var bone := {"id": "elbow", "rotation": 35.0}
	var data := {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "腕", "bones": [bone], "parts": [], "clips": {}}
	_check(Rig.save_file(path, data) == OK and Rig.load_file(path) == JSON.parse_string(JSON.stringify(data)),
		"旧形式は制限を足さずに読み書きできる")
	for limits: Array in [[-75.5, 15.0], [35, 35], [320, 400]]:
		bone.limit_min_deg = limits[0]
		bone.limit_max_deg = limits[1]
		_check(Rig.save_file(path, data) == OK and Rig.load_file(path) == JSON.parse_string(JSON.stringify(data)),
			"小数・固定角・一周をまたぐ制限を保存できる %s" % str(limits))
	var saved := Rig.load_file(path)
	for invalid: Dictionary in [{"limit_min_deg": 0}, {"limit_max_deg": 0},
			{"limit_min_deg": 10, "limit_max_deg": -10}, {"limit_min_deg": "0", "limit_max_deg": 1},
			{"limit_min_deg": 0, "limit_max_deg": INF}, {"limit_min_deg": NAN, "limit_max_deg": 0}]:
		bone.erase("limit_min_deg")
		bone.erase("limit_max_deg")
		bone.merge(invalid)
		_check(not Rig.validate(data).is_empty() and Rig.save_file(path, data) == ERR_INVALID_DATA
			and Rig.load_file(path) == saved, "不正な角度制限を拒み、保存済みの文書を守る %s" % str(invalid))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("骨の角度制限の保存：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr(label)
