# #2349: 二本のPCM WAVの通常ドロップで短い帯と長い帯がどちらも描かれることを確認。
extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Wave := preload("res://scripts/strategy/cutscene_waveform.gd")
var fails := 0
var baseline := false
var pair_exact := {}
var book: Control
var line: Control

func _write_pcm(path: String, seconds: int, hz: float) -> bool:
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	const RATE := 48000
	const STRIDE := 4
	var pcm_bytes := seconds * RATE * STRIDE
	output.store_buffer("RIFF".to_ascii_buffer())
	output.store_32(36 + pcm_bytes)
	output.store_buffer("WAVEfmt ".to_ascii_buffer())
	output.store_32(16)
	output.store_16(1)
	output.store_16(2)
	output.store_32(RATE)
	output.store_32(RATE * STRIDE)
	output.store_16(STRIDE)
	output.store_16(16)
	output.store_buffer("data".to_ascii_buffer())
	output.store_32(pcm_bytes)
	var one := PackedByteArray()
	one.resize(RATE * STRIDE)
	for frame in RATE:
		var sample := int(sin(frame * TAU * hz / RATE) * 26000.0)
		one.encode_s16(frame * STRIDE, sample)
		one.encode_s16(frame * STRIDE + 2, sample)
	for frame in seconds:
		output.store_buffer(one)
	output.close()
	return true


