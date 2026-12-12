# ヘッドレスの制作画面へ合成したFLAC・Wave64・RF64を渡す。
# 下見と通常イベントで実際に聞こえるPCMを測り、配布先でも元の音源を保つ。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Timing := preload("res://scripts/strategy/cutscene_timeline_diagnostics.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const FORMATS := [
	{"file": "合成音.FLAC", "muxer": "flac", "hz": 270, "length": 0.60},
	{"file": "合成音.w64", "muxer": "w64", "hz": 430, "length": 0.75},
	{"file": "合成音.wav", "muxer": "wav", "hz": 610, "length": 0.85},
	{"file": "選択する音.rf64", "muxer": "wav", "hz": 830, "length": 0.95},
]

var _folder: String
var _sources: String
var _capture := AudioEffectCapture.new()
var _playback_ids: Array[int] = []
var _passed := 0
var _failed := 0


# UIとオートロードの準備後に試験を始める。
func _initialize() -> void:
	_run.call_deferred()


# FFmpegは試験素材の生成にだけ使用する。
func _run() -> void:
	if OS.execute("ffmpeg", ["-version"], [], true) != 0:
		print("直接音声の合成素材を用意するには FFmpeg が必要です。")
		quit(int(OS.get_environment("VAHREN_REQUIRE_MEDIA_IMPORT") == "1"))
		return
	_folder = OS.get_temp_dir().path_join("cutscene-direct-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]).simplify_path()
	_sources = _folder.path_join("元の音")
	var fixtures := _make_sources()
	if _check(fixtures.size() == FORMATS.size(), "FLAC・Wave64・RF64の合成素材を用意する"):
		root.size = Vector2i(1920, 1080)
		_capture.buffer_length = 0.5
		var bus_effect := AudioServer.get_bus_effect_count(0)
		AudioServer.add_bus_effect(0, _capture)
		var shot := await _author(fixtures)
		if not shot.is_empty():
			await _verify_portable(shot, fixtures)
		await _wait_audio_release()
		AudioServer.remove_bus_effect(0, bus_effect)
	_remove(_folder)
	print("editor_cutscene_direct_audio: 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# ヘッダーとファイルの内容を記録し、名前だけの偽装を素材に使わない。
func _make_sources() -> Array[Dictionary]:
	var fixtures: Array[Dictionary] = []
	if DirAccess.make_dir_recursive_absolute(_sources) != OK:
		return fixtures
	for format: Dictionary in FORMATS:
		var path := _sources.path_join(format.file)
		var args := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostdin",
			"-f", "lavfi", "-i", "sine=frequency=%d:sample_rate=24000:duration=%.2f" % [format.hz, format.length],
			"-c:a", "flac" if format.muxer == "flac" else "pcm_s16le", "-f", format.muxer])
		if format.muxer == "wav":
			args.append_array(["-rf64", "always"])
		args.append(path)
		var output: Array = []
		if OS.execute("ffmpeg", args, output, true) != 0:
			printerr("合成音を生成できない ", format.file, " ", output)
			return []
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			return []
		var expected := "fLaC" if format.muxer == "flac" else ("riff" if format.muxer == "w64" else "RF64")
		var signature := file.get_buffer(4).get_string_from_ascii()
		file.close()
		if signature != expected:
			return []
		var fixture := format.duplicate()
		fixture.path = path
		fixture.sha = FileAccess.get_sha256(path)
		fixtures.append(fixture)
	return fixtures


