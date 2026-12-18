# #2349：WAVの全体波形の列ごとのピークと実タイムラインの履歴を照合する。
# headless/Dummy専用。物理入力・画面の画素・出音・利用者の素材を扱わない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Wave := preload("res://scripts/strategy/cutscene_waveform.gd")
const Position := preload("res://scripts/strategy/cutscene_media_position.gd")
const WITNESS_BASE := "0480f86a10537997a5ce16d665f5944a9c7543b2"
const RATE := 48000
const BLOCK := 1024
const AMPL := [[0,4,0],[4,10,23500],[10,16,0],[16,35,15000],[35,52,30200],[52,63,0],[63,79,18700],[79,91,10200],[91,100,28000]]
const SHORT_ZONES := [[0,10560,0],[10560,23040,24000],[23040,35040,9400],[35040,48000,6800]]
const FIXTURES := {"short.wav":[2,384044,"4fece9df210d834d58b90f6d15d898d7432012bbfc1b0a448d3f5eeeb564efca"],
	"long.wav":[120,23040044,"174891c22d2c33bc99f26b90d2e6b0bc06c313d1a821b0d891b45202d4ef5424"]}
var _passed: Array[String] = []
var _failed := ""
var _fixture_peaks := {}
var _board: Board


func _initialize() -> void:
	call_deferred("_run")


func _require(ok: bool, where: String) -> bool:
	if ok:
		_passed.append(where)
	elif _failed.is_empty():
		_failed = where
	return ok


func _hash_peaks(values: PackedFloat32Array) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK or ctx.update(values.to_byte_array()) != OK:
		return ""
	return ctx.finish().hex_encode()


func _run() -> void:
	var profile := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var claimed := OS.get_environment("VAHREN_WAV_OVERVIEW_PROFILE")
	var variant := OS.get_environment("VAHREN_WAV_OVERVIEW_LANE")
	var token := OS.get_environment("VAHREN_WAV_OVERVIEW_RUN_ID")
	var needle := RegEx.create_from_string("^wav-overview-[a-z0-9-]{5,40}$")
	if not _require(OS.get_name() == "Linux" and DisplayServer.get_name() == "headless"
			and AudioServer.get_driver_name() == "Dummy" and variant in ["stock","peaks"]
			and not claimed.is_empty() and profile == claimed
			and needle.search(token) != null and DirAccess.dir_exists_absolute(profile)
			and OS.get_cmdline_user_args().is_empty(), "isolated headless environment"):
		await _finish(variant,{})
		return
	for leaf: String in FIXTURES:
		var spec: Array = FIXTURES[leaf]
		var path := profile.path_join(leaf)
		if not _require(FileAccess.file_exists(path) and not ResourceLoader.exists(path, "AudioStream")
				and FileAccess.get_size(path) == int(spec[1]) and FileAccess.get_sha256(path) == String(spec[2]),
				"exact synthetic bytes: " + leaf):
			await _finish(variant,{})
			return
		_fixture_peaks[leaf] = _expected_full(int(spec[0]))
	if not _require(_fixture_peaks["short.wav"]!=_fixture_peaks["long.wav"], "short and long waveform identities are different"):
		await _finish(variant,{})
		return
	var work := profile.path_join("owned-" + token)
	if not _require(not DirAccess.dir_exists_absolute(work) and not FileAccess.file_exists(work)
			and DirAccess.make_dir_absolute(work) == OK, "owned microscopic PCM suite"):
		await _finish(variant,{})
		return
	if not _pure_suite(work):
		await _finish(variant,{})
		return
	var timeline_stats := await _timeline_suite(profile.path_join("long.wav"), profile.path_join("short.wav"))
	if timeline_stats.is_empty():
		await _finish(variant,{})
		return
	var repetitions := _measure_large(profile.path_join("long.wav"))
	await _finish(variant,{"timeline":timeline_stats,"bounded_pcm_calls_only_usec":repetitions,
		"short_peaks":_hash_peaks(_fixture_peaks["short.wav"]),"long_peaks":_hash_peaks(_fixture_peaks["long.wav"])})


