# 帯を分割し、元の時間で評価した曲線と下見が変わらないことを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	var api: Variant = Cuts
	if not _check(api.has_method("split_track"), "帯を再生位置で分割する操作がある"):
		_finish()
		return
	_curves(api)
	_captions(api)
	_audio(api)
	_composition_trim(api)
	_decimal_boundaries(api)
	_phases(api)
	_finish()


func _curves(api: Variant) -> void:
	var portrait := _track("actor", "portrait")
	portrait.properties = {"x":110.0}
	portrait.keys = {"x":[[0.0, 110.0, "curve", [0.2, 0.01, 0.75, 0.93]], [4.0, 400.0]],
		"y":[[0.0, 320.0, "in"], [3.0, 540.0]], "mask_width":[[0.0, 70.0, "out"], [4.0, 220.0]]}
	portrait.mask = {"kind":"ellipse", "x":20.0, "width":70.0}
	var shot := _shot(portrait)
	var saved := shot.duplicate(true)
	for at: float in [0.5, 1.0, 5.0, 5.5]:
		var denied: Dictionary = api.split_track(shot, 0, at, "actor_tail")
		_check(not denied.problem.is_empty() and shot == saved, "帯の内側でない時刻 %.1f 秒では作品を変えない" % at)
	var duplicate_id: Dictionary = api.split_track(shot, 0, 3.0, "actor")
	_check(not duplicate_id.problem.is_empty() and shot == saved, "使用中のIDでは分割しない")
	var invalid_index: Dictionary = api.split_track(shot, -1, 3.0, "actor_tail")
	_check(not invalid_index.problem.is_empty(), "帯が選ばれていなければ分割しない")
	var divided: Dictionary = api.split_track(shot, 0, 3.0, "actor_tail")
	if not _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty()
			and divided.shot.tracks.size() == 2, "曲線とマスクのある帯を二つに分割できる"):
		return
	var left: Dictionary = divided.shot.tracks[0]
	var right: Dictionary = divided.shot.tracks[1]
	_check(left.id == "actor" and right.id == "actor_tail" and left.end == 3.0 and right.start == 3.0
		and left.keys == portrait.keys and right.keys == portrait.keys and Cuts.key_origin(right) == 1.0
		and shot == saved, "元の帯と曲線を保ち、後ろの帯は元の2秒目から曲線を読む")
	_check(_same_portrait(shot, divided.shot, [1.0, 2.1, 2.999, 3.0, 3.125, 4.01, 4.99, 5.0]),
		"二つの位置曲線とマスクの幅は分割点の前後でも一致する")
	var cut: Array = Cuts.sample(divided.shot, 3.0).portraits
	_check(cut.size() == 1 and cut[0].id == "actor_tail", "分割点の時刻には後ろの帯だけが描かれる")
	var repeated: Dictionary = api.split_track(divided.shot, 1, 4.0, "actor_end")
	if _check(repeated.problem.is_empty() and repeated.shot.tracks.size() == 3
			and Cuts.validate(repeated.shot).is_empty(), "分割済みの帯をさらに分割できる"):
		var reopened: Dictionary = JSON.parse_string(JSON.stringify(repeated.shot))
		_check(Cuts.validate(reopened).is_empty() and _same_portrait(shot, reopened, [4.5, 4.0, 3.0, 2.25, 4.5]),
			"保存後も二つの分割点を前後に行き来して同じ値を再現する")


func _same_portrait(a: Dictionary, b: Dictionary, times: Array) -> bool:
	for time: float in times:
		var original: Array = Cuts.sample(a, time).portraits
		var edited: Array = Cuts.sample(b, time).portraits
		if original.size() != edited.size():
			return false
		if not original.is_empty() and (original[0].pose != edited[0].pose or original[0].mask != edited[0].mask):
			return false
	return true


func _captions(api: Variant) -> void:
	var track := _track("line", "text")
	track.properties = {"text":"最初", "x": 100.0}
	track.keys = {"x":[[1.0, 200.0, "step"], [2.0, 300.0, "step"], [3.0, 400.0, "step"]]}
	var shot := _shot(track)
	var divided: Dictionary = api.split_track(shot, 0, 3.0, "line_tail")
	if not _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(), "文字の切り替えを含む帯を分割できる"):
		return
	for time: float in [1.2, 2.999, 3.0, 4.1, 3.2]:
		var before: Array = Cuts.sample(shot, time).texts
		var after: Array = Cuts.sample(divided.shot, time).texts
		_check(before.size() == 1 and after.size() == 1 and before[0].pose.x == after[0].pose.x,
			"分割後も %.3f 秒の文字が一致する" % time)


func _audio(api: Variant) -> void:
	var track := _track("voice", "audio")
	track.source = "voice.wav"
	track.source_in = 0.5
	track.keys = {"volume":[[0.0, 0.125, "in"], [4.0, 1.0]]}
	var shot := _shot(track)
	var divided: Dictionary = api.split_track(shot, 0, 3.0, "voice_tail")
	if not _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(), "音声の帯を分割できる"):
		return
	_check(divided.shot.tracks[0].source_in == 0.5 and divided.shot.tracks[1].source_in == 2.5
		and divided.shot.tracks[1].source == track.source, "後ろの帯に素材側の読み始めを引き継ぐ")
	var good := true
	for time: float in [1.0, 2.999, 3.0, 4.5, 3.0]:
		var frames: Array = Cuts.sample(divided.shot, time).audio
		var original: Array = Cuts.sample(shot, time).audio
		good = good and frames.size() == 1 and original.size() == 1 and is_equal_approx(frames[0].offset, time - 0.5) \
			and is_equal_approx(frames[0].pose.volume, original[0].pose.volume)
	_check(good, "分割点でも一つの音の読み位置と非線形の音量が元のまま")
	track.erase("source_in")
	_check(Cuts.validate(shot).is_empty() and Cuts.sample(shot, 3.0).audio[0].offset == 2.0,
		"読み始めを省いた既存の音声は素材の0秒から始まる")