# 下見画面で、ドロップとファイル選択の両方を通して音声帯を作る。
func _author(fixtures: Array[Dictionary]) -> Dictionary:
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot({"duration": 0.25, "tracks": []})
	var files_before := DirAccess.get_files_at(_sources)
	var cache_before := _cache_entries()
	var paths := PackedStringArray()
	for fixture: Dictionary in fixtures.slice(0, 3):
		paths.append(fixture.path)
	await _drop(work, paths)
	var tracks: Array = work.shot.tracks
	if not _check(tracks.size() == 3 and Cuts.validate(work.shot).is_empty(),
			"ドロップ一回で三つの元音源から音声帯を作る (帯 %d)" % tracks.size()):
		work.queue_free()
		await process_frame
		return {}
	for fixture: Dictionary in fixtures.slice(0, 3):
		var track := _track_for_source(tracks, fixture.path)
		_check(track.get("kind") == "audio" and is_zero_approx(float(track.get("start", -1.0)))
				and absf(float(track.get("end", -1.0)) - float(fixture.length)) < 0.025,
				"素材のパスと長さで音声帯を置く " + String(fixture.file))
	_check(absf(float(work.shot.duration) - 0.85) < 0.025, "最も長い音声帯まで場面の時間を延長する")
	_check(work.undo_edit() and work.shot.tracks.is_empty() and work.redo_edit() and work.shot.tracks.size() == 3,
			"一度の取り消しとやり直しでドロップ全体を戻す")

	work.add_track("audio")
	var chosen_id: String = work.shot.tracks.back().id
	var chosen_track: Dictionary = work.shot.tracks.back()
	var file_picker := _picker(work, chosen_track)
	if _check(file_picker != null, "音声帯の素材選択窓を開く"):
		var filters := " ".join(file_picker.filters).to_lower()
		_check(filters.contains("*.flac") and filters.contains("*.w64") and filters.contains("*.rf64"),
				"音声帯の素材選択窓から三形式を選べる")
		file_picker.file_selected.emit(fixtures[3].path)
		await process_frame
	_check(chosen_track.get("source", "") == fixtures[3].path, "素材選択でRF64の元音源を割り当てる")
	_check(DirAccess.get_files_at(_sources) == files_before and _cache_entries() == cache_before,
			"直接取り込みで音源の横や変換場所にファイルを生成しない")

	var bad := _folder.path_join("破損音.flac")
	var bad_file := FileAccess.open(bad, FileAccess.WRITE)
	if _check(bad_file != null, "壊れたFLACの試験素材を用意する"):
		bad_file.store_string("fLaC: damaged payload")
		bad_file.close()
		var snapshot: Dictionary = work.shot.duplicate(true)
		var actual: Dictionary = _track_for_source(work.shot.tracks, fixtures[3].path)
		if actual.is_empty():
			for track: Dictionary in work.shot.tracks:
				if track.id == chosen_id:
					actual = track
		var replacement := _picker(work, actual) if not actual.is_empty() else null
		if _check(replacement != null, "不正な音源で素材選択をやり直す"):
			replacement.file_selected.emit(bad)
			await process_frame
			_check(work.shot == snapshot, "壊れた音源で元の素材を上書きしない")
		await _drop(work, PackedStringArray([fixtures[0].path, bad]))
		_check(work.shot == snapshot, "壊れた音源を混ぜたドロップは帯を部分追加しない")
		var invalid := snapshot.duplicate(true)
		invalid.tracks[0].source = bad
		_check(Timing.inspect(invalid, {}).any(func(issue: Dictionary) -> bool:
			return issue.get("severity") == "error" and issue.message.contains("音声として読めません")),
			"壊れたFLACをタイムラインの検査で指摘する")
	await _check_truncated_flac(work, fixtures[0].path)

	var result: Dictionary = work.shot.duplicate(true)
	_check(Timing.inspect(result, {}).is_empty(), "正常な直接音声帯はタイムラインの検査を通る")
	work.seek(0.05)
	work._toggle()
	work.set_process(false)
	await _measure(work._canvas, result.tracks, fixtures, "下見")
	work.pause()
	work.queue_free()
	await process_frame
	return result


