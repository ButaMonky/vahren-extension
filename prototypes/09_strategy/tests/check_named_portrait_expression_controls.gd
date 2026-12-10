# 作者が名前を付けた表情の動きを、既存の立ち絵の骨とタイムラインで確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")

var passed := 0
var failed := 0


# 旧形式、追加した軸と値の範囲、同じ骨に重ねる順序をそれぞれ検査する。
func _initialize() -> void:
	var shot := _shot()
	var legacy := shot.duplicate(true)
	var old_track: Dictionary = legacy.tracks[0]
	old_track.erase("expression_parameters")
	old_track.keys.clear()
	_check(Cuts.validate(legacy).is_empty() and Cuts.expression_axes(Cuts.sample(legacy, 1.0).portraits[0].pose).size() == 1,
		"旧式の視線がそのまま使える")
	var problem := Cuts.validate(shot)
	if _check(problem.is_empty(), "任意名の二つの軸とキーを受け付ける " + problem):
		_check_pose(shot)
		var copied: Dictionary = JSON.parse_string(JSON.stringify(shot))
		_check(Cuts.validate(copied).is_empty() and _axes(copied, 1.0) == _axes(shot, 1.0),
			"保存したデータを読んでも順番と時刻が等しい")
		_check_invalid(shot)
	print("作者が名前を付けた表情　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 宣言順をID順と逆にして、初期値のないクリップにもキーだけを設定する。
func _shot() -> Dictionary:
	return {"duration": 2.0, "tracks": [{"id": "actor", "kind": "portrait", "source": "actor.json",
		"start": 0.0, "end": 2.0, "properties": {"clip": "body", "gaze_motion": "gaze", "gaze_progress": 50.0},
		"expression_parameters": [{"id": "z_brow", "name": "左眉を上げる"}, {"id": "a_cheek", "name": "頬を膨らます"}],
		"keys": {"face_z_brow_motion": [[0.0, "brow", "step"], [1.5, "", "step"]],
			"face_z_brow_progress": [[0.0, 0.0], [2.0, 100.0]],
			"face_a_cheek_motion": [[0.5, "cheek", "step"]],
			"face_a_cheek_progress": [[0.0, 0.0, "in"], [2.0, 100.0]]}}]}


# GDScriptで読んだ値だけでなく、二つの動きが本当に立ち絵の骨に届くことを検査する。
func _check_pose(shot: Dictionary) -> void:
	var track: Dictionary = shot.tracks[0]
	var channels := Cuts.channels_for(track)
	_check(channels.get("face_z_brow_motion") == "" and channels.get("face_a_cheek_progress") == 0.0,
		"作者用のチャンネルに既定値がある")
	var middle := _axes(shot, 1.0)
	_check(middle.size() == 3 and middle[0].clip == "gaze" and middle[1].clip == "brow" and middle[2].clip == "cheek",
		"視線、左眉、頬の宣言順を維持")
	if middle.size() == 3:
		_check(is_equal_approx(middle[1].progress, 50.0) and middle[2].progress > 0.0 and middle[2].progress < 50.0,
			"軸ごとにイージングを変えられる")
	var rig := {"bones": [{"id": "body"}, {"id": "eye", "parent": "body"}, {"id": "face", "parent": "body"}],
		"clips": {"body": {"duration": 2.0, "tracks": {"body": {"x": [[0.0, 0.0], [2.0, 20.0]]}}},
		"gaze": {"duration": 1.0, "tracks": {"eye": {"x": [[0.0, 0.0], [1.0, 8.0]]}}},
		"brow": {"duration": 1.0, "tracks": {"face": {"y": [[0.0, 0.0], [1.0, -6.0]]}}},
		"cheek": {"duration": 1.0, "tracks": {"face": {"scale_x": [[0.0, 1.0], [1.0, 2.0]]}}}}}
	var bones: Dictionary = Rig.sample(rig, "body", 1.0, "near", null, "", "", true, {}, middle).bones
	_check(bones.eye.origin.is_equal_approx(Vector2(14.0, 0.0))
		and bones.face.origin.is_equal_approx(Vector2(10.0, -3.0)) and bones.face.x.x > 1.0,
		"視線と体を残しながら、同じ骨の位置と横倍率を別々に動かす")
	var late := _axes(shot, 1.75)
	var earlier := _axes(shot, 0.25)
	_check(late.size() == 2 and late[1].clip == "cheek" and earlier.size() == 2 and earlier[1].clip == "brow",
		"前後に再生位置を移すと、クリップの切替も元の時刻に戻る")


# 立ち絵以外や、重複、未定義のチャンネル、範囲外の値の保存を防ぐ。
func _check_invalid(shot: Dictionary) -> void:
	for example: Dictionary in [
		{"expression_parameters": "眉"},
		{"expression_parameters": ["眉"]},
		{"expression_parameters": [{"id": "眉!", "name": "眉"}]},
		{"expression_parameters": [{"id": "a", "name": "   "}]},
		{"expression_parameters": [{"id": "a", "name": "眉"}, {"id": "a", "name": "頬"}]},
		{"expression_parameters": [{"id": "a", "name": "眉"}, {"id": "b", "name": "眉"}]},
		{"expression_parameters": [{"id": "a", "name": "Brow"}, {"id": "b", "name": "brow"}], "keys": {}},
		{"expression_parameters": [{"id": "a", "name": "眉".repeat(33)}], "keys": {}},
		{"expression_parameters": [{"id": "1brow", "name": "眉"}], "keys": {}},
		{"expression_parameters": [], "kind": "background", "properties": {}, "keys": {}},
		{"properties": {"face_absent_motion": "brow"}},
		{"properties": {"face_z_brow_motion": 1}},
		{"properties": {"face_z_brow_progress": -1.0}},
		{"keys": {"face_z_brow_progress": [[0.0, 101.0]]}},
		{"keys": {"face_z_brow_motion": [[0.0, 0.1]]}},
	]:
		var invalid := shot.duplicate(true)
		if example.has("expression_parameters"):
			invalid.tracks[0].keys.clear()
		invalid.tracks[0].merge(example, true)
		_check(not Cuts.validate(invalid).is_empty(), "無効な表情の指定を拒否 " + str(example))
	var too_many := shot.duplicate(true)
	for index in 11:
		too_many.tracks[0].expression_parameters.append({"id": "axis_%d" % index, "name": "軸%d" % index})
	_check(not Cuts.validate(too_many).is_empty(), "定義は12本まで")
	too_many.tracks[0].expression_parameters.pop_back()
	_check(Cuts.validate(too_many).is_empty(), "上限の12本を保存できる")


# タイムラインが渡す立ち絵を描画と同じ順序で評価する。
func _axes(shot: Dictionary, time: float) -> Array[Dictionary]:
	return Cuts.expression_axes(Cuts.sample(shot, time).portraits[0].pose)


# 確認項目ごとに結果を記録する。
func _check(condition: bool, caption: String) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", caption)
	return condition
