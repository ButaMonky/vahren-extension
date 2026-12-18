# 私有 #2349 multi-drop 計測。入力2本、正式Timeline/Inspector/Canvas、再生と画素は呼ばない。
extends SceneTree

const WholeBoard := preload("res://scripts/strategy/cutscene_editor.gd")
const MediaPoint := preload("res://scripts/strategy/cutscene_media_position.gd")
const WavPath := preload("res://scripts/strategy/cutscene_wav_drop_prepared.gd")
const SHORT_SHA := "4fece9df210d834d58b90f6d15d898d7432012bbfc1b0a448d3f5eeeb564efca"
const LONG_SHA := "c460fa7313234b81437ed77d80e690d70a4f8c5bfd2fdac66048798fcf0de48a"
var _scratch := ""

class AdmissionBoard extends WholeBoard:
	var timing_armed := false
	var in_ready_poll := false
	var commit_timing: Array[Dictionary] = []
	var inspector: Array[Dictionary] = []

	func _poll_media_import() -> void:
		var pending: Thread = _media_import_thread
		var capture := timing_armed and pending != null and not pending.is_alive()
		if not capture:
			super._poll_media_import()
			return
		in_ready_poll = true
		var started := Time.get_ticks_usec()
		super._poll_media_import()
		var finished := Time.get_ticks_usec()
		in_ready_poll = false
		commit_timing.append({"begin_us":started,"end_us":finished,"track_count":shot.tracks.size()})

	func _refresh_audio_source_end() -> void:
		if not in_ready_poll or _audio_source_end_info == null:
			super._refresh_audio_source_end()
			return
		var t: Dictionary = _current()
		var src := String(t.get("source",""))
		var key := Canvas.Rig.image_path(Canvas.SOURCE_BASE, src)
		var old_stream: AudioStream = _canvas._sounds.get(key)
		var before_id := old_stream.get_instance_id() if is_instance_valid(old_stream) else 0
		# 偽物/追加ロードを入れずに本番関数の呼び出し前後だけを採る。
		var begun := Time.get_ticks_usec()
		super._refresh_audio_source_end()
		var ended := Time.get_ticks_usec()
		var new_stream: AudioStream = _canvas._sounds.get(key)
		var after_id := new_stream.get_instance_id() if is_instance_valid(new_stream) else 0
		inspector.append({"source":src,"track":String(t.get("id","")), "begin_us":begun,"end_us":ended,
			"before_stream":before_id,"after_stream":after_id,"audio_end":_audio_source_end_at,
			"end_button_disabled":_audio_source_end_jump.disabled,"stream_bytes_read_in_probe":0,
			"godot_wav_stream":new_stream is AudioStreamWAV,
			"stock_wav_stream_seconds":new_stream.get_length() if is_instance_valid(new_stream) else -1.0})


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not (args == PackedStringArray(["--headless-control"]) \
			and DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy"):
		_halt("unknown arguments or invalid explicit headless lane"); return
	var profile := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if profile.is_empty() or not DirAccess.dir_exists_absolute(profile):
		_halt("own runner user data unavailable"); return
	var doc := profile.path_join("wav2349_batch2_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if FileAccess.file_exists(doc) or DirAccess.dir_exists_absolute(doc) or DirAccess.make_dir_absolute(doc) != OK:
		_halt("unique scratch unavailable"); return
	_scratch = doc
	root.size = Vector2i(1366,768)
	var s := doc.path_join("short.wav")
	var l := doc.path_join("long.wav")
	if not _write_fixture(s,2) or not _write_fixture(l,120) \
			or FileAccess.get_size(s) != 384044 or FileAccess.get_size(l) != 23040044 \
			or FileAccess.get_sha256(s) != SHORT_SHA or FileAccess.get_sha256(l) != LONG_SHA:
		_halt("generated fixture SHA mismatch"); return
	var with_junk := doc.path_join("short-padding.wav")
	if not _create_junk_wav(s, with_junk):
		_halt("fresh approved JUNK fixture"); return
	# This test is about the external WAV loader, not an imported AudioStream resource cache.
	if ResourceLoader.exists(s,"AudioStream") or ResourceLoader.exists(l,"AudioStream") or ResourceLoader.exists(with_junk,"AudioStream"):
		_halt("external stock decoder route is not admitted"); return
	var sl: Dictionary = await _batch(PackedStringArray([s,l]), l)
	if sl.is_empty():
		_halt("short/long actual commit or ownership"); return
	var ls: Dictionary = await _batch(PackedStringArray([l,s]), s)
	if ls.is_empty():
		_halt("long/short actual commit or ownership"); return
	var fallback: Dictionary = await _batch(PackedStringArray([with_junk,l]), l)
	if fallback.is_empty() or FileAccess.get_sha256(s) != SHORT_SHA or FileAccess.get_sha256(l) != LONG_SHA:
		_halt("fallback commit or immutable authored file changed"); return
	var primary_long_once := _cold_lengths(sl, l) == 1
	var primary_short_once := _cold_lengths(ls, s) == 1
	var pad_unchanged := _cold_lengths(fallback, l) == 2
	var result := {"primary_long_once":primary_long_once,"primary_short_once":primary_short_once,"junk_mixed_old_twice":pad_unchanged}
	print(JSON.stringify({"protocol":"private_WAV2349_duplicate_inspector_v2","short_long":sl,"long_short":ls,
		"junk_long":fallback,"assertions":result,"rendered_pixels":false,"audio_capture":false,
		"os_page_cache":"not controlled; venue reads both SHAs before branches"}))
	var correct := int(primary_long_once) + int(primary_short_once) + int(pad_unchanged)
	if not _cleanup():
		_halt("owned stage cleanup incomplete"); return
	print("成功 %d、失敗 %d" % [correct,3-correct])
	quit(0 if correct == 3 else 1)


func _batch(paths: PackedStringArray, expected_primary: String) -> Dictionary:
	var b := AdmissionBoard.new()
	root.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.edit_shot({"duration":125.0,"layer_order":"free","tracks":[]})
	await process_frame
	var line: Control = b._timeline
	var y := float(line.HEADER) + float(line.get("row_height")) * 0.5
	# Choose a point genuinely inside the FIRST frame at the CURRENT zoom; a fixed quarter pixel is not it at full length.
	var x0: float = line.call("pixel",0.0)
	var x1: float = line.call("pixel",1.0/float(line.FPS))
	var point := Vector2(x0 + minf(0.25,(x1-x0)*0.25),y)
	var where := MediaPoint.at_point(line,point)
	if x1 <= x0 or where.get("layer",0) != 1 or not is_zero_approx(float(where.get("at",-1.0))) \
			or b._media_import_thread != null or not b._canvas._sounds.is_empty():
		return _batch_hold(b,"anchor",{"x0":x0,"x1":x1,"point_x":point.x,"time":where.get("at",-1.0),
			"layer":where.get("layer",-1),"line_width":line.size.x,"start":line.get("_view_start")})
	b.timing_armed = true
	var drop := {"cutscene_files":paths}
	var offer_us := Time.get_ticks_usec()
	line.call("_drop_data",point,drop)
	var return_us := Time.get_ticks_usec()
	if b._media_import_thread == null:
		return _batch_hold(b,"drop did not start a real worker",{})
	var stop := Time.get_ticks_msec() + 10000
	var first_prefix := {}
	var history_ok := false
	while Time.get_ticks_msec() < stop:
		await process_frame
		for path: String in paths:
			if not first_prefix.has(path) and _visible_prefix_has_peak(line, path):
				first_prefix[path] = Time.get_ticks_usec()
		if b._media_import_thread == null and not b.commit_timing.is_empty():
			history_ok = int(b.get_edit_history().get("position",-1)) == 1
			if first_prefix.size() == 2:
				break
	if b._media_import_thread != null:
		b._cancel_media_import()
		var concede := Time.get_ticks_msec() + 3000
		while b._media_import_thread != null and Time.get_ticks_msec() < concede:
			await process_frame
		return _batch_hold(b,"owned worker not observed complete",{})
	if b.commit_timing.size() != 1 or b.shot.tracks.size() != 2 \
			or WavPath.resolved(String(b._current().get("source",""))) != expected_primary or not history_ok \
			or not b._canvas._playing.is_empty() or b._playing:
		return _batch_hold(b,"commit/selection/history/no-play",{"polls":b.commit_timing.size(),
			"selected":b.selected,"history_ok":history_ok,"board_playing":b._playing,"active_players":b._canvas._playing.size()})
	var primary_id: String = b._current().id
	var want_end := 2.0 if expected_primary.get_file() == "short.wav" else 120.0
	if b._audio_source_end_jump == null or b._audio_source_end_jump.disabled or not is_equal_approx(b._audio_source_end_at,want_end):
		return _batch_hold(b,"end point",{"wanted_end":want_end,"actual_end":b._audio_source_end_at,
			"has_control":b._audio_source_end_jump != null,"cold_trace":b.inspector.duplicate(true)})
	var trial_trace := b.inspector.duplicate(true)
	b.timing_armed = false
	var undo_ok: bool = b.undo_edit() and b.shot.tracks.is_empty() and b.get_edit_history().get("position",-1) == 0
	var redo_ok: bool = b.redo_edit() and b.shot.tracks.size() == 2 and b.get_edit_history().get("position",-1) == 1
	var same_ids: bool = b.shot.tracks.any(func(t: Dictionary) -> bool: return t.get("id") == primary_id)
	if not undo_ok or not redo_ok or not same_ids or b._playing or not b._canvas._playing.is_empty():
		return _batch_hold(b,"undo/redo/identity/no-play",{"undo":undo_ok,"redo":redo_ok,"same_ids":same_ids,
			"active_players":b._canvas._playing.size(),"cold_trace":trial_trace})
	var receipt := {"order":Array(paths),"primary":expected_primary,"primary_id":primary_id,"offer_us":offer_us,"return_us":return_us,
		"commit":b.commit_timing.duplicate(true),"inspector":trial_trace,"undo":undo_ok,"redo":redo_ok,
		"first_positive_overview_bins":first_prefix.duplicate(),"track_count":2}
	b.free()
	return receipt


func _batch_hold(board: AdmissionBoard, cause: String, observed: Dictionary) -> Dictionary:
	var data := {"case_stage":cause,"count":board.shot.get("tracks",[]).size(),"seen":observed}
	print(JSON.stringify(data))
	board.free()
	return {}


func _visible_prefix_has_peak(line: Control, source: String) -> bool:
	var waves: Dictionary = line.get("_waveforms")
	var wave: Variant = waves.get(source, waves.get(ProjectSettings.localize_path(source)))
	if wave == null or float(wave.seconds) <= 0.0 or wave.peaks.is_empty() or float(wave.analyzed) <= 0.0:
		return false
	var peaks: PackedFloat32Array = wave.peaks
	var seconds := float(wave.seconds)
	var completed := clampi(floori(float(wave.analyzed) * peaks.size() / seconds + 0.000001), 0, peaks.size())
	var visible := clampi(ceili(float(peaks.size()) / seconds), 0, completed)
	for idx: int in range(visible):
		if peaks[idx] > 0.0:
			return true
	return false



func _cold_lengths(item: Dictionary, primary: String) -> int:
	var ids := {}
	var last_end := -1
	for check: Dictionary in item.inspector:
		if WavPath.resolved(String(check.source)) != primary or check.track != item.primary_id:
			continue
		if typeof(check.before_stream) != TYPE_INT or typeof(check.after_stream) != TYPE_INT \
				or typeof(check.begin_us) != TYPE_INT or typeof(check.end_us) != TYPE_INT \
				or int(check.begin_us) < last_end or int(check.end_us) < int(check.begin_us):
			return -1
		last_end = int(check.end_us)
		if check.before_stream == 0 and check.after_stream != 0 and not check.end_button_disabled \
				and check.godot_wav_stream == true and is_equal_approx(float(check.stock_wav_stream_seconds),float(check.audio_end)):
			# RefCounted IDs may be negative as signed Variant integers. Absence is exactly zero.
			if ids.has(check.after_stream):
				return -1
			ids[check.after_stream] = true
	return ids.size()

func _create_junk_wav(original: String, output: String) -> bool:
	if FileAccess.file_exists(output) or DirAccess.dir_exists_absolute(output):
		return false
	var base := FileAccess.get_file_as_bytes(original)
	if base.size() != 384044 or base.slice(36,40).get_string_from_ascii() != "data":
		return false
	var output_bytes := base.slice(0,36)
	output_bytes.append_array(PackedByteArray([74,85,78,75,4,0,0,0,128,129,130,131]))
	output_bytes.append_array(base.slice(36))
	output_bytes.encode_u32(4,output_bytes.size()-8)
	var out := FileAccess.open(output,FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(output_bytes)
	out.close()
	return FileAccess.get_size(output) == 384056


func _second(peaks: Array[int]) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(192000)
	var bounds: Array[int] = [10560,23040,35040,48000]
	var phase := 0
	for frame: int in range(48000):
		if frame >= bounds[phase]:
			phase += 1
		var v := peaks[phase] if frame % 2 == 0 else -peaks[phase]
		pcm.encode_s16(frame*4,v)
		pcm.encode_s16(frame*4+2,-v)
	return pcm


func _write_fixture(path: String, seconds: int) -> bool:
	var d := FileAccess.open(path,FileAccess.WRITE)
	if d == null:
		return false
	var wave0 := _second([0,24000,9400,6800])
	var wave90 := _second([0,9400,24000,6800])
	var bytes := 192000*seconds
	d.store_buffer("RIFF".to_ascii_buffer())
	d.store_32(bytes+36)
	d.store_buffer("WAVEfmt ".to_ascii_buffer())
	d.store_32(16)
	d.store_16(1)
	d.store_16(2)
	d.store_32(48000)
	d.store_32(192000)
	d.store_16(4)
	d.store_16(16)
	d.store_buffer("data".to_ascii_buffer())
	d.store_32(bytes)
	for i: int in range(seconds):
		d.store_buffer(wave0 if i < 90 else wave90)
	d.close()
	return FileAccess.get_size(path) == bytes+44


func _cleanup() -> bool:
	if _scratch.is_empty():
		return true
	var ok := true
	for leaf: String in ["short.wav","long.wav","short-padding.wav"]:
		var p := _scratch.path_join(leaf)
		if FileAccess.file_exists(p):
			ok = DirAccess.remove_absolute(p) == OK and ok
	if DirAccess.dir_exists_absolute(_scratch):
		ok = DirAccess.remove_absolute(_scratch) == OK and ok
	if ok:
		_scratch = ""
	return ok


func _halt(reason: String) -> void:
	var cleaned := _cleanup()
	print(JSON.stringify({"status":"HOLD","why":reason,"owned_fixtures_cleaned":cleaned}))
	quit(2)
