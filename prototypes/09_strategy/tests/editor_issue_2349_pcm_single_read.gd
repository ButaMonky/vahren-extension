# 直接置くPCM16だけを一度の全読にし、旧経路・再生・波形を対照する。
extends "res://tests/editor_issue_2349_wav_drop_first_visible.gd"

const Peaks := preload("res://scripts/strategy/cutscene_visible_wav_waveform.gd")
const DEEP := {"first":90.0,"end":91.0,"columns":239}


func _job(path: String, view: Dictionary, capacity := 1, previous := {}) -> Dictionary:
	var job := Board.MediaDropJob.new()
	job.wav_view = view
	job.wav_previous = previous
	return job.read(PackedStringArray([ProjectSettings.globalize_path(path)]), capacity)


func _with_metadata(path: String, bits: int, seconds: int, junk := false) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	const LOW_RATE := 8000
	var width := bits >> 3
	var bytes := LOW_RATE * width * seconds
	var extra := 10 if junk else 0
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + bytes + extra)
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(LOW_RATE)
	file.store_32(LOW_RATE * width)
	file.store_16(width)
	file.store_16(bits)
	if junk:
		file.store_buffer("JUNK".to_ascii_buffer())
		file.store_32(2)
		file.store_16(0)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(bytes)
	var pcm := PackedByteArray()
	pcm.resize(bytes)
	file.store_buffer(pcm)
	file.close()
	return true


func _compare_legacy(path: String, view: Dictionary, label: String, capacity := 1) -> void:
	var old := _job(path, {}, capacity)
	var result := _job(path, view, capacity)
	_check(result == old, label + "：従来と帯・エラーが同じ")


