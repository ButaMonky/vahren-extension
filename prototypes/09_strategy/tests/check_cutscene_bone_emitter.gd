# 骨に付けた発生器の過去の位置、初期化前の描画、設定の検査を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const IK := preload("res://scripts/motion_ik.gd")
var _pass := 0
var _fail := 0


func _initialize() -> void:
	_validation()
	_movement()
	_inverse_kinematics()
	print("骨から出る粒　成功 %d、失敗 %d" % [_pass, _fail])
	quit(int(_fail > 0))


func _validation() -> void:
	var shot := _shot()
	_check(Cuts.validate(shot).is_empty(), "粒子に立ち絵と骨の名前を設定できる")
	var no_loader: Dictionary = Cuts.sample(shot, 0.5).particles[0]
	_check(Cuts.particle_points(no_loader).is_empty(), "素材を解決できない間は、別の座標に粒を出さない")
	var emitter: Dictionary = shot.tracks[1]
	for bad: Variant in [
			{"portrait":"torch", "bone":"", "offset":[0,0]}, {"portrait":"", "bone":"tip", "offset":[0,0]},
			{"portrait":"torch", "bone":"tip", "offset":[INF,0]}, {"portrait":"torch", "bone":"tip", "offset":["0",0]},
			["torch","tip"], {"portrait":"torch", "bone":"tip"}]:
		emitter.bone_emitter = bad
		_check(not Cuts.validate(shot).is_empty(), "型と範囲が正しい参照だけを保存")
	emitter.bone_emitter = {"portrait":"torch","bone":"tip","offset":[3,2]}
	for space in ["screen", "battle"]:
		emitter.space = space
		if space == "battle":
			emitter.anchor = {"cell":[4,4]}
		_check(not Cuts.validate(shot).is_empty(), "立ち絵の骨を別の座標の基準と重ねない")
		emitter.erase("anchor")
	emitter.erase("space")
	shot.tracks[0].bone_emitter = emitter.bone_emitter
	_check(not Cuts.validate(shot).is_empty(), "粒子以外の帯には骨発生器を設定できない")
	shot.tracks[0].erase("bone_emitter")
	_check(not Cuts.split_track(shot, 0, 0.5, "right").problem.is_empty(), "参照元の帯を分けて参照を切らない")


func _shot() -> Dictionary:
	var pose := {"x":330.0, "y":410.0, "scale":3.0, "rotation":24.0}
	var portrait := {"id":"torch", "kind":"portrait", "start":0.0, "end":2.0, "source":"torch.json",
		"properties":pose, "keys":{"x":[[0.0,330.0],[1.0,700.0]], "facing":[[0.0,"near"],[0.3,"far"]],
			"clip":[[0.0,"idle"],[0.25,"lift"]]}}
	var emitter := Cuts.EMITTER_DEFAULT.merged({"rate":2,"angle":90.0,"spread":0.0,"speed":40.0,
		"gravity":0.0,"lifetime":1.0}, true)
	var particle := {"id":"mist","kind":"particle","start":0.0,"end":2.0,"emitter":emitter,
		"bone_emitter":{"portrait":"torch", "bone":"tip", "offset":[3,2]}}
	return {"duration":2.0,"tracks":[portrait,particle]}


