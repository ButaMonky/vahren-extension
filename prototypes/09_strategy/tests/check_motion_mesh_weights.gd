# 九点のピンを2本のボーンで動かし、基準姿勢、補間、旧データと保存を確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const SIZE := Vector2(40, 50)

var passed := 0
var failed := 0


# 座標は別々のボーンの移動と90度回転から求めた値と照らし合わせる。
func _initialize() -> void:
	var data := _rig()
	_check(Rig.validate(data).is_empty(), "副ボーンと重みを持つ絵を受け付ける")
	_check(_center(data, 0.0).is_equal_approx(Vector2(28, 17)), "重みを付けても基準姿勢は動かない")
	_check(_center(data, 1.0).is_equal_approx(Vector2(38, 18)), "重み0.25で2つの変形を位置と軸ごとに混ぜる")
	var pose: Dictionary = Rig.sample(data, "wave", 1.0).parts[0]
	var basis: Transform2D = pose.mesh_transforms[4]
	_check(basis.x.is_equal_approx(Vector2(0.75, 0.25)) and basis.y.is_equal_approx(Vector2(-0.25, 0.75))
		and basis.origin.is_equal_approx(Vector2(26.25, 3.25)), "編集側にも合成された行列を返す")
	var saved_at := _center(data, 0.375)
	_center(data, 0.9)
	_check(_center(data, 0.375) == saved_at, "時刻を戻しても同じ位置になる")
	for pair: Array in [[0.0, Vector2(48, 17)], [0.5, Vector2(28, 19)], [1.0, Vector2(8, 21)]]:
		data.parts[0].mesh[4].blend.weight = pair[0]
		_check(_center(data, 1.0).is_equal_approx(pair[1]), "重み%.2fで期待の座標になる" % pair[0])
	data.parts[0].mesh[4].blend = {"bone":"", "weight":0.25}
	_check(_center(data, 1.0).is_equal_approx(Vector2(43, 17)), "空の副ボーンは画像パーツ本来の姿勢")
	data.parts[0].mesh[4].blend = {"bone":"back", "weight":0.0}
	var zero := Rig.sample(data, "wave", 1.0)
	data.parts[0].mesh[4].erase("blend")
	_check(Rig.sample(data, "wave", 1.0) == zero, "重み0は副ボーンの指定が無い旧データと同じ")

	data.parts[0].mesh[4].blend = {"bone":"back", "weight":0.25}
	var path := "user://mesh-weights-%d.json" % OS.get_process_id()
	if _check(Rig.save_file(path, data) == OK, "ボーンと重みを保存できる"):
		var loaded := Rig.load_file(path)
		_check(not loaded.is_empty() and _center(loaded, 1.0).is_equal_approx(Vector2(38, 18)),
			"開き直しても同じ重みと座標を使う")
		DirAccess.remove_absolute(path)

	for invalid: Variant in ["wrong", {"bone":"missing", "weight":0.0}, {"bone":34, "weight":0.5},
			{"bone":"back", "weight":NAN}, {"bone":"back", "weight":INF}, {"bone":"back", "weight":"0.25"},
			{"bone":"back", "weight":-0.01}, {"bone":"back", "weight":1.01}, {"bone":"back"}]:
		data.parts[0].mesh[4].blend = invalid
		_check(not Rig.validate(data).is_empty(), "不正な重みやボーンの形式を拒む")
	print("メッシュの重み　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 舞台ではなくリグ上の中央のピンを取り出す。
func _center(data: Dictionary, time: float) -> Vector2:
	return Rig.mesh_positions(Rig.sample(data, "wave", time).parts[0], SIZE)[4]


# 中央だけにずれを加え、移動する前の骨と回転する後ろの骨へ結び付ける。
func _rig() -> Dictionary:
	var mesh := []
	for i in 9:
		mesh.append({"bone":"", "offset":[0.0, 0.0]})
	mesh[4] = {"bone":"front", "offset":[0.125, -0.1], "blend":{"bone":"back", "weight":0.25}}
	return {"format":Rig.FORMAT, "version":Rig.VERSION, "name":"重みの試験",
		"bones":[{"id":"root", "x":8, "y":4}, {"id":"front", "parent":"root", "x":3, "y":1},
			{"id":"back", "parent":"root", "x":-2, "y":5}],
		"parts":[{"id":"flag", "bone":"root", "image":"flag.png", "pivot":[5, 7], "mesh":mesh}],
		"clips":{"wave":{"duration":1.0, "tracks":{"front":{"x":[[0, 3], [1, 23]]},
			"back":{"x":[[0, -2], [1, 8]], "y":[[0, 5], [1, -5]], "rotation":[[0, 0], [1, 90]]}}}}}


# 期待との差だけを出力する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
