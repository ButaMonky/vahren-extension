# 補正曲線の角度・単位・局所座標と、従来の姿勢を確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const PIXELS := Vector2(32, 32)

var _ok := 0
var _ng := 0


func _initialize() -> void:
	var data := specimen()
	_check(Rig.validate(data).is_empty(), "パーツ全体とメッシュ頂点にそれぞれ角度補正を保存できる")
	var source := data.duplicate(true)
	source.parts[0].erase("angle_correction")
	source.parts[1].mesh_topology.vertices[0].erase("angle_correction")
	var old := Rig.sample(source, "idle", 0.5, "near")
	var straight := Rig.sample(data, "idle", 0.0, "near")
	var middle := Rig.sample(data, "idle", 0.5, "near")
	var bent := Rig.sample(data, "idle", 1.0, "near")
	_check(straight.parts[0].transform.origin == Vector2(0, -30), "基準角度では全体のずれはゼロ")
	_check(middle.parts[0].transform.origin.is_equal_approx(Vector2(4, -30)),
		"45度の全体 X はイーズインで4 pxになる")
	_check(bent.parts[0].transform.origin.is_equal_approx(Vector2(32, -30)), "90度では設定した32 pxになる")
	_check((Rig.topology_positions(middle.parts[1], PIXELS)[0] - Rig.topology_positions(old.parts[1], PIXELS)[0])
		.is_equal_approx(Vector2(0, -2)), "頂点だけにイーズインの2 pxを画像の高さから換算する")
	_check(middle.parts[1].topology_uvs == old.parts[1].topology_uvs
		and middle.parts[1].topology_indices == old.parts[1].topology_indices
		and Rig.topology_positions(middle.parts[1], PIXELS)[1] == Rig.topology_positions(old.parts[1], PIXELS)[1],
		"三角形、UV、隣の頂点を変更しない")
	var together := data.duplicate(true)
	together.parts[1].angle_correction = {"bone":"elbow", "keys":[[0, [0, 0], "linear"], [90, [16, 8], "linear"]]}
	var moved := Rig.topology_positions(Rig.sample(together, "idle", 0.5).parts[1], PIXELS)
	var unmoved := Rig.topology_positions(middle.parts[1], PIXELS)
	_check((moved[0] - unmoved[0]).is_equal_approx(Vector2(8, 4))
		and (moved[2] - unmoved[2]).is_equal_approx(Vector2(8, 4)),
		"メッシュの画像全体に補正を重ねると頂点ごとの補正も残る")
	_check(middle.bones == old.bones and middle.bones.muzzle.origin == old.bones.muzzle.origin,
		"補正によって骨・武器の発射点を変更しない")
	var parent := Rig.sample(data, "parent_only", 1.0, "near")
	var ordinary := Rig.sample(source, "parent_only", 1.0, "near")
	_check(parent == ordinary, "親だけが回ると補正が発動しない")
	var far := Rig.sample(data, "idle", 0.5, "far")
	_check(far.parts[0].image == "far.png" and far.parts[0].pivot == Vector2(8, 9)
		and far.parts[0].transform == middle.parts[0].transform, "奥向きも補正を受け、奥の画像と支点を保つ")
	_check(Rig.sample(data, "idle", 0.5, "near") == middle, "90度から45度へ戻っても同じ絵になる")
	_check(Rig.sample(data, "idle", 1.5, "near").parts[0].transform == bent.parts[0].transform,
		"補正範囲を超える局所角度は端の値を使う")
	var blended := Rig.sample_locomotion(data, 0, "near", 0.5)
	_check(blended.parts[0].transform.origin.is_equal_approx(Vector2(4, -30)),
		"通常戦闘の待機と歩行を混ぜた局所45度で同じ値になる")
	var malformed := data.duplicate(true)
	malformed.parts[1].mesh_topology.vertices[0].angle_correction.bone = "gone"
	_check(not Rig.validate(malformed).is_empty(), "存在しない入力骨は保存前に見つかる")
	malformed = data.duplicate(true)
	malformed.parts[0].angle_correction.keys[1] = [0, [INF, 0], "in"]
	_check(not Rig.validate(malformed).is_empty(), "同じ角度や非有限値を許さない")
	_check(Rig.validate(source).is_empty() and old.parts[0].transform.origin == straight.parts[0].transform.origin,
		"補正を持たない旧データはそのまま描ける")
	_seam()
	print("角度補正　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


# 境目をまたいだ直後のキーは反対側に行く。度とラジアンの往復だけで曲線をまたがない。
func _seam() -> void:
	var data := specimen()
	data.parts[0].angle_correction.keys = [[-180, [-24, 0], "linear"], [180, [24, 0], "linear"]]
	var elbow: Dictionary = data.bones[1]
	var lane: Dictionary = data.clips.idle.tracks.elbow
	elbow.rotation = 30
	lane.rotation = [[0, 210.0]]
	_check(Rig.correction_angle(210.0, 30.0) == 180.0
		and Rig.sample(data, "idle", 0).parts[0].transform.origin.x == 24.0,
		"基準30°の局所210°は、画面の入力も画像の評価も正の180°")
	lane.rotation = [[0, 210.000001]]
	var beyond: float = Rig.sample(data, "idle", 0).parts[0].transform.origin.x
	lane.rotation = [[0, 209.999999]]
	var before: float = Rig.sample(data, "idle", 0).parts[0].transform.origin.x
	_check(beyond < -23.9 and before > 23.9, "正の境目の両側にある異なる角度を区別する")
	elbow.rotation = -30
	lane.rotation = [[0, -210.0]]
	_check(Rig.correction_angle(-210.0, -30.0) == -180.0
		and Rig.sample(data, "idle", 0).parts[0].transform.origin.x == -24.0,
		"基準−30°の局所−210°では負の180°を使う")
	elbow.rotation = 30
	lane.rotation = [[0, 190.0]]
	data.clips.walk.tracks.elbow.rotation = [[0, -130.0]]
	_check(Rig.sample_locomotion(data, 0, "near", 0.5).parts[0].transform.origin.x == 24.0,
		"歩行へ混ぜた途中でも短い経路の正の180°を使う")


static func specimen() -> Dictionary:
	var topology := Rig.topology_from_part({})
	topology.vertices[0].angle_correction = {"bone":"elbow", "keys":[[0, [0, 0], "in"], [90, [0, -0.5], "linear"]]}
	return {"format":Rig.FORMAT, "version":Rig.VERSION, "name":"ひじの袖",
		"bones":[{"id":"root"}, {"id":"elbow", "parent":"root", "rotation":15},
			{"id":"muzzle", "parent":"elbow", "x":8, "y":-20}],
		"parts":[{"id":"cuff", "bone":"root", "image":"cuff.png", "image_far":"far.png", "y":-30,
			"pivot":[4, 4], "pivot_far":[8, 9], "order_near":0, "order_far":0,
			"angle_correction":{"bone":"elbow", "keys":[[0, [0, 0], "in"], [90, [32, 0], "linear"]]}},
			{"id":"sleeve", "bone":"root", "image":"sleeve.png", "x":-20, "y":-42, "order_near":1,
				"order_far":1, "mesh_topology":topology}],
		"clips":{"idle":{"duration":2.0, "loop":false, "tracks":{"elbow":{"rotation":[[0, 15], [1, 105], [2, 165]]}}},
			"walk":{"duration":2.0, "loop":true, "tracks":{"elbow":{"rotation":[[0, 105], [2, 105]]}}},
			"parent_only":{"duration":1.0, "loop":false, "tracks":{"root":{"rotation":[[0, 0], [1, 120]]}}}}}


func _check(condition: bool, description: String) -> void:
	if condition:
		_ok += 1
		print("OK  ", description)
	else:
		_ng += 1
		print("NG  ", description)
