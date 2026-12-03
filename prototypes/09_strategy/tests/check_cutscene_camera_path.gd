# 固定の全体下見と本番が同じカメラ座標を使うこと、画角が背景に覆われる条件を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Guide := preload("res://scripts/strategy/cutscene_camera_guide.gd")

var passed := 0
var errors := 0


func _initialize() -> void:
	var camera := {"id": "test", "kind": "camera", "start": 0.0, "end": 6.0, "properties": {"y": 111.0},
		"keys": {"x": [[0.0, 600.0, "curve", [0.3, 0.9, 0.6, 1.0]], [4.0, 1380.0, "step"], [6.0, 1800.0]],
			"y": [[1.0, 320.0, "in"], [4.0, 510.0]],
			"zoom": [[0.0, 1.0, "out"], [3.6, 1.5], [6.0, 1.8]]}}
	var shot := {"duration": 6.0, "tracks": [camera]}
	for at: float in [0.0, 0.73, 1.2, 3.28, 4.0, 4.01, 5.2, 5.99, 6.0]:
		var pose := Cuts.camera_at(camera, at)
		_check(Cuts.sample(shot, at).camera == pose
			and pose.x == Cuts.Keyframes.sample(camera.keys.x, at)
			and pose.y == Cuts.Keyframes.sample(camera.keys.y, at)
			and pose.zoom == Cuts.Keyframes.sample(camera.keys.zoom, at), "同じイージングで時刻%.2fを評価" % at)
	var result := Cuts.split_track(shot, 0, 2.1, "second")
	_check(result.problem.is_empty() and Cuts.camera_at(result.shot.tracks[1], 3.28) == Cuts.camera_at(camera, 3.28),
		"分割後に右の帯を編集しても同じ絶対時刻を読む")
	var area := Rect2(0.0, 0.0, 120.0, 80.0)
	_check(Guide._outside_background(area, []), "背景が空なら画角に露出がある")
	_check(not Guide._outside_background(area, [Rect2(-30.0, -30.0, 200.0, 180.0)]), "画角全体が一枚の背景に収まる")
	_check(not Guide._outside_background(area, [Rect2(0.0, 0.0, 70.0, 100.0), Rect2(60.0, 0.0, 70.0, 100.0)]),
		"背景の二枚の合計で画角を覆える")
	_check(Guide._outside_background(area, [Rect2(0.0, 0.0, 58.0, 100.0), Rect2(60.0, 0.0, 70.0, 100.0)]),
		"横方向の隙間を見落とさない")
	_check(Guide._outside_background(area, [Rect2(-10.0, -20.0, 150.0, 64.0), Rect2(-10.0, 45.0, 150.0, 45.0)]),
		"縦方向の隙間を見落とさない")
	var guide := Guide.new()
	guide._rebuild_path(camera)
	_check(guide._path.size() == 1 and guide._path[0][-1].x < 1381.0
		and guide._points[-1].x == 1800.0, "瞬時移動を継続した移動の線として描かない")
	guide.free()
	print("check_cutscene_camera_path: 成功 %d、失敗 %d" % [passed, errors])
	quit(int(errors != 0))


func _check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		errors += 1
		printerr("NG " + title)
