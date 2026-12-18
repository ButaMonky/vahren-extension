# #2349: ordinary Inspector opens a settled WAV without creating a PCM stream.
# Use a fresh owned external scratch directory, Dummy audio, and no game save.
extends "res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd"

const BIG_SECONDS := 180
const BIG_BYTES := 34560044
const TRACK_ID := "metadata_wav"
const TRACK_START := 1.0
const TRACK_END := 185.0
const TRIM := 0.5
const SOURCE_END := TRACK_START + float(BIG_SECONDS) - TRIM


class ReceiptBoard extends WholeBoard:
	var first_inspector_usec := -1

	func _refresh_audio_source_end() -> void:
		var before := Time.get_ticks_usec()
		super._refresh_audio_source_end()
		if _audio_source_end_info != null and first_inspector_usec < 0:
			first_inspector_usec = Time.get_ticks_usec() - before


func _run() -> void:
	if OS.get_cmdline_user_args() != PackedStringArray() or AudioServer.get_driver_name() != "Dummy":
		_halt("explicit owned Dummy run only")
		return
	var outside := OS.get_environment("DOT2_WAV_SOURCE_END_OWNED_SCRATCH")
	if not outside.is_absolute_path() or outside.begins_with("res://") or outside.begins_with("user://"):
		_halt("external owned scratch must be explicitly supplied")
		return
	outside = WavPath.resolved(outside)
	if not DirAccess.dir_exists_absolute(outside) or outside == outside.get_base_dir():
		_halt("external scratch location is unavailable")
		return
	var owned := outside.path_join("wav2349_source_end_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if FileAccess.file_exists(owned) or DirAccess.dir_exists_absolute(owned) or DirAccess.make_dir_absolute(owned) != OK:
		_halt("unique external fixture folder could not be created")
		return
	_scratch = owned
	var exact := owned.path_join("long.wav")
	var not_plain := owned.path_join("short-padding.wav")
	if not _write_fixture(exact, BIG_SECONDS) or FileAccess.get_size(exact) != BIG_BYTES or not _insert_junk(exact, not_plain):
		_halt("canonical and same-length JUNK long WAV were not both generated")
		return
	var exact_sha := FileAccess.get_sha256(exact)
	var junk_sha := FileAccess.get_sha256(not_plain)
	if exact_sha.length() != 64 or junk_sha.length() != 64 or exact_sha == junk_sha \
			or ResourceLoader.exists(exact, "AudioStream") or ResourceLoader.exists(not_plain, "AudioStream"):
		_halt("distinct external PCM fixtures are required")
		return
	var positives: Dictionary = await _check_settled(exact, true)
	var fallback: Dictionary = await _check_settled(not_plain, false)
	if positives.is_empty() or fallback.is_empty() \
			or FileAccess.get_sha256(exact) != exact_sha or FileAccess.get_sha256(not_plain) != junk_sha:
		_halt("Inspector/ordinary playback setup or immutable fixtures failed")
		return
	var stock_deliberate: bool = not positives.cold_view and not positives.cold_revisit
	var accepted: bool = positives.cold_view and positives.cold_revisit
	if not _cleanup():
		_halt("owned fixture retirement failed")
		return
	print("WAV2349_SOURCE_END_METADATA " + JSON.stringify({
		"positives": positives, "junk_fallback": fallback, "canonical_sha": exact_sha, "junk_sha": junk_sha,
		"metadata_only": accepted, "real_audio_output": false, "physical_mouse": false,
		"rendered_pixels": false, "project_save": false, "clock_scope": "inspector_callback_only",
		"natural_old_red": stock_deliberate}))
	quit(0 if accepted else (1 if stock_deliberate else 2))


func _check_settled(path: String, expect_optional_fast_path: bool) -> Dictionary:
	var board := ReceiptBoard.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board._timeline.show_waveform = false
	board._settings_open = true
	var scene := _one_track(path)
	board.edit_shot(scene)
	var first_us := board.first_inspector_usec
	var key := WholeBoard.Canvas.Rig.image_path(WholeBoard.Canvas.SOURCE_BASE, path)
	if first_us < 0 or not _valid_end(board) or board._playing or not board._canvas._playing.is_empty() or board._timeline.show_waveform:
		board.free()
		return {}
	var cold_view: bool = not board._canvas._sounds.has(key)
	var was_loaded: AudioStream = board._canvas._sounds.get(key)
	if not cold_view and not _normal_stream(was_loaded):
		board.free()
		return {}
	board._audio_source_end_jump.pressed.emit()
	if not is_equal_approx(board.time, SOURCE_END) or board._playing or not board._canvas._playing.is_empty() \
			or cold_view != (not board._canvas._sounds.has(key)):
		board.free()
		return {}
	board.edit_shot({"duration": 1.0, "layer_order": "free", "tracks": []})
	board.edit_shot(scene)
	if not _valid_end(board) or board._playing:
		board.free()
		return {}
	var cold_revisit: bool = not board._canvas._sounds.has(key)
	var loaded_on_revisit: AudioStream = board._canvas._sounds.get(key)
	if not expect_optional_fast_path and (cold_view or cold_revisit or not _normal_stream(loaded_on_revisit)):
		board.free()
		return {}
	board.seek(TRACK_START + 1.0)
	board._toggle()
	board.set_process(false)
	await process_frame
	var player: AudioStreamPlayer = board._canvas._playing.get(TRACK_ID)
	var after: AudioStream = board._canvas._sounds.get(key)
	if player == null or not board._playing or not player.playing or not _normal_stream(after) \
			or player.stream != after or (loaded_on_revisit != null and loaded_on_revisit != after):
		board.free()
		return {}
	board._refresh_audio_source_end()
	if not _valid_end(board) or board._canvas._sounds.get(key) != after:
		board.free()
		return {}
	# The original clip extends past the audio. The usual playback/seek still stops at the source end.
	board.seek(SOURCE_END + 0.1)
	if board._canvas._playing.has(TRACK_ID) or board._canvas._sounds.get(key) != after:
		board.free()
		return {}
	board.pause()
	var passed: bool = not board._playing and board._canvas._playing.is_empty() \
		and board.shot.tracks.size() == 1 and String(board.shot.tracks[0].source) == path \
		and is_equal_approx(float(board.shot.tracks[0].source_in), TRIM) \
		and int(board.get_edit_history().get("position", -1)) == 0
	var out := {"cold_view": cold_view, "cold_revisit": cold_revisit, "first_inspector_usec": first_us,
		"same_end": SOURCE_END, "stream_type": "AudioStreamWAV", "owner_player_and_hot_cache": true,
		"normal_stop_after_source": true, "no_edits": passed}
	board.free()
	return out if passed else {}


func _one_track(path: String) -> Dictionary:
	return {"duration": TRACK_END, "layer_order": "free",
		"tracks": [{"id": TRACK_ID, "kind": "audio", "source": path, "source_in": TRIM,
			"layer": 1, "start": TRACK_START, "end": TRACK_END,
			"properties": {"volume": 100.0}, "keys": {}}]}


func _valid_end(board: WholeBoard) -> bool:
	return board._audio_source_end_info != null and board._audio_source_end_jump != null \
		and not board._audio_source_end_jump.disabled and is_equal_approx(board._audio_source_end_at, SOURCE_END) \
		and board._audio_source_end_info.text == ("音源の終わり　%.3f 秒" % SOURCE_END)


func _normal_stream(stream: AudioStream) -> bool:
	var wav := stream as AudioStreamWAV
	return wav != null and wav.mix_rate == 48000 and wav.stereo \
		and wav.format == AudioStreamWAV.FORMAT_16_BITS and is_equal_approx(wav.get_length(), float(BIG_SECONDS))


func _insert_junk(original: String, output: String) -> bool:
	var f := FileAccess.open(original, FileAccess.READ)
	var g := FileAccess.open(output, FileAccess.WRITE)
	if f == null or g == null:
		return false
	var fmt := f.get_buffer(36)
	if fmt.size() != 36 or fmt.get_string_from_ascii().substr(0, 4) != "RIFF":
		return false
	fmt.encode_u32(4, BIG_BYTES + 12 - 8)
	g.store_buffer(fmt)
	g.store_buffer(PackedByteArray([74, 85, 78, 75, 4, 0, 0, 0, 128, 129, 130, 131]))
	var remaining := BIG_BYTES - 36
	while remaining > 0:
		var count := mini(1024 * 1024, remaining)
		var chunk := f.get_buffer(count)
		if chunk.size() != count:
			return false
		g.store_buffer(chunk)
		remaining -= count
	f.close()
	g.close()
	return FileAccess.get_size(output) == BIG_BYTES + 12
