# 四隅のピン・ずれ・曲線が、時間と向きだけから同じ形を返すか確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const SIZE := Vector2(8, 4)

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var data := _fixture()
	_check(Rig.validate(data).is_empty(), "四隅の骨とずれがある動きの文書を受け付ける")
	var rest: Dictionary = Rig.sample(data, "", 0).parts[0]
	_check(rest.has("corner_transforms") and rest.get("corner_transforms", []).size() == 4,
		"四つの角を個別に動かす姿を返す")
	_check(_equal(Rig.corner_positions(rest, SIZE), [Vector2(11, 0), Vector2(19, 0),
		Vector2(21, 3), Vector2(11, 4)]), "骨を結び付けても基準姿勢は移動しない")
	var moving: Dictionary = Rig.sample(data, "idle", 0.5).parts[0]
	_check(_equal(Rig.corner_positions(moving, SIZE), [Vector2(11, 0), Vector2(21, 0),
		Vector2(23, 3), Vector2(11, 4)]), "固定辺を保ち自由側の二点が指定したベジェの進み方で動く")
	var far: Dictionary = Rig.sample(data, "idle", 0.5, "far").parts[0]
	_check(far.image == "flag_far.png" and _equal(Rig.corner_positions(far, SIZE * 2),
		[Vector2(11, 0), Vector2(29, 0), Vector2(33, 6), Vector2(11, 8)]),
		"奥向きの別寸法でも割合のずれを保つ")
	var rotated: Dictionary = Rig.sample(data, "walk", 1.0).parts[0]
	_check(_equal(Rig.corner_positions(rotated, SIZE), [Vector2(15, 0), Vector2(25, 4),
		Vector2(22, 6), Vector2(15, 4)]), "親の移動・骨の回転・基準姿勢の縦横比を正しく組み合わせる")
	Rig.sample(data, "idle", 0.85)
	_check(_equal(Rig.corner_positions(Rig.sample(data, "idle", 0.5).parts[0], SIZE),
		Rig.corner_positions(moving, SIZE)) and _equal(Rig.corner_positions(Rig.sample(data, "idle", 1).parts[0], SIZE),
		Rig.corner_positions(rest, SIZE)), "逆向きに時刻を戻し、繰り返しの境界でも同じ結果になる")
	var rigid := data.duplicate(true)
	rigid.parts[0].erase("corner_bones")
	rigid.parts[0].erase("corner_offsets")
	var flat: Dictionary = Rig.sample(rigid, "idle", 0.5).parts[0]
	_check(not flat.has("corner_transforms") and _equal(Rig.corner_positions(flat, SIZE),
		[Vector2(11, 0), Vector2(19, 0), Vector2(19, 4), Vector2(11, 4)]), "旧版の硬い絵は従来と同じ四角を保つ")
	rigid.parts[0].corner_bones = ["", "", "", ""]
	rigid.parts[0].corner_offsets = [[0, 0], [0, 0], [0, 0], [0, 0]]
	_check(Rig.sample(rigid, "idle", 0.5).parts[0] == flat, "全部既定値なら元と同じ出力")
	rigid.parts[0].corner_offsets[0] = [0.125, 0.5]
	var shifted: Dictionary = Rig.sample(rigid, "", 0).parts[0]
	_check(_equal(Rig.corner_positions(shifted, SIZE), [Vector2(12, 2), Vector2(19, 0),
		Vector2(19, 4), Vector2(11, 4)]), "骨を選ばなくても角を動かせる")
	rigid = data.duplicate(true)
	rigid.bones[0].scale_x = 0
	var collapsed: Dictionary = Rig.sample(rigid, "idle", 0.5).parts[0]
	_check(_equal(Rig.corner_positions(collapsed, SIZE), Rig.corner_positions(rest, SIZE)),
		"基準姿勢の幅がゼロの骨は普通の画像位置に戻る")

	var path := "user://四隅-%s.json" % OS.get_process_id()
	_check(Rig.save_file(path, data) == OK, "四隅を指定した文書を保存できる")
	var reopened := Rig.load_file(path)
	_check(not reopened.is_empty() and _equal(Rig.corner_positions(Rig.sample(reopened, "idle", 0.5).parts[0], SIZE),
		Rig.corner_positions(moving, SIZE)), "開き直しても同じ時刻の形を保つ")
	DirAccess.remove_absolute(path)

	var bad := data.duplicate(true)
	bad.parts[0].corner_bones[1] = "missing"
	_check(not Rig.validate(bad).is_empty(), "欠けた骨の指定を拒む")
	bad = data.duplicate(true)
	bad.parts[0].corner_offsets[1] = [NAN, 0]
	_check(not Rig.validate(bad).is_empty(), "有限でないずれを拒む")
	bad = data.duplicate(true)
	bad.parts[0].corner_bones.resize(3)
	_check(not Rig.validate(bad).is_empty(), "四隅に足りない指定を拒む")
	_finish()


# 丸め誤差を許し、四隅の順序も照合する。
func _equal(actual: PackedVector2Array, expected: Variant) -> bool:
	if actual.size() != expected.size():
		return false
	for i in actual.size():
		if not actual[i].is_equal_approx(expected[i]):
			return false
	return true


# 意図した数字の答えが手計算でわかる小さな旗を用意する。
func _fixture() -> Dictionary:
	return {
		"format": "vahren-motion", "version": 1, "name": "前後で動く旗",
		"bones": [
			{"id": "gust", "parent": "pole", "x": 8, "scale_x": 2, "scale_y": 0.5},
			{"id": "pole", "x": 10, "y": 3},
		],
		"parts": [
			{"id": "flag", "bone": "pole", "image": "flag.png", "image_far": "flag_far.png",
				"pivot": [1, 2], "x": 2, "y": -1, "corner_bones": ["", "gust", "gust", ""],
				"corner_offsets": [[0, 0], [0, 0], [0.25, -0.25], [0, 0]]},
		],
		"clips": {
			"idle": {"duration": 1, "loop": true, "tracks": {
				"gust": {"x": [[0, 8, "curve", [1.0 / 3.0, 0.0, 2.0 / 3.0, 1.0 / 3.0]], [1, 16]]},
			}},
			"walk": {"duration": 1, "tracks": {
				"pole": {"x": [[0, 10], [1, 14]]},
				"gust": {"rotation": [[0, 0], [1, 90]]},
			}},
		},
	}


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)


func _finish() -> void:
	print("四隅のピンの計算　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