# 音声の途中で切れたFLACは、長さを含むメタデータを読めても使用できない。
func _check_truncated_flac(work: Control, source: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(source)
	var frames_offset := 4
	# 最後のメタデータブロックまで残し、後続する音声データだけを半分にする。
	while frames_offset + 4 < bytes.size():
		var last := (bytes[frames_offset] & 0x80) != 0
		var metadata_size := (bytes[frames_offset + 1] << 16) | (bytes[frames_offset + 2] << 8) | bytes[frames_offset + 3]
		frames_offset += 4 + metadata_size
		if last:
			break
	if not _check(frames_offset < bytes.size() - 1, "正常なFLACのメタデータから音声の先頭を特定する"):
		return
	var path := _folder.path_join("途中で切れた音.flac")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "メタデータの残った途中切れFLACを作る"):
		return
	file.store_buffer(bytes.slice(0, frames_offset + ((bytes.size() - frames_offset) >> 1)))
	file.close()
	_check(Timing.audio_source_state(path, {}) == Timing.AUDIO_UNREADABLE,
			"メタデータが正常でも音声の途中で切れたFLACを検査で拒む")
	var before: Dictionary = work.shot.duplicate(true)
	await _drop(work, PackedStringArray([source, path]))
	if not _check(work.shot == before, "途中で切れたFLACを正常な音源と落としても帯を部分追加しない"):
		work.edit_shot(before)


# 元の形式とバイト列を残したまま移設し、通常のイベント画面で再生する。
func _verify_portable(shot: Dictionary, fixtures: Array[Dictionary]) -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "direct_audio", "name": "直接音声の試験", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}]
	data.intro_events = {"blue": "direct_audio"}
	var saved := _folder.path_join("作品.json")
	var exported := _folder.path_join("同梱")
	var moved := _folder.path_join("移設")
	var doc := Document.new()
	doc.begin_trial_edit(data, {})
	var received := Document.new()
	if not _check(doc.save(saved) == OK and received.open(saved) == OK and received.export_portable(exported) == OK,
			"通常保存と再読込を通り、素材を同梱する " + doc.problem + received.problem):
		return
	if not _check(DirAccess.rename_absolute(_sources, _sources + ".offline") == OK
			and DirAccess.rename_absolute(exported, moved) == OK and not DirAccess.dir_exists_absolute(_sources),
			"元の音を外し、配布フォルダーを移す"):
		return
	if not _check(received.open(moved.path_join(Document.Assets.FILE_NAME)) == OK,
			"移設した同梱作品を厳格に開く " + received.problem):
		return
	var chapter: Dictionary = received.data.events[0]
	var tracks: Array = chapter.nodes[0].shot.tracks
	for fixture: Dictionary in fixtures:
		var original := _track_for_source(shot.tracks, fixture.path)
		var packaged: Dictionary = {}
		for track: Dictionary in tracks:
			if track.id == original.get("id"):
				packaged = track
		var path: String = packaged.get("source", "")
		_check(path.begins_with(moved.path_join("assets") + "/") and
				path.get_extension().to_lower() == String(fixture.file).get_extension().to_lower()
				and FileAccess.get_sha256(path) == fixture.sha,
				"元の拡張子とバイト列を同梱する " + String(fixture.file))
	var game := Player.new()
	game.project = received.data
	root.add_child(game)
	if _check(game.begin(chapter, {}) and game._shot_active, "通常の戦略イベントで移設した作品を始める"):
		game.set_process(false)
		game._canvas.seek(0.05, true)
		await _measure(game._canvas, tracks, fixtures, "通常の戦略イベント")
		game._canvas.seek(0.05, false)
	game.queue_free()
	await process_frame