func _real_board(path: String) -> void:
	var board: Control = Board.new()
	root.size = Vector2i(1600, 900)
	root.gui_embed_subwindows = true
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":125.0,"layer_order":"free","tracks":[]})
	await process_frame
	var line: Control = board.get("_timeline")
	line.set("_scale_level", 18)
	line.set("_drag_scale", float(line.call("_timeline_width")) / 60.0)
	line.call("scroll_to_time", 0.0)
	var at := Time.get_ticks_usec()
	var normalized := ProjectSettings.globalize_path(path)
	board.call("_import_dropped_media", PackedStringArray([normalized]), {"layer":1,"at":0.0})
	var deadline := Time.get_ticks_msec() + 8500
	while board.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	print("PCM_ONCE_MODEL_US ", Time.get_ticks_usec() - at, " 画素と初音ではない")
	var entries: Array = board.get("shot").tracks
	_check(entries.size() == 1 and float(entries[0].end) == 120.0,"実際の取り込みで元の尺")
	if entries.size() == 1:
		var seed: Dictionary = line.call("_visible_wav_tile", entries[0])
		var audio: Dictionary = board.get("_canvas").get("_sounds")
		_check(not seed.is_empty() and int(seed.pcm_read) == 23040000
			and is_same(audio.get(normalized), seed.stream),"最初の波と実再生用PCMを一度に採用")
		_check(board.undo_edit() and board.get("shot").tracks.is_empty(),"Undo一回で帯を戻す")
		_check(board.redo_edit() and board.get("shot").tracks.size() == 1,"Redoで同じ帯を復元")
	board.call("_import_dropped_media", PackedStringArray([normalized]), {"layer":2,"at":0.0})
	board.call("_cancel_media_import")
	deadline = Time.get_ticks_msec() + 8500
	while board.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(board.get("shot").tracks.size() == 1,"中止した二本目は出ない")
	board.free()


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var helper: RefCounted = load(HELPER).new()
	var marker := str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec())
	var path := "user://wav-single-" + marker + ".wav"
	var copy := "user://wav-snapshot-compare-" + marker + ".wav"
	var metadata := "user://wav-metadata-" + marker + ".wav"
	var pcm24 := "user://wav-pcm24-" + marker + ".wav"
	var long_path := "user://wav-601s-" + marker + ".wav"
	var absent := "user://wav-missing-" + marker + ".wav"
	_check(_fixture(path, RATE * 120) and _fixture(copy, RATE * 120), "自作120秒素材")
	_check(_with_metadata(metadata, 16, 2, true) and _with_metadata(pcm24, 24, 2)
		and _with_metadata(long_path, 16, 601), "対象外形式と旧時間上限の対照")
	_check(helper.has_method("prepare_single_read"),"一読専用の検査入口を導入")
	var direct := _job(path, WINDOW)
	var old: AudioStreamWAV = Board.Canvas.load_audio(path) as AudioStreamWAV
	var ready: Dictionary = direct.entries[0].get("wav_prepared", {}) if direct.entries.size() == 1 else {}
	_check(direct.problem.is_empty() and old != null and not ready.is_empty(), "直接形式で併用できる準備")
	if not ready.is_empty() and old != null:
		_check(bool(ready.get("verified_pcm_snapshot", false)) and int(ready.pcm_read) == 23040000,
			"可視1秒も含めた一回分のPCM以外を読み直さない")
		_check(ready.stream.data == old.data and ready.stream.stereo == old.stereo
			and ready.stream.mix_rate == old.mix_rate and float(ready.seconds) == old.get_length(),"既存バイト・長さ・チャンネル")
		var old_peaks := Peaks.new().read_peaks(path, 0, RATE, WINDOW.columns)
		_check(old_peaks.maxima == ready.peaks.maxima and old_peaks.minima == ready.peaks.minima,"最初の符号付き波形")
		var cancelled := {"calls":0}
		if helper.has_method("prepare_single_read"):
			var no_result: Dictionary = helper.call("prepare_single_read",path,WINDOW,func() -> bool:
				cancelled.calls += 1
				return int(cancelled.calls) >= 2)
			_check(no_result.is_empty() and cancelled.calls >= 2,"開始後に取消しても途中のPCMを返さない")
		_check(_fixture(path, RATE * 120, true),"同じ寸法に別の音を置く")
		var stale := ready.duplicate()
		# 同じパス・サイズ・mtimeの古いcache tokenを、OSごとに異なる時刻変更コマンドなしで再現。
		stale.mtime = FileAccess.get_modified_time(path)
		var stayed: Dictionary = helper.prepare(path, DEEP, stale, Callable(), false)
		var disk := Peaks.new().read_peaks(copy, RATE * 90, RATE * 91, DEEP.columns)
		_check(not stayed.is_empty() and int(stayed.pcm_read) == 0 and stayed.peaks.maxima == disk.maxima
			and is_same(stale.stream, stayed.stream),"90秒の波と再生が古い同一のsnapshotを使う")
		var hidden := path + ".moved"
		_check(DirAccess.rename_absolute(path, hidden) == OK, "別名になった元ファイルの対照")
		var away: Dictionary = helper.prepare(path, DEEP, ready, Callable(), false)
		_check(not helper.matches_source(path, ready) and not away.is_empty() and helper.matches_source(path, away)
			and is_same(away.stream, ready.stream) and away.peaks.maxima == disk.maxima,
			"新規の採用はファイルを検査し、採用済みの別窓は同じPCMを読む")
		_check(DirAccess.rename_absolute(hidden, path) == OK, "再投入の元ファイルを戻す")
		var fresh := _job(path, WINDOW, 1, stale)
		var new_ready: Dictionary = fresh.entries[0].get("wav_prepared", {}) if fresh.entries.size() == 1 else {}
		_check(not new_ready.is_empty() and not is_same(stale.stream, new_ready.stream)
			and new_ready.peaks.maxima[84] == 12000 and new_ready.stream.data != stale.stream.data,"再投入は同一statでも新しい音を読む")
	_compare_legacy(metadata, WINDOW, "付加チャンク")
	_compare_legacy(pcm24, WINDOW, "PCM24")
	_compare_legacy(long_path, WINDOW, "600秒を超えた従来エラー")
	_compare_legacy(absent, WINDOW, "欠落ファイルの従来エラー")
	_compare_legacy(copy, {"first":0.0,"end":11.0,"columns":240}, "大きすぎる表示窓")
	var beyond := _job(copy, WINDOW, 0)
	_check(beyond.problem == Board.MediaDropJob.TRACK_LIMIT_MESSAGE, "容量エラーを優先変更しない")
	await _real_board(copy)
	print("WAV_SINGLE_READ_RESULT ", passed, " pass ", failed, " fail")
	quit(int(failed>0))