func _composition_trim(api: Variant) -> void:
	var child := {"duration":8.0, "tracks":[]}
	var track := _track("nested", "composition")
	track.shot = child
	track.source_in = 0.25
	track.keys = {"opacity":[[0.0, 0.2, "out"], [4.0, 0.9]]}
	var shot := _shot(track)
	var divided: Dictionary = api.split_track(shot, 0, 3.0, "nested_tail")
	if not _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(), "埋め込んだ演出の帯を分割できる"):
		return
	var at_cut: Array = Cuts.sample(divided.shot, 3.0).compositions
	var original: Array = Cuts.sample(shot, 3.0).compositions
	_check(at_cut.size() == 1 and at_cut[0].id == "nested_tail" and at_cut[0].time == 2.25
		and at_cut[0].opacity == original[0].opacity and at_cut[0].shot == child,
		"分割点で子の時刻と不透明度を引き継ぐ")
	track.erase("shot")
	track.shot_ref = {"event":"chapter", "node":"opening"}
	var live: Dictionary = api.split_track(shot, 0, 3.0, "nested_tail")
	_check(live.problem.is_empty() and Cuts.validate(live.shot).is_empty()
		and live.shot.tracks[0].shot_ref == track.shot_ref and live.shot.tracks[1].shot_ref == track.shot_ref
		and live.shot.tracks[1].source_in == 2.25, "別の演出への参照も両側に保つ")


# 分割位置の丸めで、数値が変わる直前のコマに戻らないことを確かめる。
func _decimal_boundaries(api: Variant) -> void:
	var cue := _track("line", "text")
	cue.start = 0.10
	cue.properties = {"text": "前", "x": 100.0}
	cue.keys = {"x": [[0.28, 500.0, "step"]]}
	var shot := _shot(cue)
	var divided: Dictionary = api.split_track(shot, 0, 22.0 / 60.0, "line_tail")
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(divided.shot))
	_check(divided.problem.is_empty() and Cuts.validate(reopened).is_empty()
		and Cuts.sample(shot, 0.38).texts[0].pose.x == 500.0
		and Cuts.sample(reopened, 0.38).texts[0].pose.x == 500.0,
		"小数秒で分割し保存しても、切り替えコマで新しい字幕を表示する")
	var child := _track("child_line", "text")
	child.start = 0.0
	child.properties = cue.properties.duplicate()
	child.keys = cue.keys.duplicate(true)
	var parent := _track("parent", "composition")
	parent.start = 0.10
	parent.shot = _shot(child)
	var nested := _shot(parent)
	divided = api.split_track(nested, 0, 22.0 / 60.0, "parent_tail")
	reopened = JSON.parse_string(JSON.stringify(divided.shot))
	if not _check(divided.problem.is_empty() and Cuts.validate(reopened).is_empty(),
			"小数秒で分割した入れ子を保存して開ける"):
		return
	var before: Dictionary = Cuts.sample(nested, 0.38).compositions[0]
	var after: Dictionary = Cuts.sample(reopened, 0.38).compositions[0]
	_check(before.time == after.time and Cuts.sample(after.shot, after.time).texts[0].pose.x == 500.0,
		"入れ子の素材側の切り替え時刻も分割前と完全に一致する")


# 時間から形を求める効果も、分割点で周期や粒を初めから作り直さない。
func _phases(api: Variant) -> void:
	var ripple := _track("ripple", "region_distortion")
	ripple.region = Cuts.DISTORTION_DEFAULT_RECT.duplicate()
	var original_ripple := _shot(ripple)
	var divided: Dictionary = api.split_track(original_ripple, 0, 3.0, "ripple_tail")
	if _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(), "ゆがみの帯を分割できる"):
		var offset: float = Cuts.sample(divided.shot, 3.25).distortion_regions[0].offset
		_check(offset == Cuts.sample(original_ripple, 3.25).distortion_regions[0].offset,
			"分割後もゆがみの波は台本の元の時間から進む")
	var emitter := _track("sparks", "particle")
	emitter.emitter = Cuts.EMITTER_DEFAULT.duplicate()
	emitter.keys = {"x":[[0.0, 100.0], [4.0, 400.0]]}
	var original_particles := _shot(emitter)
	divided = api.split_track(original_particles, 0, 3.0, "sparks_tail")
	if _check(divided.problem.is_empty() and Cuts.validate(divided.shot).is_empty(), "粒子の帯を分割できる"):
		var same := true
		for time: float in [2.875, 3.0, 3.25, 4.625, 3.125]:
			var before: Array = Cuts.sample(original_particles, time).particles
			var after: Array = Cuts.sample(divided.shot, time).particles
			same = same and before.size() == 1 and after.size() == 1 and not Cuts.particle_points(before[0]).is_empty() \
				and Cuts.particle_points(before[0]) == Cuts.particle_points(after[0])
		_check(same, "分割をまたいで生きている粒の数と座標は往復しても一致する")

func _track(id: String, kind: String) -> Dictionary:
	return {"id":id, "kind":kind, "start":1.0, "end":5.0}


func _shot(track: Dictionary) -> Dictionary:
	return {"duration":6.0, "tracks":[track]}


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: ", label)
	return ok


func _finish() -> void:
	print("演出の帯の分割　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))