# 既知の高さの区間を、従来の式で列に写す。本番の集計関数や区間の逆算に頼らない。
@warning_ignore("integer_division")
func _expected_full(seconds: int) -> PackedFloat32Array:
	var frames := seconds * RATE
	var expected := PackedFloat32Array()
	expected.resize(BLOCK)
	var factor := float(BLOCK) / frames
	var zones: Array[Array] = []
	if seconds==2:
		for whole in seconds:
			for item: Array in SHORT_ZONES:
				zones.append([int(item[0])+whole*RATE,int(item[1])+whole*RATE,item[2]])
	else:
		for item: Array in AMPL:
			zones.append([int(item[0])*frames/100,int(item[1])*frames/100,item[2]])
	for zone: Array in zones:
		var first := floori(float(zone[0]) * factor)
		var last := floori((float(zone[1]) - 1.0) * factor)
		for index: int in range(first,last+1):
			expected[index] = maxf(expected[index], float(zone[2]) / 32768.0)
	return expected


func _pcm_file(path: String, frames: int, channels: int, bytes_per_sample: int) -> PackedByteArray:
	var raw := PackedByteArray()
	raw.resize(frames * channels * bytes_per_sample)
	for frame in frames:
		for channel in channels:
			var index := frame * channels + channel
			var value := (index * 17327 + frame * 397 + channel * 9021) % 65536 - 32768
			if frame % 173 == 0:
				value = -32768 if channel == 0 else 32767
			elif frame % 37 == 0:
				value = 0
			if bytes_per_sample == 1:
				raw[index] = (value + 32768) >> 8
			else:
				raw.encode_s16(index * 2, value)
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null:
		return PackedByteArray()
	var pad := raw.size() & 1
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(raw.size()+36+pad)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(channels)
	f.store_32(RATE)
	f.store_32(RATE*channels*bytes_per_sample)
	f.store_16(channels*bytes_per_sample)
	f.store_16(8*bytes_per_sample)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(raw.size())
	f.store_buffer(raw)
	if pad != 0:
		f.store_8(0)
	f.close()
	return raw


func _pure_suite(work: String) -> bool:
	var proof := []
	for frames: int in [1,7,1023,1024,1025,1122,1288,1458,2049,44101]:
		for channels: int in [1,2]:
			for width: int in [1,2]:
				var path := work.path_join("proof-%d-%d-%d.wav" % [frames,channels,width])
				var bytes := _pcm_file(path, frames, channels, width)
				if bytes.is_empty():
					return _require(false, "microscopic PCM factory")
				var wave := Wave.new(path)
				wave.advance()
				var cols := mini(frames,BLOCK)
				var expected := PackedFloat32Array()
				expected.resize(cols)
				var width_scale := 1.0 / (128.0 if width == 1 else 32768.0)
				var factor := float(cols)/frames
				if wave.done or wave.analyzed != 0.0 or wave.peaks.size() != cols:
					return _require(false, "original RIFF header " + path.get_file())
				for offset: int in range(0,frames,BLOCK):
					var end := mini(offset+BLOCK,frames)
					for frame: int in range(offset,end):
						var bin := floori(frame*factor)
						for c in channels:
							var sample := frame*channels+c
							var v := int(bytes[sample])-128 if width==1 else bytes.decode_s16(sample*2)
							expected[bin] = maxf(expected[bin], absi(v)*width_scale)
					wave.advance()
					var seconds := float(frames)/RATE
					var analyzed := seconds if end==frames else seconds*floori(end*factor)/cols
					if wave.peaks != expected or wave.done != (end==frames) or not is_equal_approx(wave.analyzed,analyzed):
						return _require(false, "sample-by-sample differential " + path.get_file() + " at " + str(end))
				if wave.get("_file") != null or not wave.done or not wave.message.is_empty():
					return _require(false, "valid PCM releases its reader " + path.get_file())
				proof.append(path.get_file())
	return _require(proof.size() == 40, "40 exact PCM cases; each intermediate block, channel, sign and float boundary")


func _active_source_field(expected: String) -> LineEdit:
	var fields := _board.get("_fields") as Control
	if fields == null:
		return null
	var controls := fields.get_children()
	for i: int in range(controls.size()-1):
		var label := controls[i] as Label
		var field := controls[i+1] as LineEdit
		if label != null and label.text == "素材ファイル" and field != null and field.text == expected \
				and field.text_changed.get_connections().size() == 1:
			return field
	return null


