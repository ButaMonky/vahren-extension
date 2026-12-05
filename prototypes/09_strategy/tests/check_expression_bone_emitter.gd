# 表情を重ねた骨の変換を、粒の出生位置と通常の立ち絵で比べる。
extends "res://tests/check_cutscene_bone_emitter.gd"


func _initialize() -> void:
	var shot := _shot()
	var actor: Dictionary = shot.tracks[0]
	actor.expression_parameters = [{"id": "cheek", "name": "頬"}, {"id": "brow", "name": "眉"}]
	actor.properties.merge({"expression_motion": "main_face", "expression_progress": 100.0,
		"blink_motion": "blink", "blink_progress": 50.0, "face_cheek_motion": "cheek",
		"face_brow_motion": "brow", "face_brow_progress": 60.0}, true)
	actor.keys.face_cheek_progress = [[0.0, 0.0, "in"], [1.0, 100.0]]
	actor.keys.face_brow_motion = [[0.0, "brow"], [1.0, ""]]
	var rig := _rig()
	rig.clips.merge({
		"main_face": {"duration": 1.0, "tracks": {"arm": {"rotation": [[0.0, 0.0], [1.0, 15.0]]}}},
		"blink": {"duration": 1.0, "tracks": {"tip": {"scale_y": [[0.0, 1.0], [1.0, 0.15]]}}},
		"cheek": {"duration": 1.0, "tracks": {"tip": {"x": [[0.0, 13.0], [1.0, 66.0]]}}},
		"brow": {"duration": 1.0, "tracks": {"tip": {"x": [[0.0, 13.0], [1.0, 50.0]],
			"y": [[0.0, 0.0], [1.0, -30.0]]}}},
	})
	var origins := Cuts.bone_origins(func(_path: String) -> Dictionary: return rig)
	_check(Cuts.validate(shot).is_empty(), "表情付きの骨と粒を同じ作品で指定")
	var frame: Dictionary = Cuts.sample(shot, 0.64, true, origins).particles[0]
	var series: RefCounted = frame.bone_origin
	var initial := Cuts.particle_points(frame)
	_check(initial.size() == 2 and _near(initial, 0, _drawn_point(shot, rig, 0.0) + Vector2(25.6, 0)),
		"最初の粒は、以前の向きと表情で出た位置から進む")
	_check(_near(initial, 1, _drawn_point(shot, rig, 0.5) + Vector2(5.6, 0)),
		"次の粒は体の動き、旧表情、名前付き表情、親子の回転と骨内オフセットを反映")
	var far_future: Dictionary = Cuts.sample(shot, 1.24, true, origins).particles[0]
	_check(_near(Cuts.particle_points(far_future), 1, _drawn_point(shot, rig, 1.0) + Vector2(9.6, 0)),
		"表情に使う動きを途中で解除しても描画と一致")
	_check(Cuts.particle_points(Cuts.sample(shot, 0.64, true, origins).particles[0]) == initial,
		"巻き戻したときは出生位置が一致")
	actor.expression_parameters.reverse()
	var reordered: Dictionary = Cuts.sample(shot, 0.64, true, origins).particles[0]
	var reordered_points := Cuts.particle_points(reordered)
	_check(not is_same(series, reordered.bone_origin) and reordered_points != initial
		and _near(reordered_points, 1, _drawn_point(shot, rig, 0.5) + Vector2(5.6, 0)),
		"重ねる順番を変えると既に計算した出生位置を更新")
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.particle_points(Cuts.sample(reloaded, 0.64, true, origins).particles[0]) == reordered_points,
		"再読込した作品で同じ出生位置")
	print("表情の骨から出る粒　成功 %d、失敗 %d" % [_pass, _fail])
	quit(int(_fail > 0))


# 実際の立ち絵と同じ姿勢の計算を行い、骨のローカル座標を舞台座標へ移す。
func _drawn_point(shot: Dictionary, rig: Dictionary, birth: float) -> Vector2:
	var frame: Dictionary = Cuts.sample(shot, birth).portraits[0]
	var pose: Dictionary = frame.pose
	var face := {"clip": pose.expression_motion, "progress": pose.expression_progress}
	var bone: Transform2D = Rig.sample(rig, pose.clip, pose.get("clip_offset", frame.offset),
		pose.facing, null, pose.expression, pose.mouth, true, face, Cuts.expression_axes(pose)).bones.tip
	var stage := Transform2D(deg_to_rad(pose.rotation), Vector2.ONE * pose.scale, 0.0, Vector2(pose.x, pose.y))
	return stage * (bone * Vector2(3, 2))
