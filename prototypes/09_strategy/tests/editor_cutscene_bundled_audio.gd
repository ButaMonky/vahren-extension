# 利用者のPATHに依存せず、同梱した音声デコーダーと元ファイルで遊べることを確かめる。
extends "res://tests/editor_cutscene_direct_audio.gd"

const BundledAudio := preload("res://scripts/strategy/cutscene_external_audio.gd")
const CutsceneCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Waveform := preload("res://scripts/strategy/cutscene_waveform.gd")
const SAMPLES := {
	"aac": ["aac", "adts"], "m4a": ["aac", "ipod"], "opus": ["libopus", "ogg"],
	"ogg": ["libopus", "ogg"], "aiff": ["pcm_s16be", "aiff"], "caf": ["pcm_s16le", "caf"],
	"wma": ["wmav2", "asf"], "ac3": ["ac3", "ac3"], "wv": ["wavpack", "wv"],
}
const TONE := 523


# 開発時だけ手元のFFmpegで試験素材を作る。配布品試験では既製素材を渡す。
func _run() -> void:
	var supplied := OS.get_environment("VAHREN_AUDIO_FIXTURES")
	var required := OS.get_environment("VAHREN_REQUIRE_AUDIO_DECODER") == "1"
	if supplied.is_empty() and OS.execute("ffmpeg", ["-version"], [], true) != 0:
		print("音声の合成素材がありません。")
		quit(int(required))
		return
	_folder = OS.get_temp_dir().path_join("cutscene-bundled-audio-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]).simplify_path()
	_sources = _folder.path_join("日本語 の音源")
	if not _check(DirAccess.make_dir_recursive_absolute(_sources) == OK, "試験用の音源フォルダーを作る"):
		quit(1)
		return
	var files_ready := _prepare_fixture(supplied, "vorbis.ogg", ["libvorbis", "ogg"])
	for extension: String in SAMPLES:
		files_ready = _prepare_fixture(supplied, "sample." + extension, SAMPLES[extension]) and files_ready
	if not _check(files_ready, "試験用に9形式とOgg Vorbisの実ファイルを用意する"):
		_remove(_folder)
		quit(1)
		return
	# 外部コマンドを探すPATHを消しても、配布パスのデコーダーだけで動く。
	var before_path := OS.get_environment("PATH")
	OS.set_environment("PATH", "")
	var fixtures: Array[Dictionary] = []
	for extension: String in SAMPLES:
		var leaf := "sample." + extension
		var path := _sources.path_join(leaf)
		var seconds := CutsceneCanvas.probe_audio_length(path)
		if _check(seconds >= 0.50 and seconds < 0.75, "配布デコーダーで素材を開ける " + leaf + " " + str(seconds)):
			fixtures.append({"file": leaf, "path": path, "length": seconds, "hz": TONE,
				"sha": FileAccess.get_sha256(path)})
	var vorbis := _sources.path_join("vorbis.ogg")
	_check(not BundledAudio.handles(vorbis) and CutsceneCanvas.load_audio(vorbis) is AudioStreamOggVorbis,
		"Ogg Vorbisは従来の経路を使う")
	_check(BundledAudio.handles(_sources.path_join("sample.ogg")), "Ogg拡張子のOpusをファイル内容で振り分ける")
	_check(Waveform._load_compressed(_sources.path_join("sample.ogg"), "ogg") == null
		and Waveform._load_compressed(vorbis, "ogg") is AudioStreamOggVorbis,
		"同じogg拡張子でもVorbisだけを波形用に読み込む")
	if fixtures.size() == SAMPLES.size():
		root.size = Vector2i(1920, 1080)
		_capture.buffer_length = 0.5
		var bus_effect := AudioServer.get_bus_effect_count(0)
		AudioServer.add_bus_effect(0, _capture)
		var shot := await _author(fixtures)
		if not shot.is_empty():
			await _verify_portable(shot, fixtures)
		await _wait_audio_release()
		AudioServer.remove_bus_effect(0, bus_effect)
		_check_missing_decoder(fixtures[0].file)
	OS.set_environment("PATH", before_path)
	_remove(_folder)
	print("editor_cutscene_bundled_audio: 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 再生環境から取得できない素材だけ、開発PCで生成する。
func _prepare_fixture(supplied: String, leaf: String, format: Array) -> bool:
	var path := _sources.path_join(leaf)
	if not supplied.is_empty():
		return DirAccess.copy_absolute(supplied.path_join(leaf), path) == OK
	var args := ["-v", "error", "-nostdin", "-f", "lavfi", "-i",
		"sine=frequency=%d:sample_rate=48000:duration=0.6" % TONE,
		"-c:a", format[0], "-f", format[1], path]
	return OS.execute("ffmpeg", args, [], true) == 0


# 同じ操作から原本のパスを帯に追加し、最後の形式は素材選択から指定する。
func _author(fixtures: Array[Dictionary]) -> Dictionary:
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot({"duration": 0.25, "tracks": []})
	var files_before := DirAccess.get_files_at(_sources)
	var cache_before := _cache_entries()
	var paths := PackedStringArray()
	for fixture: Dictionary in fixtures.slice(0, fixtures.size() - 1):
		paths.append(fixture.path)
	await _drop(work, paths)
	if not _check(work.shot.tracks.size() == paths.size() and Cuts.validate(work.shot).is_empty(),
			"複数の元音源をまとめて帯にする " + str(work._track_status.text)):
		work.queue_free()
		await process_frame
		return {}
	_check(work.undo_edit() and work.shot.tracks.is_empty() and work.redo_edit(),
		"元音源の混在ドロップを一操作で取り消し、やり直す")
	var selected: Dictionary = fixtures.back()
	work.add_track("audio")
	var added: Dictionary = work.shot.tracks.back()
	var chooser := _picker(work, added)
	if _check(chooser != null, "音声帯の素材選択を開く"):
		var filters := " ".join(chooser.filters)
		_check(filters.contains("*.aac") and filters.contains("*.m4a") and filters.contains("*.opus"),
			"ドロップと素材選択で追加形式が一致する")
		chooser.file_selected.emit(selected.path)
		await process_frame
	if not _check(added.get("source") == selected.path, "素材選択で元のWavPackを使う"):
		work.queue_free()
		await process_frame
		return {}
	_check(DirAccess.get_files_at(_sources) == files_before and _cache_entries() == cache_before,
		"再生用音源を別ファイルに書き出さない")
	var bad := _folder.path_join("bad.m4a")
	var corrupt := FileAccess.open(bad, FileAccess.WRITE)
	if _check(corrupt != null, "不正な音源を用意する"):
		corrupt.store_string("not a movie container")
		corrupt.close()
		var before: Dictionary = work.shot.duplicate(true)
		await _drop(work, PackedStringArray([fixtures[0].path, bad]))
		_check(work.shot == before, "読めない音源が混ざる場合は帯を途中まで追加しない")
		_check(Timing.audio_source_state(bad, {}) == Timing.AUDIO_UNREADABLE,
			"作品検査も同じデコーダーで音源を検査する")
	var result: Dictionary = work.shot.duplicate(true)
	# 各音源の音を別々に測れるよう、一秒おきに同じ長さの帯を配置する。
	for index in result.tracks.size():
		var band: Dictionary = result.tracks[index]
		var fixture := _fixture_for_extension(fixtures, band.source)
		band.start = float(index)
		band.end = float(index) + float(fixture.length)
	result.duration = float(result.tracks.size())
	_check(Timing.inspect(result, {}).is_empty(), "検査で長さと素材を確認する")
	work.edit_shot(result)
	work.set_process(false)
	await _measure(work._canvas, result.tracks, fixtures, "下見")
	work.pause()
	work.queue_free()
	await process_frame
	return result


# 元音源ごとに別の時刻でPCMを測り、他の音源の再生で成功扱いにしない。
func _measure(canvas: Control, tracks: Array, fixtures: Array[Dictionary], stage: String) -> void:
	for track: Dictionary in tracks:
		var fixture := _fixture_for_extension(fixtures, track.source)
		canvas.seek(float(track.start) + 0.05, true)
		var pick: Array[Dictionary] = [fixture]
		await super._measure(canvas, [track], pick, stage)
	canvas.seek(0.0, false)


# 移設時にファイル名の前半が変わっても拡張子でその帯の元音源を調べる。
func _fixture_for_extension(fixtures: Array[Dictionary], source: String) -> Dictionary:
	for fixture: Dictionary in fixtures:
		if String(fixture.file).get_extension() == source.get_extension():
			return fixture
	return {}

# 同梱品が欠けても、対応している元素材の破損とは区別して案内する。
func _check_missing_decoder(leaf: String) -> void:
	var prior := OS.get_environment("VAHREN_AUDIO_DECODER")
	OS.set_environment("VAHREN_AUDIO_DECODER", _folder.path_join("absent-decoder.exe"))
	var path := (_sources + ".offline").path_join(leaf)
	var state := Timing.audio_source_state(path, {})
	_check(state == Timing.AUDIO_DECODER_MISSING and "配布ZIP" in Timing.audio_problem_text(path, state),
		"追加デコーダーがない場合は有効な素材の破損扱いにしない")
	if prior.is_empty():
		OS.unset_environment("VAHREN_AUDIO_DECODER")
	else:
		OS.set_environment("VAHREN_AUDIO_DECODER", prior)