func _drop(line: Control, path: String, layer: int) -> bool:
	var x0: float = line.pixel(0.0)
	var x1: float = line.pixel(1.0/float(line.FPS))
	var data := {"cutscene_files":PackedStringArray([path])}
	for at in range(1,12):
		var point := Vector2(x0+minf(0.25,(x1-x0)*0.25), float(line.HEADER)+float(line.row_height)*(at-0.5))
		var clip := line.get_parent() as ScrollContainer
		var screen := line.get_global_transform_with_canvas()*point
		var target := Position.at_point(line,point)
		if x1>x0 and clip!=null and Rect2(Vector2.ZERO,clip.size).has_point(clip.get_global_transform_with_canvas().affine_inverse()*screen) \
				and line.get_viewport()==root and int(target.get("layer",0))==layer \
				and is_zero_approx(float(target.get("at",-1))) and line._can_drop_data(point,data):
			line._drop_data(point,data)
			return _board.get("_media_import_thread") != null
	return false


func _idle() -> bool:
	var until := Time.get_ticks_msec()+9000
	while _board.get("_media_import_thread") != null and Time.get_ticks_msec() < until:
		await process_frame
	return _board.get("_media_import_thread") == null and _board.get("_media_import_job") == null


func _wave_of(line: Control, item: Dictionary) -> Wave:
	return line.call("_audio_waveform",item) as Wave if not item.is_empty() else null


func _complete(wave: Wave, expected: PackedFloat32Array, seconds: float) -> bool:
	if wave == null:
		return false
	var until := Time.get_ticks_msec()+15000
	while not wave.done and Time.get_ticks_msec() < until:
		await process_frame
	return wave.done and wave.message.is_empty() and is_equal_approx(wave.seconds,seconds) \
		and wave.analyzed==wave.seconds and wave.peaks==expected and wave.get("_file")==null


func _phase() -> int:
	return int(_board.get_edit_history().get("position",-1))


