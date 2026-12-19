# カメラ制御に付けるカメラの効果（AviUtl2 の 手ぶれ・目標中心回転・目標サイズ固定視野角）を確かめる。
# カメラの位置・向き・焦点距離と、カメラ制御の対象の物を描く行列を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Lens := preload("res://scripts/strategy/cutscene_camera_control.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_cameras()
	_drawing()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _effect(title: String, properties := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	return item


func _state(effects: Array, age := 0.5, pose := {}) -> Dictionary:
	var values := Lens.DEFAULTS.duplicate()
	values.merge(pose, true)
	return Lens.state(values, Vector3.ZERO, {"id": "camera", "attached_effects": effects}, age)


func _near(a: Vector3, b: Vector3, tolerance := 0.01) -> bool:
	return a.distance_to(b) <= tolerance


func _cameras() -> void:
	var plain := _state([])
	_check(_near(plain.eye, Vector3(0, 0, -1024)) and is_equal_approx(plain.focal, 1024.0), "効果なしは今までどおり")
	# 目標中心回転：距離を足すと遠ざかる。水平に 90 度回すと真横から見る。垂直に回すと上か下から見る。
	var far := _state([_effect("目標中心回転", {"effect_97_03": 1024.0})])
	_check(_near(far.eye, Vector3(0, 0, -2048)), "距離を足すと遠ざかる %s" % far.eye)
	var side := _state([_effect("目標中心回転", {"effect_97_01": 90.0})])
	_check(absf(absf(side.eye.x) - 1024.0) < 0.01 and absf(side.eye.z) < 0.01 and absf(side.eye.y) < 0.01,
		"水平に 90 度回すと真横 %s" % side.eye)
	_check(_near(side.forward, -side.eye.normalized()), "回しても目標点を向く")
	var above := _state([_effect("目標中心回転", {"effect_97_02": 30.0})])
	_check(absf(above.eye.y) > 400.0 and absf(above.eye.length() - 1024.0) < 0.01, "垂直に回すと上下から見る %s" % above.eye)
	_check(absf(above.down.dot(above.forward)) < 1e-4, "画面の下向きは視線と直角")
	# 目標サイズ固定視野角：視野角を広げると焦点距離が短くなり、カメラが近づく。目標点の大きさは変わらない。
	var wide := _state([_effect("目標サイズ固定視野角", {"effect_98_01": 20.0})])
	_check(wide.focal < 1024.0 and wide.eye.length() < 1024.0, "視野角を広げると近づく %s %s" % [wide.focal, wide.eye])
	_check(absf(wide.focal / wide.eye.length() - 1.0) < 1e-4, "目標点の大きさは同じ")
	# 手ぶれ：目標点と傾きが揺れる。振幅 0 なら揺れない。同じ時刻なら同じ揺れ、時刻が変わると揺れも変わる。
	var shaky := _effect("手ぶれ", {"effect_96_01": 20.0, "effect_96_02": 5.0})
	var first := _state([shaky], 0.3)
	var again := _state([shaky], 0.3)
	var later := _state([shaky], 0.9)
	_check(not _near(first.target, Vector3.ZERO, 0.001), "手ぶれで目標点が揺れる %s" % first.target)
	_check(first.target.length() <= 20.0 * 1.25 * sqrt(3.0), "揺れは振幅の近く %s" % first.target)
	_check(_near(first.target, again.target, 1e-6), "同じ時刻は同じ揺れ")
	_check(not _near(first.target, later.target, 0.001), "時刻が変わると揺れも変わる")
	_check(_near(_state([_effect("手ぶれ", {"effect_96_01": 0.0, "effect_96_02": 0.0})]).target, Vector3.ZERO), "振幅 0 は揺れない")
	var steps: Array[Vector3] = []
	for k in 6:
		steps.append(_state([shaky], 0.5 + k / 600.0).target)
	var smooth := true
	for k in 5:
		smooth = smooth and steps[k].distance_to(steps[k + 1]) < 2.0
	_check(smooth, "間隔があれば滑らかに揺れる")
	var jitter := _effect("手ぶれ", {"effect_96_01": 20.0, "effect_96_03": 0.0})
	_check(not _near(_state([jitter], 0.5).target, _state([jitter], 0.5 + 1.0 / 60.0).target, 0.001), "間隔 0 は毎コマ変わる")
	# 無効にした効果は掛からない。
	var off := _effect("目標中心回転", {"effect_97_03": 1024.0})
	off.enabled = false
	_check(_near(_state([off]).eye, Vector3(0, 0, -1024)), "無効の効果は掛からない")


func _drawing() -> void:
	# カメラ制御（段 1）の対象の物（段 2）は、効果を掛けたカメラで描く。距離を足すと半分の大きさ。
	var camera := {"id": "camera1", "kind": Cuts.CAMERA_CONTROL, "layer": 1, "start": 0.0, "end": 2.0, "properties": {},
		"attached_effects": [_effect("目標中心回転", {"effect_97_03": 1024.0})]}
	var picture := {"id": "a", "kind": "portrait", "layer": 2, "source": "a.png", "start": 0.0, "end": 2.0,
		"properties": {"x": 1160.0, "y": 640.0, "scale": 1.0}}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [camera, picture]}
	var frame: Dictionary = Cuts.sample(shot, 0.5).portraits[0]
	var size := sqrt(absf(Cuts.draw_transform(frame.pose).determinant())) * float(frame.pose.scale)
	_check(absf(size - 0.5) < 1e-4, "距離を足したカメラで半分の大きさ：%s" % size)
	var foot := Cuts.draw_transform(frame.pose) * Vector2(frame.pose.x, frame.pose.y)
	_check(foot.distance_to(Vector2(1060, 590)) < 0.05, "中央へ寄る %s" % foot)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
