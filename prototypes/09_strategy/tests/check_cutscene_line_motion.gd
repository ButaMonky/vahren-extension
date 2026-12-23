# #1173：台詞に合わせた話し手の動きの計算。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	var rig := Rig.load_file(SAMPLE)
	var clips: Dictionary = rig.clips
	var shot := {"duration": 8.0, "tracks": [
		{"id": "p1", "kind": "portrait", "start": 0.0, "end": 8.0, "source": SAMPLE, "properties": {"clip": "idle"}},
		{"id": "t1", "kind": "text", "start": 1.0, "end": 4.0, "speaker": "灯", "properties": {"text": "一"},
			"line_motion": {"portrait": "p1", "clip": "spear"}},
		{"id": "t2", "kind": "text", "start": 5.0, "end": 8.0, "speaker": "灯", "properties": {"text": "二"},
			"line_motion": {"portrait": "p1", "clip": "walk"}}]}
	check(Cuts.validate(shot).is_empty(), "項目を持つ場面が検査を通る：%s" % Cuts.validate(shot))
	check(near(motion(shot, 1.0), "spear", 0.0), "0秒から始まる")
	check(near(motion(shot, 1.4), "spear", 0.4), "途中の秒数")
	check(motion(shot, 4.5).is_empty(), "台詞が消えたら動きも終わる")
	check(near(motion(shot, 5.2), "walk", 0.2), "2つ目の台詞は最初から")
	check(near(motion(shot, 1.4), "spear", 0.4), "戻っても同じ")
	var axes := drivers(shot, 1.39, clips)
	check(axes.size() == 1 and axes[0].clip == "spear" and is_equal_approx(axes[0].progress, 0.39 / 0.78 * 100.0), "動きを重ねる割合")
	check(bones(rig, shot, 1.39) != base_bones(rig, shot, 1.39), "途中の姿勢が変わる")
	check(drivers(shot, 1.9, clips).is_empty() and bones(rig, shot, 1.9) == base_bones(rig, shot, 1.9), "長さの後は元の姿勢")
	check(drivers(shot, 5.5, clips).size() == 1 and drivers(shot, 6.0, clips).is_empty(), "くり返す動きも1回だけ")

	# クリック待ちで台本の時刻が止まっていても、経過秒で動く。
	var state := Clock.State.new()
	var stops: Array[float] = [1.0]
	Clock.advance(state, stops, 8.0, 1.0)
	Clock.advance(state, stops, 8.0, 0.4)
	var clock := {"e": state.e, "stops": stops, "waits": state.waits}
	var held := Cuts.sample(shot, state.t, true, null, clock)
	check(is_equal_approx(state.t, 1.0) and is_equal_approx(held.portraits[0].pose.line_motion.seconds, 0.4),
		"クリック待ちの間も進む：%s" % str(held.portraits[0].pose.get("line_motion")))

	# 本番で目印へ飛んで戻った後（e に差が残る）でも、台詞の出だしから数える。
	var back := Clock.State.new()
	back.duration = 8.0
	Clock.advance(back, stops, 8.0, 1.0)
	Clock.advance(back, stops, 8.0, 5.0)
	Clock.jump(back, stops, 0.5)
	Clock.advance(back, stops, 8.0, 0.5)
	Clock.advance(back, stops, 8.0, 0.3)
	var jumped := {"e": back.e, "stops": stops, "waits": back.waits, "scene_time": back.t}
	var again := Cuts.sample(shot, back.t, true, null, jumped)
	check(is_equal_approx(again.portraits[0].pose.line_motion.seconds, 0.3),
		"戻った後も0秒から数える：%s" % str(again.portraits[0].pose.get("line_motion")))

	var overlap: Dictionary = shot.duplicate(true)
	overlap.tracks[2].start = 2.0
	overlap.tracks.reverse()
	check(near(motion(overlap, 2.5), "walk", 0.5), "重なったら後から出た台詞が勝つ")

	var split: Dictionary = shot.duplicate(true)
	split.tracks[0].end = 1.2
	split.tracks[0].split_group = "p1"
	var right: Dictionary = split.tracks[0].duplicate(true)
	right.merge({"id": "p1b", "start": 1.2, "end": 8.0, "source_in": 1.2}, true)
	split.tracks.append(right)
	check(near(motion(split, 1.4), "spear", 0.4), "分割した右側の帯にも効く")

	var old: Dictionary = shot.duplicate(true)
	old.tracks[1].erase("line_motion")
	old.tracks[2].erase("line_motion")
	check(motion(old, 1.4).is_empty() and Cuts.sample(old, 1.4).portraits[0].pose.keys().size()
		== Cuts.sample(shot, 1.4).portraits[0].pose.keys().size() - 1, "項目が無い場面の姿は変わらない")
	var lost: Dictionary = shot.duplicate(true)
	lost.tracks[1].line_motion.clip = "無い動き"
	check(Cuts.validate(lost).is_empty() and drivers(lost, 1.4, clips).is_empty(), "無い動きは動きなしで進む")
	lost.tracks[1].line_motion = {"portrait": "消した", "clip": "spear"}
	check(Cuts.validate(lost).is_empty() and motion(lost, 1.4).is_empty(), "無い立ち絵は動きなしで進む")
	lost.tracks[1].line_motion = {"portrait": "p1"}
	check(not Cuts.validate(lost).is_empty(), "動きが文字でないと理由を返す")
	lost.tracks[1].line_motion = "spear"
	check(not Cuts.validate(lost).is_empty(), "辞書でないと理由を返す")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	check(loaded.tracks[1].line_motion == shot.tracks[1].line_motion and near(motion(loaded, 1.4), "spear", 0.4), "保存して読み直しても同じ")
	print("話し手の動きの計算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func motion(shot: Dictionary, at: float) -> Dictionary:
	for frame: Dictionary in Cuts.sample(shot, at).portraits:
		if frame.pose.has("line_motion"):
			return frame.pose.line_motion
	return {}


func near(found: Dictionary, clip: String, seconds: float) -> bool:
	return found.get("clip") == clip and is_equal_approx(float(found.get("seconds", -1.0)), seconds)


func drivers(shot: Dictionary, at: float, clips: Dictionary) -> Array[Dictionary]:
	return Cuts.expression_axes(Cuts.sample(shot, at).portraits[0].pose, clips)


func bones(rig: Dictionary, shot: Dictionary, at: float) -> String:
	return str(Rig.sample(rig, "idle", at, "near", null, "", "", true, {}, drivers(shot, at, rig.clips)).parts.map(
		func(part: Dictionary) -> Transform2D: return part.transform))


func base_bones(rig: Dictionary, shot: Dictionary, at: float) -> String:
	return str(Rig.sample(rig, "idle", at).parts.map(func(part: Dictionary) -> Transform2D: return part.transform))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
