# 関節角度を決めたひじ・ひざで、通常の回転キーから再現した先端の位置を検査する。
# 最短距離は、片側を固定した円の上で幾何的に求めた位置と比較する。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const IK := preload("res://scripts/motion_ik.gd")
const EPSILON := 0.002

var passed := 0
var failed := 0


# 試験ごとの小さな腕または脚を使う。
func _initialize() -> void:
	for facing in ["near", "far"]:
		_check_bend("ひじ", -1, facing)
		_check_bend("ひざ", 1, facing)
	_check_fixed_shoulder()
	_check_fixed_elbow()
	_check_scaled_parent()
	_check_continuous_turns()
	_check_unrestricted()
	print("関節角度を守るIK：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 上の骨は長さ4、下の骨は長さ3。上・下の初期回転は0以外にする。
func _limb(joint: String) -> Dictionary:
	return {"format": "vahren-motion", "version": 1, "name": "関節角度の試験",
		"bones": [{"id": "root"}, {"id": "upper", "parent": "root", "rotation": 15.0},
			{"id": joint, "parent": "upper", "x": 4.0, "rotation": -10.0},
			{"id": "tip", "parent": joint, "x": 3.0}],
		"parts": [], "clips": {"idle": {"duration": 1.0, "tracks": {}}}}


# 編集で保存するのと同じ絶対ローカル回転のキーにして再生する。
func _tip(data: Dictionary, rotations: Dictionary, facing := "near") -> Vector2:
	var keyed := data.duplicate(true)
	for bone: String in rotations:
		keyed.clips.idle.tracks[bone] = {"rotation": [[0.0, rotations[bone]]]}
	return Rig.sample(keyed, "idle", 0.0, facing).bones.tip.origin


# 曲がる側が限られた腕と脚でも、合法な別解があれば同じ目標に届く。
func _check_bend(joint: String, direction: int, facing: String) -> void:
	var limb := _limb(joint)
	var upper_angle := float(-direction * 20)
	var joint_angle := float(direction * 70)
	var target := _tip(limb, {"upper": upper_angle, joint: joint_angle}, facing)
	limb.bones[1].merge({"limit_min_deg": -40.0, "limit_max_deg": 40.0})
	limb.bones[2].merge({"limit_min_deg": joint_angle - 15.0, "limit_max_deg": joint_angle + 15.0})
	var pose := Rig.sample(limb, "idle", 0.0, facing)
	for bend: int in [-1, 1]:
		var result := IK.solve(limb, pose, "tip", target, bend)
		var label := "%s・%s・曲げ方向%d" % [joint, facing, bend]
		_check(result.ok and result.reachable, label + "で合法な解が目標に届く")
		if result.ok:
			_check(absf(result.rotations[joint] - joint_angle) < EPSILON
				and absf(result.rotations.upper - upper_angle) < EPSILON,
				label + "で逆曲げを避ける")
			_check(_tip(limb, result.rotations, facing).distance_to(target) < EPSILON,
				label + "を通常のキーで再生できる")


# 固定した肩から先は、ひじを中心とする円の目標に近い点まで動かせる。
func _check_fixed_shoulder() -> void:
	var limb := _limb("elbow")
	limb.bones[1].merge({"limit_min_deg": 0.0, "limit_max_deg": 0.0})
	limb.bones[2].merge({"limit_min_deg": 20.0, "limit_max_deg": 130.0})
	var target := Vector2(2.0, 6.0)
	var elbow := Vector2(4.0, 0.0)
	var closest := elbow + (target - elbow).normalized() * 3.0
	var result := IK.solve(limb, Rig.sample(limb, "", 0), "tip", target, -1)
	_check(result.ok and not result.reachable, "長さだけなら届く目標も、肩を固定すると到達不能")
	if result.ok:
		_check(absf(result.rotations.upper) < EPSILON and result.tip.distance_to(closest) < EPSILON
			and _tip(limb, result.rotations).distance_to(closest) < EPSILON,
			"固定した肩と制限内のひじで目標に一番近い位置へ向く")


# ひざの角度が固定なら、脚全体を回して目標と同じ方向へ足先を寄せる。
func _check_fixed_elbow() -> void:
	var limb := _limb("knee")
	limb.bones[2].merge({"limit_min_deg": 90.0, "limit_max_deg": 90.0})
	var target := Vector2(-8.0, 6.0)
	var closest := target.normalized() * 5.0
	var result := IK.solve(limb, Rig.sample(limb, "", 0), "tip", target, 1)
	_check(result.ok and not result.reachable, "ひざを直角に保つと遠い目標に届かない")
	if result.ok:
		_check(absf(result.rotations.knee - 90.0) < EPSILON and result.tip.distance_to(closest) < EPSILON
			and _tip(limb, result.rotations).distance_to(closest) < EPSILON,
			"角度を保ち、肩に相当する骨の回転で一番近い位置まで寄せる")


# 拡大・反転した親の下では円が楕円に映る。楕円の外向きの垂線上に目標を置く。
func _check_scaled_parent() -> void:
	var limb := _limb("elbow")
	limb.bones[0].merge({"x": 7.0, "y": -3.0, "rotation": 25.0, "scale_x": -2.0, "scale_y": 0.6})
	limb.bones[1].merge({"limit_min_deg": 310.0, "limit_max_deg": 485.0})
	limb.bones[2].merge({"limit_min_deg": 450.0, "limit_max_deg": 450.0})
	var pose := Rig.sample(limb, "", 0)
	var parent: Transform2D = pose.bones.root
	var local_tip := Vector2(4.0, 3.0).rotated(deg_to_rad(30.0))
	var closest := parent * local_tip
	var tangent := parent.basis_xform(local_tip.orthogonal())
	var normal := tangent.orthogonal().normalized()
	normal *= signf(normal.dot(closest - parent.origin))
	var target := closest + normal * 4.0
	var result := IK.solve(limb, pose, "tip", target, 1)
	_check(result.ok and not result.reachable, "縦横の拡大が違う親の下でも楕円の外の点には届かない")
	if result.ok:
		_check(result.tip.distance_to(closest) < EPSILON and _tip(limb, result.rotations).distance_to(closest) < EPSILON,
			"拡大と反転を含む画面上の距離で最も近い位置まで寄せる")
		_check(absf(result.rotations.upper - 390.0) < EPSILON and absf(result.rotations.elbow - 450.0) < EPSILON,
			"一周を越えた可動域でも範囲内の回転キーで姿勢を表す")


# 同じ姿勢を複数の値で表せる場合、直前のキーから一周以上飛ばさない。
func _check_continuous_turns() -> void:
	var limb := _limb("elbow")
	limb.bones[1].merge({"rotation": 719.0, "limit_min_deg": -720.0, "limit_max_deg": 720.0}, true)
	limb.bones[2].merge({"rotation": 90.0, "limit_min_deg": 90.0, "limit_max_deg": 90.0}, true)
	var pose := Rig.sample(limb, "", 0)
	pose.local_rotations = {"upper": 719.0, "elbow": 90.0}
	var result := IK.solve(limb, pose, "tip", Vector2(8.0, 6.0), 1)
	_check(result.ok and not result.reachable and result.tip.distance_to(Vector2(4.0, 3.0)) < EPSILON,
		"複数周の可動域で同じ最短距離の姿勢に寄る")
	if result.ok:
		_check(absf(result.rotations.upper - 720.0) < EPSILON,
			"719度から1度先の720度を記録し、補間で余分に回転させない")


# 範囲のない旧作品では、上下どちらの曲げ方でも従来どおり同じ目標に着く。
func _check_unrestricted() -> void:
	var limb := _limb("elbow")
	var pose := Rig.sample(limb, "", 0)
	var target := Vector2(5.0, 0.0)
	for bend: int in [-1, 1]:
		var result := IK.solve(limb, pose, "tip", target, bend)
		_check(result.ok and result.reachable and _tip(limb, result.rotations).distance_to(target) < EPSILON
			and result.rotations.upper * bend > 0.0, "制限のない旧作品の曲げ方向%dを保つ" % bend)


# 一つの失敗で止めずに、壊れた条件を全部報告する。
func _check(condition: bool, caption: String) -> void:
	passed += int(condition)
	failed += int(not condition)
	if not condition:
		print("NG ", caption)
