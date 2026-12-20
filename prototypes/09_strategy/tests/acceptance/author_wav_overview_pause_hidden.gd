# 私有: 既存 #2418 の実 Board/fixture/inspect を再使用する1実行。
# 採点は headless/Dummy の論理と実PCMだけ。画素・物理音・OSのコールドI/Oではない。
extends "res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd"

const TRIAL_PIN := "667c79cb5d1133508a78e87f2f018cc8ca5d4993"
const XL_SHA := "9f9658fe3f08633b6b03b3c307dde99e6cccc2f4da0858d0fd0a2b10c94a0f38"
const XL_LEAF := "over-pcm-cap.wav"
const MENU_WAVE := 41419
const MENU_PLAY_STOP := 41424

func _run() -> void:
	if OS.get_environment("DOT2_WAV_STOCK_TRIAL_PIN") != TRIAL_PIN or OS.get_name() != "Linux" \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not OS.get_cmdline_user_args().is_empty():
		_halt("private pin / Linux / stock headless / Dummy"); return
	var profile := ProjectSettings.globalize_path("user://").simplify_path()
	if not DirAccess.dir_exists_absolute(profile):
		_halt("isolated profile"); return
	var folder := profile.path_join("dot-wav-user-path-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if FileAccess.file_exists(folder) or DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		_halt("owned scratch"); return
	_scratch = folder
	root.size = Vector2i(1366,768)
	var inputs := [
		{"seconds":2,"leaf":"short.wav","sha":SHORT_SHA},
		{"seconds":120,"leaf":"long.wav","sha":LONG_SHA},
		{"seconds":175,"leaf":XL_LEAF,"sha":XL_SHA},
	]
	for item: Dictionary in inputs:
		var path: String = folder.path_join(item.leaf)
		if not _write_fixture(path,int(item.seconds)) or FileAccess.get_size(path) != 44+192000*int(item.seconds) \
				or FileAccess.get_sha256(path) != item.sha or ResourceLoader.exists(path,"AudioStream"):
			_stock_hold("fixture bytes / non-imported external WAV"); return
	print(JSON.stringify({"protocol":"WAV_STOCK_TRIAL_1","pid":OS.get_process_id(),"pin_intent":TRIAL_PIN,
		"renderer":false,"audio_output":"Dummy","os_page_cache":"uncontrolled; fixture SHA verified before measure"}))
	var good := 0
	var red := 0
	for item: Dictionary in inputs:
		var result: Dictionary = await _stock_case(folder.path_join(item.leaf),int(item.seconds),String(item.sha))
		if result.has("hold"):
			_stock_hold(String(result.hold)); return
		print(JSON.stringify(result))
		good += 1
		if item.seconds == 175:
			if result.off_delta_frames == 0:
				good += 1
			else:
				print("不一致 stock_menu_off_pauses_overview")
				red += 1
	if not _clean_xl() or not _cleanup():
		_halt("owned scratch cleanup"); return
	print("成功 %d、失敗 %d" % [good,red])
	quit(0 if red == 0 else 1)

func _clean_xl() -> bool:
	if _scratch.is_empty():
		return true
	var p := _scratch.path_join(XL_LEAF)
	return not FileAccess.file_exists(p) or DirAccess.remove_absolute(p) == OK

func _stock_hold(reason: String) -> void:
	if not _clean_xl():
		print("HOLD owned long fixture could not be removed")
	_halt(reason)

func _stock_find_item(menu: PopupMenu, item_id: int, label: String) -> Dictionary:
	for i: int in range(menu.item_count):
		if menu.get_item_id(i) == item_id and menu.get_item_text(i) == label and not menu.is_item_disabled(i):
			return {"menu":menu,"index":i}
		var sub := menu.get_item_submenu_node(i)
		if sub != null:
			var found := _stock_find_item(sub,item_id,label)
			if not found.is_empty():
				return found
	return {}

func _stock_press(board: Control, item_id: int, label: String) -> bool:
	var view := board.find_child("StoryPanelView",true,false) as MenuButton
	if not is_instance_valid(view) or not board.is_ancestor_of(view) or view.get_viewport() != root \
			or not view.is_visible_in_tree():
		return false
	var owner := view.get_parent()
	var script := owner.get_script() as Script
	if script == null or script.resource_path != "res://scripts/strategy/cutscene_main_menu.gd":
		return false
	var target := _stock_find_item(view.get_popup(),item_id,label)
	if target.is_empty():
		return false
	var menu: PopupMenu = target.menu
	if not menu.index_pressed.is_connected(Callable(owner,"_activate").bind(menu)):
		return false
	menu.index_pressed.emit(int(target.index))
	return true

# /proc/self is this already-owned Linux child, not system/process census.
# get_line uses sequential reading; nominal procfs st_size=0 must not be interpreted as zero memory.
func _stock_rss() -> Dictionary:
	var out := {"rss_kib":null,"process_hwm_kib":null}
	var f := FileAccess.open("/proc/self/status",FileAccess.READ)
	if f == null:
		return out
	for i: int in range(120):
		var row := f.get_line()
		for key: String in ["VmRSS","VmHWM"]:
			if row.begins_with(key+":") and row.strip_edges().ends_with(" kB"):
				var word := row.get_slice(":",1).strip_edges().get_slice(" ",0)
				if word.is_valid_int() and word.to_int()>0:
					out["rss_kib" if key=="VmRSS" else "process_hwm_kib"] = word.to_int()
		if f.eof_reached() or (out.rss_kib != null and out.process_hwm_kib != null):
			break
	return out

func _stock_sid(stream: Variant) -> String:
	return str(stream.get_instance_id()) if stream is AudioStream else "0"

func _stock_case_hold(b, reason: String) -> Dictionary:
	b.pause()
	if b._media_import_thread != null:
		b._cancel_media_import()
		var deadline := Time.get_ticks_msec()+2500
		while b._media_import_thread != null and Time.get_ticks_msec()<deadline:
			await process_frame
	b.free()
	return {"hold":reason}

func _stock_case(path: String, seconds: int, source_sha: String) -> Dictionary:
	var b := AdmissionBoard.new()
	root.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.edit_shot({"duration":float(seconds)+5.0,"layer_order":"free","tracks":[]})
	await process_frame
	await process_frame
	var head := "fixture %ds: " % seconds
	var line = b._timeline
	if not line.show_waveform:
		return await _stock_case_hold(b,head+"stock default already OFF")
	if seconds==175 and (not _stock_press(b,MENU_WAVE,"音声波形の表示") or line.show_waveform):
		return await _stock_case_hold(b,head+"real menu OFF did not reach timeline")
	var where_y := float(line.HEADER)+float(line.row_height)*0.5
	var x0: float = line.pixel(0.0)
	var x1: float = line.pixel(1.0/float(line.FPS))
	var point := Vector2(x0+minf(0.25,(x1-x0)*0.25),where_y)
	var target: Dictionary = MediaPoint.at_point(line,point)
	var screen: Vector2 = line.get_global_transform_with_canvas() * point
	var clip := line.get_parent() as ScrollContainer
	var payload := {"cutscene_files":PackedStringArray([path])}
	if x1<=x0 or target.get("layer")!=1 or not is_zero_approx(float(target.get("at",-1))) \
			or line.get_viewport()!=root or not Rect2(Vector2.ZERO,line.size).has_point(point) \
			or clip==null or not Rect2(Vector2.ZERO,clip.size).has_point(clip.get_global_transform_with_canvas().affine_inverse() * screen) \
			or not line._can_drop_data(point,payload) or b._media_import_thread!=null or not b._canvas._sounds.is_empty():
		return await _stock_case_hold(b,head+"owned visible layer / frame 0 / cold Board")
	b.timing_armed = true
	var rss_before := _stock_rss()
	var offer := Time.get_ticks_usec()
	line._drop_data(point,payload)
	var drop_return := Time.get_ticks_usec()
	if b._media_import_thread==null:
		return await _stock_case_hold(b,head+"real D&D worker not issued")
	var deadline := Time.get_ticks_msec()+9000
	while b._media_import_thread!=null and Time.get_ticks_msec()<deadline:
		await process_frame
	var band: Dictionary = b._current()
	if b._media_import_thread!=null or b.commit_timing.size()!=1 or b.shot.tracks.size()!=1 \
			or band.get("kind")!="audio" or WavPath.resolved(String(band.get("source","")))!=path \
			or not is_zero_approx(float(band.get("start",-1))) or not is_equal_approx(float(band.get("end",-1)),float(seconds)) \
			or b.get_edit_history().get("position")!=1 or b._playing or not b._canvas._playing.is_empty():
		return await _stock_case_hold(b,head+"worker poll / committed selected band / history / stopped")
	var doc: Dictionary = b.shot.duplicate(true)
	var band_id := String(band.id)
	var key := WavPath.resolved(path)
	var rss_commit := _stock_rss()
	var at_commit := _stock_sid(b._canvas._sounds.get(key))
	var seed := _stock_sid(b._wav_drop_seed.get("stream"))
	if seconds==175 and seed!="0":
		return await _stock_case_hold(b,head+"above-cap unexpected prepared PCM; check pinned path")
	var wave = line._audio_waveform(band)
	if wave==null:
		return await _stock_case_hold(b,head+"real waveform owner missing")
	var off_delta := -1
	var on_growth := false
	if seconds==175:
		for n: int in range(6):
			await process_frame
		off_delta = int(wave.get("_offset"))
		var before_on: int = off_delta
		if wave.done or line.show_waveform or not _stock_press(b,MENU_WAVE,"音声波形の表示") or not line.show_waveform:
			return await _stock_case_hold(b,head+"OFF/ON partial-work precondition")
		deadline = Time.get_ticks_msec()+4500
		while int(wave.get("_offset"))<=before_on and Time.get_ticks_msec()<deadline:
			await process_frame
		on_growth = is_same(wave,line._audio_waveform(band)) and int(wave.get("_offset"))>before_on
		if not on_growth:
			return await _stock_case_hold(b,head+"ON must resume same overview object")
	var first_overview_data := Time.get_ticks_usec() if _visible_prefix_has_peak(line,path) else -1
	var rss_before_play := _stock_rss()
	var start_play := Time.get_ticks_usec()
	if not _stock_press(b,MENU_PLAY_STOP,"プレビュー再生・停止"):
		return await _stock_case_hold(b,head+"real play menu not routed")
	var play_return := Time.get_ticks_usec()
	deadline = Time.get_ticks_msec()+5000
	var player: AudioStreamPlayer
	var first_player := -1
	var first_position := -1
	var pos := -1.0
	while Time.get_ticks_msec()<deadline:
		if first_overview_data<0 and _visible_prefix_has_peak(line,path):
			first_overview_data = Time.get_ticks_usec()
		player = b._canvas._playing.get(band_id) as AudioStreamPlayer
		if is_instance_valid(player) and player.playing:
			if first_player<0:
				first_player = Time.get_ticks_usec()
			pos = player.get_playback_position()
			if pos>=0.35 and pos<1.5:
				first_position = Time.get_ticks_usec()
				break
		await process_frame
	if first_player<0 or first_position<0 or b._canvas._playing.size()!=1 or not b._playing \
			or not player.stream is AudioStreamWAV:
		return await _stock_case_hold(b,head+"owned Playing WAV / Dummy sourced position")
	var pcm: AudioStreamWAV = player.stream
	var playing_sid := _stock_sid(pcm)
	var rss_playing := _stock_rss()
	var stop_offer := Time.get_ticks_usec()
	if not _stock_press(b,MENU_PLAY_STOP,"プレビュー再生・停止"):
		return await _stock_case_hold(b,head+"real stop menu not routed")
	var stop_return := Time.get_ticks_usec()
	var stopped: bool = not b._playing and b._canvas._playing.is_empty() and is_zero_approx(float(b.time))
	for n: int in range(3):
		await process_frame
		stopped = stopped and not b._playing and b._canvas._playing.is_empty()
	if not stopped or b.shot!=doc or b.get_edit_history().get("position")!=1:
		return await _stock_case_hold(b,head+"stop and stable no restart / rewind / no history change")
	var rss_stop := _stock_rss()
	# Read the actual player resource once, AFTER all measured memory samples.
	# Do not call the decoder as a comparator, do not hash/copy the full PCM in-window.
	var data := pcm.data
	if pcm.format!=AudioStreamWAV.FORMAT_16_BITS or not pcm.stereo or pcm.mix_rate!=48000 \
			or data.size()!=seconds*192000 or data.decode_s16(0)!=0 or data.decode_s16(48000)!=24000 \
			or data.decode_s16(48002)!=-24000:
		return await _stock_case_hold(b,head+"actual decoded PCM / format")
	if seconds>=120 and (data.decode_s16(17328000)!=9400 or data.decode_s16(17328002)!=-9400):
		return await _stock_case_hold(b,head+"actual decoded PCM / 90.25 sec expected stereo cue")
	for rec: Dictionary in b.inspector:
		rec.erase("source") # Only logical band/phase data belongs in the receipt.
		rec.erase("stream_bytes_read_in_probe") # Parent's own no-read cost is not engine/file I/O.
		rec["before_stream"] = str(rec["before_stream"])
		rec["after_stream"] = str(rec["after_stream"])
	# Passive observation only: _visible_wav_tile() itself can reserve new read work.
	var seed_meta: Dictionary = b._wav_drop_seed
	var overview_evidence := {"identity":str(wave.get_instance_id()),"frames":int(wave.get("_offset")),
		"done":bool(wave.done),"material_seconds":float(wave.seconds),"prepared_tile_columns":int(seed_meta.get("columns",0))}
	var receipt := {"seconds":seconds,"fixture_sha256":source_sha,"pcm_bytes":data.size(),"band":band_id,
		"offer_us":offer,"drop_return_us":drop_return,"commit_timing":b.commit_timing.duplicate(true),
		"inspector_observation_only":b.inspector.duplicate(true),"seed_id":seed,"commit_stream_id":at_commit,
		"play_stream_id":playing_sid,"played_prepared_pcm":seed!="0" and seed==playing_sid,
		"played_commit_pcm":at_commit!="0" and at_commit==playing_sid,"start_play_us":start_play,"play_return_us":play_return,"player_seen_us":first_player,
		"playhead_seen_us":first_position,"dummy_position":pos,"stop_offer_us":stop_offer,"stop_return_us":stop_return,
		"rss":{"before_drop":rss_before,"after_commit":rss_commit,"before_play":rss_before_play,
			"playing":rss_playing,"after_stop_before_pcm_inspection":rss_stop},
		"off_delta_frames":off_delta,"on_same_overview_advances":on_growth,"overview_observation":overview_evidence,
		"source_load_count":"unobserved: resource identity and initial Inspector timing only",
		"first_positive_overview_sample_us":first_overview_data if first_overview_data>=0 else null,
		"visible_pixel_time":null,"physical_audio":false,"stop_steady":stopped}
	b.free()
	await process_frame
	return receipt