func _timeline_suite(long_path: String, short_path: String) -> Dictionary:
	root.size = Vector2i(1280,800)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot({"duration":125.0,"layer_order":"free","tracks":[]})
	await process_frame
	await process_frame
	var line := _board.get("_timeline") as Control
	if not _require(line != null and bool(line.get("show_waveform")) and _phase()==0, "stock Timeline / fresh Board"):
		return {}
	line.call("fit_view")
	if not _require(float(line.call("_visible_duration"))>=120.0 and int(line.get("_scale_level"))==-1
			and _drop(line,long_path,1) and await _idle(), "real row 1 / frame 0 WAV drop in full-scene fit"):
		return {}
	var track: Dictionary = _board.call("_current")
	var picked := String(track.get("id",""))
	var old := _wave_of(line, track)
	var until := Time.get_ticks_msec()+3000
	while old!=null and not old.done and int(old.get("_offset"))==0 and Time.get_ticks_msec()<until:
		await process_frame
	if not _require(not picked.is_empty() and track.get("source")==long_path and float(track.get("end",-1))==120.0
			and _phase()==1 and (_board.get("_wav_drop_seed") as Dictionary).is_empty()
			and old!=null and not old.done and int(old.get("_offset"))>0,
			"long remains on the progressive overview path and has begun, but is not complete"):
		return {}
	var reader_offset := int(old.get("_offset"))
	var field := _active_source_field(long_path)
	if not _require(field!=null, "real Inspector asset field"):
		return {}
	field.text = short_path
	field.text_changed.emit(short_path)
	var current: Dictionary = _board.call("_current")
	var short := _wave_of(line,current)
	if not _require(current.get("id")==picked and current.get("source")==short_path
			and _phase()==2 and short!=null and not is_same(short,old)
			and not (line.get("_waveforms") as Dictionary).has(long_path)
			and await _complete(short,_fixture_peaks["short.wav"],2.0)
			and int(old.get("_offset"))==reader_offset, "replace while loading: no old peaks or old reader work"):
		return {}
	old = null
	if not _require(_board.undo_edit() and _phase()==1, "Undo source replacement only"):
		return {}
	var restored: Dictionary = _board.call("_current")
	var restored_wave := _wave_of(line,restored)
	if not _require(restored.get("id")==picked and restored.get("source")==long_path
			and not (line.get("_waveforms") as Dictionary).has(short_path) and restored_wave!=null
			and not is_same(restored_wave,short) and await _complete(restored_wave,_fixture_peaks["long.wav"],120.0),
			"Undo restores entire long peak vector and original id"):
		return {}
	short = null
	if not _require(_board.redo_edit() and _phase()==2, "Redo source replacement only"):
		return {}
	var again: Dictionary = _board.call("_current")
	var retained := _wave_of(line,again)
	if not _require(again.get("id")==picked and again.get("source")==short_path
			and not (line.get("_waveforms") as Dictionary).has(long_path)
			and await _complete(retained,_fixture_peaks["short.wav"],2.0),
			"revisited short source is correct, never stale long data"):
		return {}
	var before := (_board.get("shot") as Dictionary).duplicate(true)
	if not _require(_drop(line,long_path,2), "second real drop actually starts long worker before cancellation"):
		return {}
	_board.call("_cancel_media_import")
	if not _require(await _idle() and _phase()==2 and _board.get("shot")==before
			and not (line.get("_waveforms") as Dictionary).has(long_path)
			and is_same(retained, _wave_of(line,_board.call("_current"))),
			"cancel pending long worker without touching existing short audio or history"):
		return {}
	if not _require(_drop(line,short_path,2) and await _idle() and _phase()==3,
			"add second legitimate band referencing exactly the same WAV"):
		return {}
	var recent: Dictionary = _board.call("_current")
	if not _require(recent.get("id")!=picked and recent.get("source")==short_path and int(recent.get("layer",0))==2
			and is_same(retained,_wave_of(line,recent)) and (line.get("_waveforms") as Dictionary).size()==1,
			"both bands reuse one known completed overview without recalc"):
		return {}
	if not _require(_board.undo_edit() and _phase()==2 and _board.get("shot")==before
			and is_same(retained,_wave_of(line,_board.call("_current"))) and retained.peaks==_fixture_peaks["short.wav"],
			"Undo extra use preserves shared short overview and editing state"):
		return {}
	var canvas := _board.get("_canvas") as Control
	if not _require(_board.get("_playing")==false and canvas!=null and (canvas.get("_playing") as Dictionary).is_empty(),
			"no playback or real audio, no draw/readback in this test"):
		return {}
	return {"cancel_reclaimed":true, "switch_long_to_short":true,"undo_redo":true,
		"same_wav_while_still_referenced":true,"same_band_id":true,
		"short":_hash_peaks(retained.peaks),"long":_hash_peaks(restored_wave.peaks)}


func _measure_large(path: String) -> Array[int]:
	# 製品経路とは別の参考計測。照合で先にファイルを読んでおり、未読ディスクI/Oではない。
	var samples: Array[int] = []
	for trial in 3:
		var wave := Wave.new(path)
		wave.advance()
		var elapsed := 0
		var blocks := 0
		while not wave.done and blocks < 5630:
			var start := Time.get_ticks_usec()
			wave.advance()
			elapsed += Time.get_ticks_usec() - start
			blocks += 1
		if not _require(wave.done and wave.peaks==_fixture_peaks["long.wav"] and wave.message.is_empty()
				and blocks==5625 and elapsed>0,"standalone bounded PCM loop with exact long output " + str(trial)):
			return []
		samples.append(elapsed)
	return samples


func _finish(lane: String, stats: Dictionary) -> void:
	if is_instance_valid(_board):
		_board.queue_free()
		await process_frame
	if _failed.is_empty() and stats.is_empty():
		_failed = "no admissible result"
	print(JSON.stringify({"protocol":"AUTHOR_WAV_OVERVIEW_PEAK_GROUPING","witness_base":WITNESS_BASE,"lane":lane,
		"status":"PASS_LOGICAL_ONLY" if _failed.is_empty() else "HOLD","failure":_failed,
		"checks":_passed,"data":stats,"rendered":false,"physical_audio":false,"os_pointer":false}))
	quit(0 if _failed.is_empty() else 2)