# 元の秒数を持つAudioStreamと、ミキサーへ届いた各素材の周波数を確かめる。
func _measure(canvas: Control, tracks: Array, fixtures: Array[Dictionary], stage: String) -> void:
	var lengths: Array[float] = []
	var players: Array[AudioStreamPlayer] = []
	for track: Dictionary in tracks:
		var audio: AudioStreamPlayer = canvas._playing.get(track.id)
		if audio != null and audio.playing and audio.stream != null:
			lengths.append(audio.stream.get_length())
			players.append(audio)
			if audio.has_stream_playback():
				_playback_ids.append(audio.get_stream_playback().get_instance_id())
	lengths.sort()
	var expected: Array[float] = []
	for fixture: Dictionary in fixtures:
		expected.append(fixture.length)
	expected.sort()
	var matches := lengths.size() == expected.size()
	if matches:
		for i: int in lengths.size():
			matches = matches and absf(lengths[i] - expected[i]) < 0.025
	_check(matches, stage + "で全帯が元音源と同じ長さのAudioStreamを再生する " + str(lengths))
	# 場面を開く間に記録した無音を捨て、全帯がミキサーで再生を始めてから測る。
	var start_deadline := Time.get_ticks_msec() + 1000
	while (Time.get_ticks_msec() < start_deadline
			and players.any(func(audio: AudioStreamPlayer) -> bool: return audio.get_playback_position() < 0.09)):
		await process_frame
	_capture.clear_buffer()
	var rate := AudioServer.get_mix_rate()
	var count := roundi(rate * 0.10)
	var deadline := Time.get_ticks_msec() + 2000
	while _capture.get_frames_available() < count and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(_capture.get_frames_available() >= count, stage + "のミックスからPCMを取得する"):
		return
	var pcm := _capture.get_buffer(count)
	for fixture: Dictionary in fixtures:
		var angle := TAU * float(fixture.hz) / rate
		var real := 0.0
		var imaginary := 0.0
		for i: int in pcm.size():
			var sample := (pcm[i].x + pcm[i].y) * 0.5
			real += sample * cos(angle * i)
			imaginary += sample * sin(angle * i)
		var amplitude := sqrt(real * real + imaginary * imaginary) * (2.0 / pcm.size())
		_check(amplitude > 0.012, "%sで%sの%dHzが鳴る (振幅 %.5f)" % [stage, fixture.file, fixture.hz, amplitude])


# 演出面の実際のドロップ通知を使い、音声を読んで追加するまで待つ。
func _drop(work: Control, paths: PackedStringArray) -> void:
	await process_frame
	var point := work.get_global_rect().get_center()
	if DisplayServer.get_name() == "headless":
		root.canvas_transform = Transform2D(0.0, -point)
		point = Vector2.ZERO
	else:
		root.warp_mouse(point)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame
	root.files_dropped.emit(paths)
	root.canvas_transform = Transform2D.IDENTITY
	var deadline := Time.get_ticks_msec() + 3000
	while work._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(work._media_import_thread == null, "演出面でドロップした素材の読み込みが終わる")


# 音声帯の設定から出る実際の選択窓を取る。
func _picker(work: Control, track: Dictionary) -> FileDialog:
	work._choose_asset(track)
	for child in work.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			return child
	return null


# タイムラインの並べ替えに依存せず、元の音源を参照する帯を探す。
func _track_for_source(tracks: Array, path: String) -> Dictionary:
	for track: Dictionary in tracks:
		if track.get("source") == path:
			return track
	return {}


# 変換用の場所に副生成物がないことを確かめるため、直下の名前を控える。
func _cache_entries() -> Array:
	if not DirAccess.dir_exists_absolute(Media.IMPORT_ROOT):
		return []
	return [DirAccess.get_files_at(Media.IMPORT_ROOT), DirAccess.get_directories_at(Media.IMPORT_ROOT)]


# ミキサーが停止処理を終えてから終了する。
func _wait_audio_release() -> void:
	var deadline := Time.get_ticks_msec() + 1500
	while _playback_ids.any(is_instance_id_valid) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not _playback_ids.any(is_instance_id_valid), "下見と通常再生の音声を解放する")


# この試験が作った一時フォルダーを片付ける。
func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for child: String in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(child))
	for leaf: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(leaf))
	DirAccess.remove_absolute(folder)


# 判定を記録し、失敗した制作経路を出力する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("NG ", label)
	return ok
