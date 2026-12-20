# 編集できる演出の帯を、実際の再生順と素材の時計で調べる。
# 検査一覧には、編集画面で開く帯の番号と場面内の秒数も渡す。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
# 音の帯の音源の状態（#1227）。読める／見つからない／ファイルはあるが読めない、の3つ。
const AUDIO_READABLE := ""
const AUDIO_MISSING := "missing"
const AUDIO_UNREADABLE := "unreadable"
const AUDIO_DECODER_MISSING := "decoder_missing"
# 制作画面の［＋テキスト］・［トラックを足す］が新しいテキストに入れる仮の本文（#1257）。
const PLACEHOLDER_TEXT := "テキスト"
# 枠や画面の端との比較で、丸めの差を見切れと数えない幅（px）。
const FIT_TOLERANCE := 1.0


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
			"text":
				var text_problem := text_message(shot, track, start, lengths)
				if not text_problem.is_empty():
					warnings.append({"track": i, "time": start, "message": text_problem})
				else:
					var keyed := _keyed_text_overflow(shot, track, start, end, lengths)
					if not keyed.is_empty():
						keyed.track = i
						warnings.append(keyed)
			"audio":
				# 見つからない・読めない音源は配布でも止めるので「誤り」にする（#1227）。
				var unusable := audio_source_message(track, lengths)
				if not unusable.is_empty():
					warnings.append({"track": i, "time": start, "message": unusable,
						"severity": "error", "audio_track_path": [track.id]})
					continue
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
						var nested := {"track": i, "time": start + (float(warning.time) - child_start),
							"message": "「%s」内の%s" % [_title(track), warning.message]}
						# 埋め込んだ場面の中の「誤り」は、親の一覧でも「誤り」のまま見せる。
						if warning.has("severity"):
							nested.severity = warning.severity
						if warning.has("audio_track_path"):
							nested.audio_track_path = [track.id] + warning.audio_track_path
						warnings.append(nested)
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


# テキストの物の本文を調べ、作者に知らせる文を返す。問題がなければ空。保存や再生は止めない（注意だけ）。
# #1257：本文が空（タグや空白だけ）・仮の本文のままの物。
# #1198：描画と同じ書体・行幅で折り返した本文が、画面や重なる窓の枠に収まらない物。
static func text_message(shot: Dictionary, track: Dictionary, at: float, cache: Dictionary) -> String:
	var body: Variant = track.get("properties", {}).get("text", "")
	if not body is String:
		return ""
	var shown := _strip_spaces(Cuts.Message.reveal_text(body, 0.0).text)
	if shown.is_empty():
		return "テキスト「%s」の本文が未入力です。プレイヤーには何も表示されません。本文を入力してください（文字を出さない物なら、この注意はそのままで構いません）。" % _title(track)
	if shown == PLACEHOLDER_TEXT:
		return "テキスト「%s」の本文が、追加したときの仮の「%s」のままです。プレイヤーに見せる本文を入力してください。" % [_title(track), PLACEHOLDER_TEXT]
	return _overflow_message(shot, track, at, cache)


# 本文が出そろった形で行の箱を並べ、画面の外や窓の枠の外にある行を数える。
# X/Yだけの位置キーは上下左右の端の到達点だけ調べる。全コマは再評価しない。
static func _keyed_text_overflow(shot: Dictionary, track: Dictionary, first: float, until: float,
		cache: Dictionary) -> Dictionary:
	var keys: Dictionary = track.get("keys", {})
	if keys.is_empty() or track.has("key_start") or track.has("key_duration") or track.has("time_curves"):
		return {}
	for prop: String in keys:
		if prop != "x" and prop != "y":
			return {}
	var checkpoints: Array[float] = []
	for axis: String in ["x", "y"]:
		var minimum := INF
		var maximum := -INF
		var minimum_at := -1.0
		var maximum_at := -1.0
		for key: Array in keys.get(axis, []):
			var at := float(track.start) + float(key[0])
			if at <= first or at >= until:
				continue
			var value := float(key[1])
			if value < minimum:
				minimum = value
				minimum_at = at
			if value > maximum:
				maximum = value
				maximum_at = at
		for at: float in [minimum_at, maximum_at]:
			if at >= 0.0 and not checkpoints.has(at):
				checkpoints.append(at)
	checkpoints.sort()
	for at: float in checkpoints:
		var warning := _overflow_message(shot, track, at, cache, true)
		if not warning.is_empty():
			return {"time": at, "message": warning}
	return {}


