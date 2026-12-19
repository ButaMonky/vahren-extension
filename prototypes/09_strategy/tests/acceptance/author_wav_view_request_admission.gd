# #2349 / V5b: actual ordinary Timeline request admission; no pixels, actual audio, or physical input.
# The same source is used on A1/A2; B is a physically different, separately identified WAV.
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Prepared := preload("res://scripts/strategy/cutscene_wav_drop_prepared.gd")
const Pos := preload("res://scripts/strategy/cutscene_media_position.gd")
const RATE := 48000
const DURATION := 125.0
const PREFIX := "WAV2349_V5B_ADMISSION "
const NO_DEVICE := "res://tests/acceptance/private_2441_audio_no_device.gd"
var _root_dir := ""
var _checks: Dictionary = {}
var _stale: Dictionary = {}
var _b: Control
var _line: Control


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var mode := OS.get_cmdline_user_args()
	var profile := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().trim_suffix("/")
	var expected := OS.get_environment("DOT2_WAVE2441_OWNED_USER_DATA").replace("\\", "/").simplify_path().trim_suffix("/")
	var audio := root.get_node_or_null("Audio")
	var native: Variant = audio.get("native") if audio != null else null
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or mode.size() != 1 \
			or mode[0] not in ["stock", "candidate"] or expected.is_empty() or profile != expected \
			or audio == null or audio.get_script().resource_path != NO_DEVICE \
			or ProjectSettings.get_setting("autoload/Audio", "") != "*" + NO_DEVICE \
			or audio.get_meta(&"dot2_wave2441_no_device_admitted", false) != true \
			or audio.get("offline") != true or native == null or int(native.call("sample_rate")) != 48000:
		await _halt("own same-process headless Dummy noDevice precondition")
		return
	_root_dir = profile.path_join("v5b-window-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.dir_exists_absolute(_root_dir) or FileAccess.file_exists(_root_dir) or DirAccess.make_dir_absolute(_root_dir) != OK:
		_root_dir = ""
		await _halt("unique actual PCM scratch is unavailable")
		return
	var a := Prepared.resolved(_root_dir.path_join("shared-A.wav"))
	var b := Prepared.resolved(_root_dir.path_join("other-B.wav"))
	if not _fixture(a, RATE * 120) or not _fixture(b, RATE, true) \
			or FileAccess.get_size(a) != 23040044 or FileAccess.get_size(b) != 192044 \
			or ResourceLoader.exists(a, "AudioStream") or ResourceLoader.exists(b, "AudioStream"):
		await _halt("actual isolated PCM16 inputs did not materialize")
		return
	var a_sha := FileAccess.get_sha256(a)
	var b_sha := FileAccess.get_sha256(b)
	if a_sha.length() != 64 or b_sha.length() != 64 or a_sha == b_sha:
		await _halt("physical fixture SHA did not distinguish source B")
		return
	print(PREFIX + JSON.stringify({"stage":"ready", "pid":OS.get_process_id(), "role":mode[0],
		"meta_sha_a":a_sha, "meta_sha_b":b_sha, "physical_input":false, "rendered":false, "audible":false}))
	root.size = Vector2i(1600, 900)
	_b = Board.new()
	root.add_child(_b)
	_b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_b.call("edit_shot", _empty_shot())
	await process_frame
	_line = _b.get("_timeline") as Control
	if _line == null:
		await _halt("ordinary Timeline missing")
		return
	# Seed B first. The two same-source A drops leave the canonical most recently added seed on A2.
	for item in [[b, 3], [a, 1], [a, 2]]:
		if not await _drop_one(String(item[0]), int(item[1])):
			await _halt("normal drop did not add the expected external PCM audio row")
			return
	var i1 := _find_track(1, a)
	var i2 := _find_track(2, a)
	var ib := _find_track(3, b)
	if mini(i1, mini(i2, ib)) < 0 or i1 == i2:
		await _halt("normal authored band identity no longer matches A1/A2/B")
		return
	var a1 := _track(i1)
	var a2 := _track(i2)
	var other := _track(ib)
	var seed: Dictionary = _b.get("_wav_drop_seed")
	var canvas := _b.get("_canvas") as Control
	var sounds: Dictionary = canvas.get("_sounds") if canvas != null else {}
	if seed.is_empty() or seed.get("source") != a or String(seed.get("track_id", "")) != String(a2.id) \
			or not seed.get("stream") is AudioStreamWAV or not is_same(sounds.get(a), seed.get("stream")):
		await _halt("ordinary window seed or re-usable playback resource is not from A2")
		return
	var stream: AudioStreamWAV = seed.stream
	var original_history: Dictionary = _b.call("get_edit_history")
	if not await _drain():
		await _halt("could not separate cold-drop generation from the explicit queued-window probe")
		return

	# Stock collects A1 here then starts its actual Thread despite a newer selected A2.
	_b.call("select_track", i1)
	if not _queue(a1, 88.0):
		await _halt("A1 did not create the ordinary pending window before same-source selection switch")
		return
	_b.call("select_track", i2)
	if String((_b.call("_current") as Dictionary).get("id")) != String(a2.id):
		await _halt("same-source A2 selection did not change")
		return
	_consume_stale("same_source_switch", a1)
	if not await _drain():
		await _halt("same-source stale/empty worker retirement")
		return
	if not _queue(a2, 90.0):
		await _halt("necessary A2 request did not reach the same normal owner")
		return
	_checks["selected_a2_still_reads"] = _consume_valid(a2)
	if not await _drain():
		await _halt("A2 actual request did not retire")
		return
	_checks["selected_a2_result_and_stream"] = _verified_a_window(a2, a, stream, 24000, 0.625)

	# A1 is queued by its own selection; switching to a different source permits ONLY A2 fallback.
	_b.call("select_track", i1)
	if not _queue(a1, 86.0):
		await _halt("A1 did not queue before different-source selection")
		return
	_b.call("select_track", ib)
	if String((_b.call("_current") as Dictionary).get("id")) != String(other.id) \
			or Prepared.resolved(String((_b.call("_current") as Dictionary).source)) != b:
		await _halt("the selected role is not the distinct B source")
		return
	_consume_stale("different_source_switch", a1)
	if not await _drain():
		await _halt("different-source worker/empty queue retirement")
		return
	if not _queue(a2, 0.0):
		await _halt("selecting a different source must not forbid the still-valid A2 seed origin")
		return
	_checks["distinct_source_keeps_valid_seed_request"] = _consume_valid(a2)
	if not await _drain():
		await _halt("fallback A2 request did not retire")
		return
	var wave_a: Variant = _line.call("_audio_waveform", a2)
	var wave_b: Variant = _line.call("_audio_waveform", other)
	_checks["distinct_source_a_is_not_b"] = _verified_a_window(a2, a, stream, 24000, 0.35) \
		and wave_a != null and wave_b != null and not is_same(wave_a, wave_b) \
		and (_line.call("_visible_wav_tile", other) as Dictionary).is_empty()

	# While no view frame has run, A1 -> A2 -> A1 permits A1, not a blanket cancel on any selection.
	_b.call("select_track", i1)
	if not _queue(a1, 91.0):
		await _halt("valid revisit request missing")
		return
	_b.call("select_track", i2)
	_b.call("select_track", i1)
	_checks["same_owner_revisit_not_blanket_cancelled"] = _consume_valid(a1)
	if not await _drain():
		await _halt("valid A1 revisit retirement")
		return
	_checks["same_owner_revisit_shape_and_source"] = _verified_a_window(a1, a, stream, 24000, 0.625)
	_checks["normal_files_history_and_no_audio_playback"] = FileAccess.get_sha256(a) == a_sha \
		and FileAccess.get_sha256(b) == b_sha and _b.call("get_edit_history") == original_history \
		and not bool(_b.get("_playing")) and (_b.get("_canvas").get("_playing") as Dictionary).is_empty()

	# Ordinary scene change must invalidate queued work and old source before returning to another scene.
	if not _queue(a1, 92.0):
		await _halt("pre-switch generation request missing")
		return
	var before := int(_line.get("_wav_view_generation"))
	_b.call("edit_shot", _empty_shot())
	_line.call("_advance_wav_view")
	_checks["scene_switch_retires_original_generation"] = int(_line.get("_wav_view_generation")) > before \
		and (_line.get("_wav_view_request") as Dictionary).is_empty() and _line.get("_wav_view_worker") == null \
		and (_b.get("_wav_drop_seed") as Dictionary).is_empty()
	if not await _clean():
		await _halt("exact owned process state did not retire")
		return
	var guards := _checks.size() == 10 and _checks.values().count(true) == 10
	var old_only := _stale.size() == 2 and _stale.get("same_source_switch") == true and _stale.get("different_source_switch") == true
	var new_only := _stale.size() == 2 and _stale.get("same_source_switch") == false and _stale.get("different_source_switch") == false
	var status := 1 if guards and old_only else (0 if guards and new_only else 2)
	print(PREFIX + JSON.stringify({"stage":"result", "pid":OS.get_process_id(), "role":mode[0],
		"exact_stale_started":_stale, "all_protections":_checks, "owned_retired":true,
		"diagnostic_only":true, "actual_pixels":false, "physical_audio":false, "exit":status}))
	quit(status)


func _empty_shot() -> Dictionary:
	return {"duration": DURATION, "layer_order": "free", "tracks": []}


func _drop_one(path: String, layer: int) -> bool:
	if _b.get("_media_import_thread") != null:
		return false
	_line.set("_scale_level", 18)
	_line.set("_drag_scale", float(_line.call("_timeline_width")) / 60.0)
	_line.call("scroll_to_time", 0.0)
	# Existing acceptance uses the ordinary import target generated by Timeline _drop_data.
	var p0: float = _line.call("pixel", 0.0)
	var p1: float = _line.call("pixel", 1.0 / float(_line.FPS))
	var row_slot: int = _line.call("layer_slot", layer)
	if row_slot < 0:
		return false
	var point := Vector2(p0 + minf(0.25, 0.25 * (p1 - p0)),
		float(_line.HEADER) + (float(row_slot) + 0.5) * float(_line.get("row_height")))
	var dest := Pos.at_point(_line, point)
	var d := {"cutscene_files":PackedStringArray([path])}
	if p1 <= p0 or int(dest.get("layer", -1)) != layer or not is_zero_approx(float(dest.get("at", -1.0))) \
			or not _line.call("_can_drop_data", point, d):
		return false
	_line.call("_drop_data", point, d)
	if _b.get("_media_import_thread") == null:
		return false
	var stop := Time.get_ticks_msec() + 12000
	while _b.get("_media_import_thread") != null and Time.get_ticks_msec() < stop:
		await process_frame
	return _b.get("_media_import_thread") == null and _find_track(layer, path) >= 0


func _find_track(layer: int, path: String) -> int:
	var tracks: Array = _b.get("shot").get("tracks", [])
	for i in tracks.size():
		var track: Dictionary = tracks[i]
		if track.kind == "audio" and int(track.layer) == layer and Prepared.resolved(String(track.source)) == path:
			return i
	return -1


func _track(i: int) -> Dictionary:
	return _b.get("shot").tracks[i]


func _queue(track: Dictionary, at: float) -> bool:
	if _line.get("_wav_view_worker") != null or not (_line.get("_wav_view_request") as Dictionary).is_empty():
		return false
	_line.set("_drag_scale", float(_line.call("_timeline_width")) / 60.0)
	_line.call("scroll_to_time", at)
	_line.call("_visible_wav_tile", track)
	var request: Dictionary = _line.get("_wav_view_request")
	return not request.is_empty() and request.get("track") == track.id \
		and request.get("source") == Prepared.resolved(String(track.source)) \
		and int(request.get("generation", -1)) == int(_line.get("_wav_view_generation"))


func _consume_stale(case_name: String, old: Dictionary) -> void:
	# Same callback stack as the selection: no frame may replace the queued source first.
	_line.call("_advance_wav_view")
	var running: Dictionary = _line.get("_wav_view_running")
	_stale[case_name] = _line.get("_wav_view_worker") != null
	_checks[case_name + "_ownership"] = (_line.get("_wav_view_request") as Dictionary).is_empty() \
		and (running.is_empty() if not _stale[case_name] else running.get("track") == old.id)


func _consume_valid(track: Dictionary) -> bool:
	_line.call("_advance_wav_view")
	return _line.get("_wav_view_worker") != null and _line.get("_wav_view_running").get("track") == track.id


func _drain() -> bool:
	var end := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < end:
		_line.call("_advance_wav_view")
		if _line.get("_wav_view_worker") == null and (_line.get("_wav_view_request") as Dictionary).is_empty():
			return true
		await process_frame
	return false


func _verified_a_window(track: Dictionary, a: String, stream: AudioStreamWAV, amp: int, fraction: float) -> bool:
	var tile: Dictionary = _line.call("_visible_wav_tile", track)
	if tile.is_empty() or tile.get("source") != a or not is_same(tile.get("stream"), stream):
		return false
	var peaks: PackedInt32Array = tile.peaks.maxima
	return peaks.size() > 8 and peaks[clampi(roundi(peaks.size() * fraction), 0, peaks.size() - 1)] == amp


func _clean() -> bool:
	if is_instance_valid(_b):
		if _b.get("_media_import_thread") != null:
			_b.call("_cancel_media_import")
			var end := Time.get_ticks_msec() + 9000
			while _b.get("_media_import_thread") != null and Time.get_ticks_msec() < end:
				await process_frame
			if _b.get("_media_import_thread") != null:
				return false
		if is_instance_valid(_line) and not await _drain():
			return false
		_b.free()
		_b = null
		_line = null
		await process_frame
	if _root_dir.is_empty():
		return true
	var ok := true
	for name: String in ["shared-A.wav", "other-B.wav"]:
		var p := _root_dir.path_join(name)
		if FileAccess.file_exists(p):
			ok = DirAccess.remove_absolute(p) == OK and ok
	if DirAccess.dir_exists_absolute(_root_dir):
		ok = DirAccess.remove_absolute(_root_dir) == OK and ok
	if ok:
		_root_dir = ""
	return ok


func _halt(why: String) -> void:
	var retired := await _clean()
	print(PREFIX + JSON.stringify({"stage":"hold", "pid":OS.get_process_id(), "why":why,
		"diagnostic_only":true, "owned_retired":retired, "exit":2}))
	quit(2)


func _fixture(path: String, frames: int, altered := false, bad_type := false) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + 4 * frames)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(3 if bad_type else 1)
	f.store_16(2)
	f.store_32(RATE)
	f.store_32(RATE * 4)
	f.store_16(4)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(4 * frames)
	for segment in (2 if frames >= RATE * 120 else 1):
		var pcm := PackedByteArray()
		pcm.resize(RATE * 4)
		for i in RATE:
			var band := 0 if i < 10560 else (1 if i < 23040 else (2 if i < 35040 else 3))
			var amp: int = ([0, 24000, 9400, 2500] if segment == 0 else [0, 9400, 24000, 2500])[band]
			if altered:
				amp /= 2
			var sample := amp if (i & 1) == 0 else -amp
			pcm.encode_s16(i * 4, sample)
			pcm.encode_s16(i * 4 + 2, -sample)
		for j in (90 if segment == 0 and frames >= RATE * 120 else (30 if segment == 1 else 1)):
			f.store_buffer(pcm)
	f.close()
	return true
