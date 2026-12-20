# #2349: 混在時に選択済みPCMの先頭だけ、先行圧縮帯の全解析を待たせない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Wave := preload("res://scripts/strategy/cutscene_waveform.gd")
const Fixtures := preload("res://tests/editor_cutscene_waveform.gd")
var _board: Control
var _line: Control
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("MIXED_WAV_FIRST ", label, " ", condition)


func _write_pcm(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	const FRAMES := 24000
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + FRAMES * 2)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(1)
	f.store_32(24000)
	f.store_32(48000)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(FRAMES * 2)
	var pcm := PackedByteArray()
	pcm.resize(FRAMES * 2)
	for i in FRAMES:
		pcm.encode_s16(i * 2, roundi(sin(i * TAU * 220.0 / 24000.0) * 16000.0))
	f.store_buffer(pcm)
	f.close()
	return true


func _run() -> void:
	var stem := "user://issue2349-mixed-first-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	var mp3 := ProjectSettings.globalize_path(stem + ".mp3")
	var wav := ProjectSettings.globalize_path(stem + ".wav")
	var f := FileAccess.open(mp3, FileAccess.WRITE)
	if f == null or not _write_pcm(wav):
		quit(1)
		return
	var mp3_bytes := Marshalls.base64_to_raw(Fixtures.TONE_MP3)
	for _block in 64:
		f.store_buffer(mp3_bytes)
	f.close()
	_board = Board.new()
	root.add_child(_board)
	await process_frame
	_line = _board.get("_timeline")
	for mode: String in ["選択", "非表示", "別選択", "オフセット"]:
		await _exercise(mp3, wav, mode)
	_board.queue_free()
	await process_frame
	DirAccess.remove_absolute(mp3)
	DirAccess.remove_absolute(wav)
	print("MIXED_WAV_FIRST_RESULT ", _checks - _failures, "/", _checks)
	quit(int(_failures > 0))


func _exercise(mp3: String, wav: String, mode: String) -> void:
	_board.edit_shot({"duration": 130.0, "layer_order": "free", "tracks": []})
	_line.set("show_waveform", mode == "選択")
	_board.call("_import_dropped_media", PackedStringArray([mp3, wav]), {"layer": 1, "at": 0.0})
	var deadline := Time.get_ticks_msec() + 10000
	while _board.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	var tracks: Array = _board.get("shot").tracks
	_check(tracks.size() == 2, mode + "：通常一括取り込み")
	if tracks.size() != 2:
		return
	_line.set_process(false)
	var wav_src: String = tracks[1].source
	var mp3_src: String = tracks[0].source
	var waves: Dictionary = _line.get("_waveforms")
	var pcm: Variant = waves.get(wav_src)
	var first: Variant = waves.get(mp3_src)
	var canvas: Control = _board.get("_canvas")
	var stream: Variant = canvas.get("_sounds").get(wav_src)
	_check(_board.get("selected") == 1 and stream is AudioStreamWAV,
		mode + "：元の選択と再生準備")
	if mode == "別選択":
		_board.call("select_track", 0)
		_line.set("show_waveform", true)
	if mode == "オフセット":
		tracks[1]["source_in"] = 0.5
		_line.set("show_waveform", true)
	for _frame in 14:
		_line.call("_process", 0.0)
		_line.set_process(false)
		await process_frame
	_check(not first.done, mode + "：先頭MP3の全解析をまだ終えていない")
	if mode == "選択":
		_check(pcm.analyzed >= 0.12 and pcm.analyzed < 0.40,
			"選択したPCMの短い先頭だけを先に出す")
		_check(is_same(stream, canvas.get("_sounds").get(wav_src)), "元のPCM再生資源を維持")
		var reference := Wave.new(wav_src)
		while not reference.done:
			reference.advance()
		while not pcm.done:
			pcm.advance()
		_check(pcm.peaks == reference.peaks and pcm.analyzed == reference.analyzed, "最後のピーク配列が完全一致")
		_board.call("_remove_track_at", 1)
		_check(not _line.get("_waveforms").has(wav_src), "帯削除後に古い波形を映さない")
	else:
		_check(pcm.analyzed == 0.0, mode + "：先行処理を増やさない")