# 帯の端や中心線ではなく、波形が描かれた列の高さを比較する。
func _pixel_peaks(img: Image, roi: Rect2) -> Array[int]:
	var result: Array[int] = []
	for window: Vector2 in [Vector2(.11, .18), Vector2(.31, .42), Vector2(.54, .65), Vector2(.82, .92)]:
		var heights: Array[int] = []
		var left := ceili(roi.position.x + window.x * roi.size.x)
		var right := floori(roi.position.x + window.y * roi.size.x)
		for x in range(left, right, 3):
			var marked := 0
			for y in range(ceili(roi.position.y + 3), floori(roi.end.y - 3)):
				if absf(y - roi.get_center().y) <= 1.5:
					continue
				var pixel := img.get_pixel(x, y)
				marked += int(pixel.g >= 0.37 and pixel.b >= 0.31 and pixel.r - pixel.g < 0.47)
			heights.append(marked)
		if heights.is_empty():
			return []
		heights.sort()
		result.append(heights[heights.size() / 2])
	return result


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() != "Windows" or AudioServer.get_driver_name() != "Dummy":
		print("WAVPAIR_HOLD Windows描画とDummy音声が必要")
		quit(3)
		return
	var stem := ProjectSettings.globalize_path("user://wavpair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var long := stem + "-long.wav"
	var short := stem + "-short.wav"
	if not _write_pcm(long, 120, 270.0) or not _write_pcm(short, 2, 730.0):
		quit(3)
		return
	baseline = "--baseline" in OS.get_cmdline_user_args()
	root.size = Vector2i(1600, 900)
	root.content_scale_size = root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	book=Board.new()
	root.add_child(book)
	book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	for mode in ["long_first","short_first","short_only","hidden","undo_pending"]:
		if mode in ["hidden","undo_pending"] and baseline:
			continue
		await _case(mode,long,short)
	book.free()
	await process_frame
	DirAccess.remove_absolute(long)
	DirAccess.remove_absolute(short)
	print("WAVPAIR_RESULT ", JSON.stringify({"assertion_failures": fails, "baseline": baseline, "proof": pair_exact}))
	quit(3 if fails != 0 else int(baseline))

func _case(mode: String, long: String, short: String) -> void:
	book.edit_shot({"duration":130.0,"layer_order":"free","tracks":[]})
	await process_frame
	line=book._timeline
	book._timeline_scroll.custom_minimum_size.y=330
	line._scale_level=22
	line._drag_scale=float(line._timeline_width())/2.25
	line.row_height=42.0
	line.band_height=34.0
	line.refresh_height()
	await process_frame
	book._timeline_scroll.scroll_vertical=0
	line.scroll_to_time(0.0)
	line.show_waveform=mode!="hidden"
	var history_before: int=book.get_edit_history().position
	var cursor_at:=Time.get_ticks_usec()
	var paths:=PackedStringArray([short])
	if mode in ["long_first","hidden","undo_pending"]:
		paths=PackedStringArray([long,short])
	elif mode=="short_first":
		paths=PackedStringArray([short,long])
	var at:=Vector2(line.pixel(.0001),line.HEADER+(line.layer_slot(1)+0.5)*line.row_height)
	line._drop_data(at,{"cutscene_files":paths})
	var band_ms := -1.0
	var data_ms := -1.0
	var pixel_ms := -1.0
	var largest := 0.0
	var prev := cursor_at
	var count := 0
	var after_long := false
	var seen := PackedInt32Array([])
	var tile_ms := -1.0
	var last_rect := Rect2()
	var long_pixel_ms := -1.0
	var long_when_stop := -1.0
	var short_after := -1.0
	var actual_order := PackedStringArray()
	while Time.get_ticks_usec() - cursor_at < 5500000:
		await process_frame
		var now := Time.get_ticks_usec()
		largest=maxf(largest,(now-prev)/1000.0)
		prev=now
		if book.shot.tracks.size()!=paths.size():
			continue
		if band_ms<0:
			band_ms=(now-cursor_at)/1000.0
			if mode == "undo_pending":
				var was_pending: bool = line._short_wav_pair.size() == 2
				var before_clear: Variant = line._waveforms.get(short)
				book.undo_edit()
				await process_frame
				var retired: bool = line._short_wav_pair.is_empty() and line._waveforms.is_empty()
				book.redo_edit()
				await process_frame
				var fresh: bool = line._short_wav_pair.is_empty() and not is_same(before_clear, line._waveforms.get(short))
				fails += int(not was_pending or not retired or not fresh)
				print("WAVPAIR_PENDING ", JSON.stringify({"queued_before_undo": was_pending, "released_by_undo": retired, "new_reader_on_redo": fresh}))
				return
		actual_order.clear()
		for placed: Dictionary in book.shot.tracks:
			actual_order.append(String(placed.source))
		if actual_order != paths:
			fails += 1
			print("WAVPAIR_FAIL order ", mode, " actual=", actual_order, " expected=", paths)
			return
		var j:=paths.find(short)
		var b: Dictionary=book.shot.tracks[j]
		var wav: Variant=line._waveforms.get(short)
		if wav!=null and wav.analyzed>0.0 and data_ms<0:
			data_ms=(now-cursor_at)/1000.0
		var prior: Variant=line._waveforms.get(long)
		var tile: Dictionary=line._visible_wav_tile(b)
		if not tile.is_empty() and tile_ms<0:
			tile_ms=(now-cursor_at)/1000.0
		var bounds: Rect2=line._band_rect(b,line.HEADER+line.layer_slot(int(b.layer))*line.row_height)
		var transform: Transform2D=root.get_stretch_transform()*line.get_global_transform_with_canvas()
		var roi:=Rect2(transform*bounds.position,transform*bounds.end-transform*bounds.position).intersection(Rect2(Vector2.ZERO,Vector2(root.size))).grow(-2)
		last_rect=roi
		if not roi.has_area() or now-cursor_at<50000:
			continue
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		var values:=_pixel_peaks(img,roi)
		count+=1
		seen=PackedInt32Array(values)
		if values.any(func(v:int):return v>=4):
			if pixel_ms<0:
				pixel_ms=(Time.get_ticks_usec()-cursor_at)/1000.0
				after_long=prior!=null and prior.done
		if prior!=null:
			long_when_stop=prior.analyzed
			if long_pixel_ms<0:
				var d: Dictionary=book.shot.tracks[paths.find(long)]
				var rect: Rect2=line._band_rect(d,line.HEADER+line.layer_slot(int(d.layer))*line.row_height)
				var narrow:=Rect2(transform*rect.position,transform*rect.end-transform*rect.position)
				narrow=narrow.intersection(Rect2(Vector2.ZERO,Vector2(root.size)))
				narrow.size.x=minf(220.0,narrow.size.x)
				if narrow.size.x>20.0 and _pixel_peaks(img,narrow.grow(-2)).any(func(v:int):return v>=4):
					long_pixel_ms=(Time.get_ticks_usec()-cursor_at)/1000.0
		if wav!=null:
			short_after=wav.analyzed
	print("WAVPAIR ",JSON.stringify({"case":mode,"actual_order":actual_order,"drop_to_band_ms":band_ms,"drop_to_model_ms":data_ms,"drop_to_pixels_ms":pixel_ms,"long_already_analyzed":after_long,"max_frame_ms":largest,"tile_ms":tile_ms,"long_first_pixels":long_pixel_ms,"long_analyzed":long_when_stop,"short_analyzed":short_after,"clip_rect":str(last_rect),"pixel_attempts":count,"pixel_marks":seen,"tracks":book.shot.tracks.size()}))

	fails += int(band_ms<0.0 or book.get_edit_history().position!=history_before+1)
	if mode=="long_first":
		fails += int(long_pixel_ms<0.0 or long_when_stop<0.5 or (pixel_ms<0.0)!=baseline)
		fails += int(not baseline and after_long)
		var reference := {}
		for src:String in paths:
			var observed_wave: Wave=line._waveforms.get(src)
			var direct := Wave.new(src)
			for a: Wave in [observed_wave,direct]:
				var guard := 0
				while a!=null and not a.done and guard<6500:
					a.advance()
					guard+=1
			fails += int(observed_wave==null or not observed_wave.done or not direct.done or observed_wave.peaks!=direct.peaks)
			reference[src.get_file()]={"width":direct.peaks.size(),"peak_hash":hash(direct.peaks)}
		book.seek(0.30)
		book._play.pressed.emit()
		for i in 6:
			await process_frame
		var pcm := {}
		for track: Dictionary in book.shot.tracks:
			var slot: Variant=book._canvas._playing.get(track.id)
			if not (slot is AudioStreamPlayer) or slot.stream==null:
				fails+=1
				continue
			var emitted: AudioStreamPlayback=slot.stream.instantiate_playback()
			var expected_stream:=AudioStreamWAV.load_from_file(String(track.source))
			if expected_stream==null:
				fails+=1
				continue
			var expected:=expected_stream.instantiate_playback()
			emitted.start(0.30)
			expected.start(0.30)
			var heard:=emitted.mix_audio(1.0,1024)
			var want:=expected.mix_audio(1.0,1024)
			var nonzero := false
			for sample in heard:
				if sample.length()>0.01:
					nonzero=true
					break
			fails+=int(heard!=want or heard.size()!=1024 or not nonzero)
			pcm[track.source.get_file()]=hash(heard)
			emitted.stop()
			expected.stop()
		book.pause()
		var before_clear: Variant=line._waveforms.get(short)
		book.undo_edit()
		for i in 4:
			await process_frame
		var cancelled: bool=book.shot.tracks.is_empty() and line._waveforms.is_empty()
		fails += int(not cancelled)
		book.redo_edit()
		for i in 4:
			await process_frame
		var distinct: bool=book.shot.tracks.size()==2 and not is_same(before_clear,line._waveforms.get(short))
		fails += int(not distinct)
		pair_exact={"peak":reference,"pcm":pcm,"undo_removed":cancelled,"redo_new_reader":distinct,"long_first_pixels":long_pixel_ms,"short_first_pixels":pixel_ms,
			"actual_order":actual_order,"long_done_at_short_pixels":after_long}
	elif mode=="hidden":
		fails+=int(pixel_ms>0.0 or short_after>0.0)
	else:
		fails+=int(pixel_ms<0.0)
