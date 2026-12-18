# Private #2349 run: same regular editor path on exact stock and candidate.
# --headless-control is explicitly model-only; default needs an actual rendered window and Dummy audio.
extends "res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd"

const FairScale := preload("res://scripts/strategy/cutscene_timeline_scale.gd")
const PHASE_WAIT_MSEC := 70000
const HIDDEN_FRAMES := 12
const SHORT_PEAK_SHA := "6673557ed6fdcaff22cba98e345e7eb8ccbd08a035d1df8ed2d4b6ee9f62dad2"
const LONG_PEAK_SHA := "68128917d7445044a7571ff0e7203d3954473fca6c6e8c7e5c46cc4f345728df"
var _fair_model_only := false


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_fair_model_only = DisplayServer.get_name() == "headless"
	if AudioServer.get_driver_name() != "Dummy" or \
			(_fair_model_only and args != PackedStringArray(["--headless-control"])) or \
			(not _fair_model_only and not args.is_empty()):
		_halt("explicit headless-control or ordinary rendered editor with Dummy is required")
		return
	var profile := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if profile.is_empty() or not DirAccess.dir_exists_absolute(profile):
		_halt("owner profile unavailable")
		return
	var folder := profile.path_join("wav2349_fair_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder) or DirAccess.make_dir_absolute(folder) != OK:
		_halt("owner fixture directory unavailable")
		return
	_scratch = folder
	root.size = Vector2i(1366, 768)
	var a := folder.path_join("long.wav")
	var b := folder.path_join("short.wav")
	if not _write_fixture(a, 120) or not _write_fixture(b, 2) or \
			FileAccess.get_sha256(a) != LONG_SHA or FileAccess.get_sha256(b) != SHORT_SHA or \
			ResourceLoader.exists(a, "AudioStream") or ResourceLoader.exists(b, "AudioStream"):
		_halt("distinct external PCM16 inputs unavailable")
		return
	var result: Dictionary = await _fair_editor(a, b)
	if result.has("hold"):
		_halt(String(result.hold))
		return
	if FileAccess.get_sha256(a) != LONG_SHA or FileAccess.get_sha256(b) != SHORT_SHA or not _cleanup():
		_halt("source hash or fixture retirement failed")
		return
	var first_early: bool = result.first.before_long_done
	var back_early: bool = result.revisit.before_long_done
	var ordering := "inconsistent" if first_early != back_early else ("before_long" if first_early else "after_long")
	print("WAV2349_MULTI_OVERVIEW ", JSON.stringify({"result": result, "ordering": ordering, "model_only": _fair_model_only,
		"rendered_pixels": not _fair_model_only, "physical_mouse": false, "audio_capture": false,
		"project_save": false, "a_sha": LONG_SHA, "b_sha": SHORT_SHA, "pid": OS.get_process_id(),
		"display": DisplayServer.get_name(), "driver": AudioServer.get_driver_name()}))
	quit(2 if first_early != back_early else (0 if first_early else 1))


func _fair_editor(a: String, b: String) -> Dictionary:
	var board := WholeBoard.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var original := {"duration": 125.0, "layer_order": "free", "tracks": []}
	board.edit_shot(original)
	await process_frame
	var line: Control = board._timeline
	_fair_view(line)
	var x0: float = line.call("pixel", 0.0)
	var x1: float = line.call("pixel", 1.0 / float(line.FPS))
	var point := Vector2(x0 + minf(0.25, (x1 - x0) * 0.25),
		float(line.HEADER) + float(line.get("row_height")) * 0.5)
	var where := MediaPoint.at_point(line, point)
	var drop := {"cutscene_files": PackedStringArray([a, b])}
	if x1 <= x0 or where.get("layer") != 1 or not is_zero_approx(float(where.get("at", -1.0))) \
			or not line.call("_can_drop_data", point, drop) or board._media_import_thread != null:
		board.free()
		return {"hold": "real timeline intake unavailable"}
	var start := Time.get_ticks_usec()
	line.call("_drop_data", point, drop)
	if board._media_import_thread == null:
		board.free()
		return {"hold": "drop did not begin real media worker"}
	var deadline := Time.get_ticks_msec() + 10000
	while board._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	if board._media_import_thread != null:
		board._cancel_media_import()
		var clearing := Time.get_ticks_msec() + 3000
		while board._media_import_thread != null and Time.get_ticks_msec() < clearing:
			await process_frame
		board.free()
		return {"hold": "media worker did not settle"}
	var placed := Time.get_ticks_usec()
	var ia := _fair_index(board, a)
	var ib := _fair_index(board, b)
	var first_waves: Dictionary = line.get("_waveforms")
	if ia < 0 or ib < 0 or first_waves.size() != 2 or WavPath.resolved(String(first_waves.keys()[0])) != a \
			or not board._wav_drop_seed.is_empty() or board.get_edit_history().get("position") != 1 \
			or not board._canvas._playing.is_empty() or board._playing:
		board.free()
		return {"hold": "two ordinary drop rows, A-first overview and intact empty precise slot are required"}
	var first: Dictionary = await _fair_visible(board, line, a, b, start, ib)
	if first.is_empty() or float(first.get("long_analyzed_seconds", 0.0)) <= 0.0:
		board.free()
		return {"hold": "first short shape or concurrent long progress unavailable"}
	first.commit_observed_ms = float(placed - start) / 1000.0
	var retained: Variant = _fair_lookup(line, b)
	board.select_track(ia)
	line.call("scroll_to_time", 15.0)
	await process_frame
	board.select_track(ib)
	line.call("scroll_to_time", 0.0)
	if not is_same(retained, _fair_lookup(line, b)) or _fair_index(board, b) != ib \
			or board.get_edit_history().get("position") != 1 or board._playing:
		board.free()
		return {"hold": "selection or moving the timeline replaced the same WAV or changed edits"}
	if not (await _fair_visible(board, line, a, b, Time.get_ticks_usec(), ib)).has("first_observation_ms"):
		board.free()
		return {"hold": "short shape lost after selecting A and returning to B"}
	board.edit_shot({"duration": 5.0, "layer_order": "free", "tracks": []})
	await process_frame
	var vacated: Dictionary = line.get("_waveforms")
	if not vacated.is_empty() or _fair_index(board, b) != -1:
		board.free()
		return {"hold": "previous source was retained on the independent empty scene"}
	# Freeze both newly acquired waves before letting their round-robin run on scene return.
	line.set("show_waveform", false)
	board.edit_shot(original)
	_fair_view(line, false)
	var ib_again := _fair_index(board, b)
	var replay_a: Variant = _fair_lookup(line, a)
	var replay_b: Variant = _fair_lookup(line, b)
	if ib_again < 0 or replay_a == null or replay_b == null or is_same(retained, replay_b) \
			or not board._wav_drop_seed.is_empty():
		board.free()
		return {"hold": "return did not begin with fresh correct source state"}
	for _frame in HIDDEN_FRAMES:
		await process_frame
	if replay_a._offset != 0 or replay_b._offset != 0 or not replay_a.peaks.is_empty() \
			or not replay_b.peaks.is_empty() or board._playing or not board._canvas._playing.is_empty():
		board.free()
		return {"hold": "hidden two-WAV protection changed before re-enable"}
	var revisit_start := Time.get_ticks_usec()
	line.set("show_waveform", true)
	line.queue_redraw()
	var revisit: Dictionary = await _fair_visible(board, line, a, b, revisit_start, ib_again)
	if revisit.is_empty() or float(revisit.get("long_analyzed_seconds", 0.0)) <= 0.0 \
			or board._playing or not board._canvas._playing.is_empty():
		board.free()
		return {"hold": "revisited shape or long progress missing, or stray audio play"}
	var full: Dictionary = await _fair_all_peaks(replay_a, replay_b, revisit_start)
	if full.is_empty():
		board.free()
		return {"hold": "final 2 x 1024 peak hashes or analyzed source lengths disagree"}
	board.free()
	return {"first": first, "revisit": revisit, "revisit_clock_origin": "waveform_reenabled",
		"tracks": 2, "selected_return_kept_wave": true, "empty_other_scene_clean": true,
		"scene_revisit_correct": true, "hidden_frames_with_zero_pcm": HIDDEN_FRAMES, "final_peaks": full}


func _fair_view(line: Control, want_wave := true) -> void:
	line.set("show_waveform", want_wave)
	line.set("hide_waveform_name", true)
	line.set("absolute_waveform", false)
	var width: float = line.call("_timeline_width")
	line.call("set_scale_level", FairScale.nearest(width / (5.0 * float(line.FPS))), 0.0)
	line.call("scroll_to_time", 0.0)


func _fair_index(board: Control, path: String) -> int:
	var tracks: Array = board.get("shot").get("tracks", [])
	for i: int in tracks.size():
		if tracks[i].get("kind") == "audio" and WavPath.resolved(String(tracks[i].source)) == path:
			return i
	return -1


func _fair_lookup(line: Control, path: String) -> Variant:
	var waves: Dictionary = line.get("_waveforms")
	return waves.get(path, waves.get(ProjectSettings.localize_path(path)))


# The clock records observation of the first correct positive portion, not when all 1024 peaks finish.
func _fair_visible(board: Control, line: Control, a: String, b: String, start: int, index: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + PHASE_WAIT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var short_wave: Variant = _fair_lookup(line, b)
		var long_wave: Variant = _fair_lookup(line, a)
		if short_wave == null or long_wave == null or not _visible_prefix_has_peak(line, b) \
				or short_wave.analyzed < 0.43 or not is_equal_approx(float(short_wave.seconds), 2.0) \
				or not is_equal_approx(float(long_wave.seconds), 120.0):
			continue
		var pixels := {}
		if not _fair_model_only:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			pixels = _fair_pixels(img, board, line, index)
			if not pixels.get("shape", false):
				continue
		return {"first_observation_ms": float(Time.get_ticks_usec() - start) / 1000.0,
			"before_long_done": not long_wave.done, "long_analyzed_seconds": long_wave.analyzed,
			"short_analyzed_seconds": short_wave.analyzed, "pixels": pixels}
	return {}


func _fair_all_peaks(long_wave: Variant, short_wave: Variant, from_us: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + PHASE_WAIT_MSEC
	while (not long_wave.done or not short_wave.done) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not long_wave.done or not short_wave.done or not is_equal_approx(float(long_wave.analyzed), 120.0) \
			or not is_equal_approx(float(short_wave.analyzed), 2.0):
		return {}
	var long_sha := _fair_peak_sha(long_wave.peaks)
	var short_sha := _fair_peak_sha(short_wave.peaks)
	if long_sha != LONG_PEAK_SHA or short_sha != SHORT_PEAK_SHA:
		return {}
	return {"long_columns": 1024, "short_columns": 1024, "long_sha": long_sha, "short_sha": short_sha,
		"both_complete_observed_ms": float(Time.get_ticks_usec() - from_us) / 1000.0}


# Compare every positive envelope peak with independently calculated little-endian float32 bytes.
func _fair_peak_sha(peaks: PackedFloat32Array) -> String:
	if peaks.size() != 1024:
		return ""
	var bytes := PackedByteArray()
	bytes.resize(peaks.size() * 4)
	for i: int in peaks.size():
		bytes.encode_float(i * 4, peaks[i])
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK:
		return ""
	return digest.finish().hex_encode()


# Take samples on both sides of the center, away from borders, playhead and the filename.
# Peak [0.22, 0.48) is loud in the existing immutable fixture; [0.00, 0.22) is silent.
func _fair_pixels(img: Image, board: Control, line: Control, index: int) -> Dictionary:
	if img == null or img.is_empty():
		return {}
	var track: Dictionary = board.get("shot").tracks[index]
	var slot: int = line.call("layer_slot", int(track.layer))
	if slot < 0:
		return {}
	var rect: Rect2 = line.call("_band_rect", track, float(line.HEADER) + slot * float(line.get("row_height")))
	var xf := root.get_final_transform() * line.get_global_transform_with_canvas()
	var up := rect.get_center().y - rect.size.y * 0.26
	var down := rect.get_center().y + rect.size.y * 0.26
	var seen: Array[int] = [0, 0]
	var points: Array[int] = [0, 0]
	for zone: int in 2:
		var span := Vector2(0.28, 0.40) if zone == 0 else Vector2(0.09, 0.18)
		var xlo: float = line.call("pixel", float(track.start) + span.x)
		var xhi: float = line.call("pixel", float(track.start) + span.y)
		var minimum := ceili((xf * Vector2(xlo, up)).x)
		var maximum := floori((xf * Vector2(xhi, up)).x)
		var y1 := floori((xf * Vector2(xlo, up)).y)
		var y2 := floori((xf * Vector2(xlo, down)).y)
		if minimum < 1 or maximum >= img.get_width() - 1 or maximum - minimum < 5 or \
				y1 < 1 or y2 >= img.get_height() - 1 or y1 >= y2:
			return {}
		for x: int in range(minimum, maximum):
			var upper := img.get_pixel(x, y1)
			var lower := img.get_pixel(x, y2)
			if minf(upper.g, lower.g) >= 0.46 and minf(upper.b, lower.b) >= 0.44:
				seen[zone] += 1
			points[zone] += 1
	return {"shape": seen[0] >= 4 and seen[1] == 0, "loud_columns": seen[0], "silent_columns": seen[1],
		"columns": points, "viewport": [img.get_width(), img.get_height()]}