static func _overflow_message(shot: Dictionary, track: Dictionary, at: float, cache: Dictionary, screen_only := false) -> String:
	var frame := {}
	var windows: Array = []
	var pose := Cuts.sample(shot, at, false)
	for candidate: Dictionary in pose.get("texts", []):
		if candidate.get("id") == track.id:
			frame = candidate
	if frame.is_empty() or (screen_only and float(frame.pose.get("opacity", 1.0)) <= 0.0):
		return ""
	for window: Dictionary in pose.get("message_windows", []):
		if float(window.pose.get("opacity", 1.0)) > 0.0:
			windows.append(window)
	var p: Dictionary = frame.pose
	var font := _font_for_check(String(frame.get("font", "")), cache)
	var metrics := Canvas.TextFace.metrics(p)
	font = Canvas.TextFace.styled(font, frame.get("font_family", ""), metrics.spacing, metrics.bold, metrics.italic)
	var size_px: int = metrics.size
	var text := String(p.text)
	var lines := Canvas.wrap_text_lines(text, roundi(float(p.line_width)), font, metrics)
	var outline := maxi(Canvas.TextStyle.outline(p), Canvas.TextStyle.shadow(p))
	var boxes: Array[Rect2] = []
	var numbers: Array[int] = []
	for i in lines.size():
		var line: Dictionary = lines[i]
		if text.substr(int(line.start), int(line.end) - int(line.start)).strip_edges().is_empty():
			continue
		var width := float(line.width)
		var baseline := Canvas.TextStyle.baseline(p, line, i, lines.size(), Canvas.text_step(p),
			font.get_ascent(size_px) * metrics.ratio, font.get_height(size_px) * metrics.ratio)
		var box := Rect2(baseline - Vector2(0.0, font.get_ascent(size_px) * metrics.ratio),
			Vector2(width, font.get_height(size_px) * metrics.ratio)).grow(outline)
		boxes.append(box)
		numbers.append(i + 1)
	if boxes.is_empty():
		return ""
	var count := lines.size()
	var outside := _rows_outside(boxes, numbers, Rect2(Vector2.ZERO, Cuts.STAGE_SIZE))
	if not outside.is_empty():
		return "テキスト「%s」の本文（%d行）は画面に収まらず、%sが見切れてプレイヤーに読めません。台詞を短くするか別のテキストに分ける、行幅や位置を変える、のどれかで直してください。" % [
			_title(track), count, _row_names(outside)]
	if screen_only:
		return ""
	# 本文の書き出し（1行目の左上）が入っている窓を、その台詞の枠とみなす。後ろの窓ほど手前に描かれる。
	for index in range(windows.size() - 1, -1, -1):
		var w: Dictionary = windows[index].pose
		var area := Rect2(float(w.x), float(w.y), float(w.width), float(w.height))
		if not area.grow(FIT_TOLERANCE).has_point(boxes[0].position + Vector2(outline, outline)):
			continue
		outside = _rows_outside(boxes, numbers, area)
		if outside.is_empty():
			return ""
		return "テキスト「%s」の本文（%d行）は窓「%s」の枠に収まらず、%sが枠の外に出ます。台詞を短くするか別のテキストに分ける、行幅を変える、窓を広げる、のどれかで直してください。" % [
			_title(track), count, _title(windows[index].track), _row_names(outside)]
	return ""


# 枠に収まらない行の番号を返す（丸めの差は見切れにしない）。
static func _rows_outside(boxes: Array[Rect2], numbers: Array[int], area: Rect2) -> Array[int]:
	var result: Array[int] = []
	var limit := area.grow(FIT_TOLERANCE)
	for i in boxes.size():
		if not limit.encloses(boxes[i]):
			result.append(numbers[i])
	return result


# 「4〜8行目」「2行目と5行目」のように、見切れる行を短く書く。
static func _row_names(rows: Array[int]) -> String:
	if rows.size() == 1:
		return "%d行目" % rows[0]
	if rows[-1] - rows[0] == rows.size() - 1:
		return "%d〜%d行目" % [rows[0], rows[-1]]
	var names: Array[String] = []
	for row: int in rows:
		names.append(str(row))
	return "%s行目" % "・".join(names)


# 同じ作品検査の間は、同じ書体を一度だけ開く。
static func _font_for_check(path: String, cache: Dictionary) -> Font:
	var resolved := "" if path.is_empty() else Rig.image_path(Canvas.SOURCE_BASE, path)
	var key := ["text_font", resolved]
	if not cache.has(key):
		cache[key] = Canvas.load_dialogue_font(resolved)
	return cache[key]


