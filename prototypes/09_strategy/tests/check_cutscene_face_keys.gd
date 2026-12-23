# 顔のキーをまとめて打つ計算（#1116）。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const FaceKeys := preload("res://scripts/strategy/cutscene_face_keys.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var values := {"facing": "far", "gaze_progress": 80.0, "expression": "smile"}
	var current := {"facing": "near", "gaze_progress": 20.0, "expression": ""}
	var keys := {"blink_progress": [[0.0, 5.0, "linear"]]}
	FaceKeys.write_keys(keys, values, current, 0.5, 0.0, 2.0)
	_check(keys.size() == 4 and keys.blink_progress == [[0.0, 5.0, "linear"]], "選んだ3項目だけに打つ")
	_check(keys.facing == [[0.5, "far", "step"]] and keys.expression == [[0.5, "smile", "step"]]
		and keys.gaze_progress == [[0.5, 80.0, "linear"]], "時間0は1つずつ")
	FaceKeys.write_keys(keys, values, current, 0.5, 0.0, 2.0)
	_check(keys.facing.size() == 1 and keys.gaze_progress.size() == 1, "同じ時刻は置き換える")
	keys = {}
	FaceKeys.write_keys(keys, values, current, 0.0, 0.2, 2.0)
	_check(keys.gaze_progress == [[0.0, 20.0, "linear"], [0.2, 80.0, "linear"]], "時間0.2は今の値と新しい値の2つ")
	_check(keys.facing == [[0.0, "far", "step"]], "切り替えは時間があっても1つ")
	var track := {"id": "a", "kind": "portrait", "source": "a.json", "start": 0.0, "end": 2.0, "keys": keys}
	var pose: Dictionary = Cuts.sample({"duration": 2.0, "tracks": [track]}, 0.1).portraits[0].pose
	_check(is_equal_approx(pose.gaze_progress, 50.0) and pose.facing == "far", "0.1秒で途中の値")
	keys = {}
	FaceKeys.write_keys(keys, values, current, 1.9, 0.5, 2.0)
	_check(keys.gaze_progress.size() == 2 and keys.gaze_progress[1][0] == 2.0, "帯の終わりを越える分は終わりに置く")
	print("顔のキーの計算　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