# 親子、別の向き、角度と倍率のある立ち絵の出生位置を、実際の姿勢と照合する。
func _movement() -> void:
	var shot := _shot()
	var rig := _rig()
	var origins := Cuts.bone_origins(func(_path: String) -> Dictionary: return rig)
	var first := Cuts.sample(shot, 0.24, true, origins).particles[0] as Dictionary
	var points := Cuts.particle_points(first)
	_check(points.size() == 1 and _near(points, 0, _expected(shot.tracks[0], rig, 0.0) + Vector2(9.6, 0)),
		"最初の粒は出生時の手前向きの骨に付く")
	var next: Dictionary = Cuts.sample(shot, 0.64, true, origins).particles[0]
	points = Cuts.particle_points(next)
	_check(points.size() == 2 and _near(points, 0, _expected(shot.tracks[0], rig, 0.0) + Vector2(25.6, 0))
		and _near(points, 1, _expected(shot.tracks[0], rig, 0.5) + Vector2(5.6, 0)),
		"新しい粒は跳ね上げた奥向きの骨、既に出た粒は元の位置から進む")
	_check(is_same(first.bone_origin, next.bone_origin) and next.bone_origin.points.size() == 2,
		"同じ素材と帯では同じ出生位置のキャッシュを使う")
	Cuts.particle_points(Cuts.sample(shot, 1.7, true, origins).particles[0])
	_check(Cuts.particle_points(Cuts.sample(shot, 0.64, true, origins).particles[0]) == points,
		"再生位置を後ろから戻しても全粒の位置と透明度が一致")
	var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(roundtrip).is_empty()
		and Cuts.particle_points(Cuts.sample(roundtrip, 0.64, true, origins).particles[0]) == points,
		"JSONの再読込後も発生位置に同じ二つの姿勢を使う")
	shot.tracks[0].properties.y += 20.0
	var edited: Dictionary = Cuts.sample(shot, 0.64, true, origins).particles[0]
	_check(not is_same(edited.bone_origin, next.bone_origin)
		and _near(Cuts.particle_points(edited), 1, Vector2(points[1].x, points[1].y + 20.0)),
		"停止中に立ち絵を調整した時は出生位置のキャッシュも更新")
	shot.tracks[0].properties.y -= 20.0
	var child: Dictionary = shot.tracks[1].duplicate(true)
	child.id = "ash"
	child.erase("bone_emitter")
	child.followup = {"parent":"mist", "on":"death", "count":1}
	child.emitter.speed = 0.0
	shot.tracks.append(child)
	var frames: Array = Cuts.sample(shot, 1.1, true, origins).particles
	_check(_near(Cuts.particle_points(frames[1]), 0, _expected(shot.tracks[0], rig, 0.0) + Vector2(40.0, 0)),
		"骨に付けた元粒が消えた場所から子粒が生まれる")
	shot.tracks[0].start = 0.3
	frames = Cuts.sample(shot, 0.4, true, origins).particles
	_check(Cuts.particle_points(frames[0]).is_empty(), "立ち絵の帯が始まる前の粒は出さない")
	rig.bones.pop_back()
	frames = Cuts.sample(shot, 0.65, true, origins).particles
	_check(Cuts.particle_points(frames[0]).is_empty() and Cuts.particle_points(frames[1]).is_empty(),
		"骨を削除するとキャッシュからも元粒と子粒が出なくなる")
	var message := Cuts.BoneEmitters.binding_problem(shot, shot.tracks[1], func(_path: String) -> Dictionary: return rig)
	_check("mist" in message and "torch" in message and "tip" in message, "参照先の帯と消えた骨を表示する")


func _inverse_kinematics() -> void:
	var rig := _rig()
	var rest := Rig.sample(rig, "idle", 0.0, "near")
	var solved := IK.solve(rig, rest, "tip", Vector2(20, 10), -1)
	if not _check(solved.ok and solved.reachable, "現存するIKで先端を狙う角度を計算"):
		return
	for id: String in solved.rotations:
		rig.clips.lift.tracks[id] = {"rotation":[[0.0, solved.rotations[id]]]}
	var actual: Transform2D = Rig.sample(rig, "lift", 0.42, "near").bones.tip
	var direct := Rig.sample_bone_transform(Rig.prepare_bone_transform(rig, "lift", Rig.bone_chain(rig, "tip")), 0.42)
	var far: Transform2D = Rig.sample(rig, "lift", 0.42, "far").bones.tip
	_check(actual == direct and far.is_equal_approx(direct)
		and direct.origin.distance_to(solved.tip) < 0.001,
		"IKから作ったキーは姿勢全体と単独の骨で一致し、手前・奥を切り替えても軸は同じ")
	var extended := _rig()
	extended.bones[0].scale_x = 1.5
	extended.bones[0].scale_y = 0.3
	var prepared := Rig.prepare_bone_transform(extended, "lift", Rig.bone_chain(extended, "tip"))
	_check(Rig.sample_bone_transform(prepared, 0.22) == Rig.sample(extended, "lift", 0.22, "far").bones.tip, "親骨の縦横の倍率も実際の描画と一致")


func _rig() -> Dictionary:
	return {"bones":[{"id":"root", "x":0.0, "y":0.0, "rotation":0.0},
		{"id":"arm", "parent":"root", "x":14.0, "y":0.0, "rotation":0.0},
		{"id":"tip", "parent":"arm", "x":13.0, "y":0.0}],
		"parts":[],
		"clips":{"idle":{"duration":1.0, "loop":true}, "lift":{"duration":1.0, "loop":false,
			"tracks":{"root":{"rotation":[[0.0,0.0],[1.0,-100.0]]}}}}}


func _expected(track: Dictionary, rig: Dictionary, birth: float) -> Vector2:
	var switched := birth >= 0.25
	var mode := "far" if birth >= 0.3 else "near"
	var sampled: Transform2D = Rig.sample(rig, "lift" if switched else "idle", birth - 0.25 if switched else birth, mode).bones.tip
	var origin := Vector2(lerpf(330.0, 700.0, clampf(birth, 0.0, 1.0)), track.properties.y)
	var stage := Transform2D(deg_to_rad(24.0), Vector2(3.0, 3.0), 0.0, origin)
	return stage * (sampled * Vector2(3, 2))


func _near(points: PackedVector3Array, index: int, at: Vector2) -> bool:
	return index < points.size() and Vector2(points[index].x, points[index].y).distance_to(at) < 0.002


func _check(ok: bool, label: String) -> bool:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("NG " + label)
	return ok