# 前後の半角・全角の空白と改行を取り除く。
static func _strip_spaces(text: String) -> String:
	var result := text.strip_edges()
	while result.begins_with("　") or result.ends_with("　"):
		result = result.trim_prefix("　").trim_suffix("　").strip_edges()
	return result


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


# 音の帯の音源が見つからない・読めないとき、作者向けの説明を返す。問題がなければ空（#1227）。
# 音源が空欄の帯は「意図した無音」なので調べない。
static func audio_source_message(track: Dictionary, lengths: Dictionary) -> String:
	var source: Variant = track.get("source", "")
	if not source is String or not checkable_audio_source(source):
		return ""
	var state := audio_source_state(Rig.image_path(Canvas.SOURCE_BASE, source), lengths)
	if state == AUDIO_READABLE:
		return ""
	return "音「%s」の%s" % [_title(track), audio_problem_text(source, state)]


# 中身を確かめられる形式の音源だけを調べる（空欄・未知の拡張子は対象外）。
static func checkable_audio_source(source: String) -> bool:
	return not source.strip_edges().is_empty() and source.get_extension().to_lower() in Canvas.AUDIO_EXTENSIONS


# 遊ぶ画面と同じ読み方で、音源が「読める／見つからない／あるが読めない」のどれかを返す。
# 同じ検査の間は、同じファイルを一度だけ開く。
static func audio_source_state(path: String, lengths: Dictionary) -> String:
	var key := ["audio_state", path]
	if not lengths.has(key):
		lengths[key] = _read_audio_state(path, lengths)
	return lengths[key]


# 取り込み済みの本体素材と、作者が選んだ外部ファイルを同じ基準で調べる。
static func _read_audio_state(path: String, lengths: Dictionary) -> String:
	var on_disk := FileAccess.file_exists(path)
	var imported := ResourceLoader.exists(path, "AudioStream")
	if not on_disk and not imported:
		return AUDIO_MISSING
	if Canvas.missing_audio_decoder(path):
		return AUDIO_DECODER_MISSING
	# 外部のWAVは、RIFF/WAVEまたはRF64/WAVEのヘッダーを確認してから開く。
	if on_disk and not imported and path.get_extension().to_lower() == "wav" and not _wave_header(path):
		return AUDIO_UNREADABLE
	var length := Canvas.probe_audio_length(path)
	if length < 0.0:
		return AUDIO_UNREADABLE
	lengths[path] = length
	return AUDIO_READABLE


# WAVまたはRF64の識別子と、WAVEの種別を先頭12バイトから確認する。
static func _wave_header(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var head := file.get_buffer(12)
	var physical_end := file.get_length()
	file.close()
	if head.size() != 12 or head.slice(8, 12).get_string_from_ascii() != "WAVE":
		return false
	var kind := head.slice(0, 4).get_string_from_ascii()
	if kind != "RIFF":
		return kind == "RF64"
	# Godot は途中まで読めたWAVも短い正常音にするため、確定したRIFF終端を物理長と照合する。
	# 長さを未確定として書く0xffffffffと、RF64の拡張サイズ判定は従来のデコーダへ渡す。
	var declared_size := head.decode_u32(4)
	return declared_size == 0xffffffff or 8 + declared_size <= physical_end


# 見つからない／読めない音源の説明と直し方。作品の検査と配布の書き出しで同じ文を使う。
static func audio_problem_text(source: String, state: String) -> String:
	var shown := "「%s」" % source.get_file()
	if source.get_file() != source:
		shown += "（%s）" % source
	var kind := source.get_extension().to_upper()
	var fix := "同じ場所に正しい%sファイルを置き直すか、帯の音声を選び直してください。" % kind
	if state == AUDIO_DECODER_MISSING:
		return "音声ファイル%sを開くには、追加音声デコーダーが必要です。配布ZIP一式を展開してください。" % shown
	if state == AUDIO_MISSING:
		return "音声ファイル%sが見つかりません。%s" % [shown, fix]
	return "音声ファイル%sはありますが、音声として読めません（中身が壊れているか、%sではない形式です）。%s" % [shown, kind, fix]


# 分割前の素材時計を含め、音源が尽きた後も音量がある帯を見つける。
static func _missing_audio_time(track: Dictionary, start: float, end: float, lengths: Dictionary) -> float:
	var source: String = track.get("source", "")
	if not checkable_audio_source(source):
		return -1.0
	var path := Rig.image_path(Canvas.SOURCE_BASE, source)
	if not lengths.has(path) and audio_source_state(path, lengths) != AUDIO_READABLE:
		return -1.0
	# 読めない音源は audio_source_message が別に知らせる。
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
