# 編集できる演出の帯を、実際の再生順と素材の時計で調べる。
# 検査一覧には、編集画面で開く帯の番号と場面内の秒数も渡す。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")


# 同じ作品検査の間は、別の場面で使い回した音も一度だけ開く。
static func inspect(shot: Dictionary, lengths: Dictionary) -> Array[Dictionary]:
	if not Cuts.validate(shot).is_empty():
		return []
	return _inspect_range(shot, 0.0, shot.duration, lengths)


# 埋め込んだ演出は親に映る範囲だけを調べ、結果を親の編集時刻へ戻す。
static func _inspect_range(shot: Dictionary, from: float, until: float, lengths: Dictionary) -> Array[Dictionary]:
	var warnings: Array[Dictionary] = []
	var cameras: Array[int] = []
	for i in shot.tracks.size():
		var track: Dictionary = shot.tracks[i]
		var start := maxf(from, track.start)
		var end := minf(until, track.end)
		if start >= end:
			continue
		match track.kind:
			"camera":
				cameras.append(i)
			"audio":
				var at := _missing_audio_time(track, start, end, lengths)
				if at >= 0.0:
					warnings.append({"track": i, "time": at,
						"message": "音「%s」はここから音源の範囲外です。" % _title(track)})
			Cuts.PARTICLE:
				if track.has("bone_emitter"):
					var problem := Cuts.BoneEmitters.binding_problem(shot, track, _rig_for_check.bind(lengths))
					if not problem.is_empty():
						warnings.append({"track":i, "time":start, "message":problem})
			Cuts.COMPOSITION:
				# 参照先の場面は作品検査がその定義を直接案内する。
				if track.has("shot"):
					var child_start := Cuts._media_time(track, start)
					var child_end := minf(track.shot.duration, child_start + (end - start))
					for warning in _inspect_range(track.shot, child_start, child_end, lengths):
						warnings.append({"track": i, "time": start + (float(warning.time) - child_start),
							"message": "「%s」内の%s" % [_title(track), warning.message]})
	for i in cameras.size():
		var index := cameras[i]
		var camera: Dictionary = shot.tracks[index]
		var first := minf(until, camera.end)
		var covering := -1
		# 同じ時刻なら一覧の後ろにあるカメラが画面に出る。
		for j in range(cameras.size() - 1, i, -1):
			var other: Dictionary = shot.tracks[cameras[j]]
			var start := maxf(from, maxf(camera.start, other.start))
			if start < first and start < minf(camera.end, other.end):
				first = start
				covering = cameras[j]
		if covering >= 0:
			warnings.append({"track": index, "time": first, "message":
				"カメラ「%s」が「%s」に隠れます。" % [_title(camera), _title(shot.tracks[covering])]})
	return warnings


# 表示名が空欄の帯は、編集画面と同じくIDで区別する。
static func _title(track: Dictionary) -> String:
	var label := String(track.get("title", "")).strip_edges()
	return String(track.id) if label.is_empty() else label


# 同じ外部ファイルを参照する発生器を続けて検査しても、骨の定義は一度読む。
static func _rig_for_check(source: String, shared: Dictionary) -> Dictionary:
	if not source.ends_with(".json"):
		return {}
	var path := Rig.image_path(Canvas.SOURCE_BASE, source)
	var key := ["rig", path]
	if not shared.has(key):
		shared[key] = Rig.load_file(path)
	return shared[key]


# 分割前の素材時計を含め、音源が尽きた後も音量がある帯を見つける。
static func _missing_audio_time(track: Dictionary, start: float, end: float, lengths: Dictionary) -> float:
	var source: String = track.get("source", "")
	if source.get_extension().to_lower() not in ["wav", "ogg", "mp3"]:
		return -1.0
	var path := Rig.image_path(Canvas.SOURCE_BASE, source)
	if not lengths.has(path):
		var stream := Canvas.load_audio(path)
		lengths[path] = stream.get_length() if stream != null else 0.0
	var length: float = lengths[path]
	if length <= 0.0:
		return -1.0
	var cut := start + maxf(0.0, length - Cuts._media_time(track, start))
	if end - cut <= 0.000001 or not _audible_tail(track, cut, end):
		return -1.0
	return cut


# 無音区間の端にある段階キーは、次の区間に入るまで鳴らない。
static func _audible_tail(track: Dictionary, cut: float, until: float) -> bool:
	var keys: Array = track.get("keys", {}).get("volume", [])
	if keys.is_empty():
		return float(track.get("properties", {}).get("volume", 1.0)) > 0.0
	var origin := Cuts.key_origin(track)
	var first := cut - origin
	var end := until - origin
	if float(Cuts.Keyframes.sample(keys, first)) > 0.0:
		return true
	for i in keys.size():
		var t := float(keys[i][0])
		if t >= end:
			# 終端ぴったりで跳ぶ値は再生する半開区間に含めない。
			if t == end and i > 0 and keys[i - 1].size() >= 3 and keys[i - 1][2] == "step":
				return false
			break
		if t > first and float(keys[i][1]) > 0.0:
			return true
	# 区間内にキーがなくても、外側のキーへ向かう補間で音が出る。
	return float(Cuts.Keyframes.sample(keys, end)) > 0.0
