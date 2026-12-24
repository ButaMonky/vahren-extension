# WAVドロップ専用の準備部品を、他の入力・音声と分離して検証する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const HELPER := "res://scripts/strategy/cutscene_wav_drop_prepared.gd"
const RATE := 48000
const WINDOW := {"first": 0.0, "end": 1.0, "columns": 240}

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


# 計数と失敗項目だけを記録する。
func _check(condition: bool, title: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("FAIL ", title)


# 左右逆位相で、高低が異なる同じ1秒を何度も持つ。既存素材を使わない。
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


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var script: GDScript = load(HELPER) if ResourceLoader.exists(HELPER, "GDScript") else null
	_check(script != null, "限定準備部品が存在する")
	if script == null:
		print("WAV_FIRST_VISIBLE_RESULT ", passed, " pass ", failed, " fail")
		quit(1)
		return
	var suffix := str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec())
	var path := "user://wav-visible-normal-" + suffix + ".wav"
	var invalid := "user://wav-visible-invalid-" + suffix + ".wav"
	var clip := "user://wav-visible-short-" + suffix + ".wav"
	if not _fixture(path, RATE * 120) or not _fixture(invalid, RATE, false, true) or not _fixture(clip, RATE):
		quit(2)
		return
	var reader: RefCounted = script.new()
	var original_hash := FileAccess.get_sha256(path)
	var prepared: Dictionary = reader.prepare(path, WINDOW)
	_check(not prepared.is_empty(), "先頭の有効WAVを準備できる")
	if not prepared.is_empty():
		var peaks: RefCounted = prepared.peaks
		var wave: AudioStreamWAV = prepared.stream
		_check(prepared.seconds == 120.0 and peaks.first_frame == 0 and peaks.end_frame == RATE, "帯の長さと波形の区間を混同しない")
		_check(peaks.minima[24] == 0 and peaks.minima[84] == -24000 and peaks.maxima[84] == 24000
			and peaks.maxima[150] == 9400 and peaks.maxima[218] == 2500, "無音・高・中・低を左右まとめて保持")
		_check(wave.get_length() == 120.0 and wave.stereo and wave.mix_rate == RATE and wave.data.size() == 23040000, "本当の再生用PCMを一度だけ保持")
		_check(prepared.pcm_read == 23232000 and not prepared.reused, "先頭表示の読取量と再生用PCMを記録")
		var same: Dictionary = reader.prepare(path, WINDOW, prepared)
		_check(same.reused and same.pcm_read == 0 and is_same(same.stream, wave) and is_same(same.peaks, peaks), "再ドロップの同じ窓は読取0")
		var deep: Dictionary = reader.prepare(path, {"first":90.0,"end":91.0,"columns":240}, prepared)
		_check(not deep.is_empty() and is_same(deep.stream, wave) and deep.pcm_read == 192000 and deep.peaks.first_frame == RATE * 90
			and deep.peaks.maxima[84] == 9400 and deep.peaks.maxima[roundi(deep.peaks.maxima.size() * 0.625)] == 24000, "90秒窓を再生用PCM再ロードなしで更新")
		_check(reader.matches_source(path,prepared), "ファイル世代が一致する")
		_check(not reader.matches_source(clip,prepared), "別素材に以前の波形と実音を使わない")
		_check(reader.prepare(path, WINDOW, prepared, func(): return true).is_empty(), "読取前取消では結果を返さない")
		_check(reader.prepare(path, {"first":0.0,"end":8.0,"columns":240}, prepared).is_empty(), "大きすぎる窓は従来経路")
		_check(reader.prepare(path, {"first":5.0,"end":1.0,"columns":240}, prepared).is_empty(), "逆順窓では波形を偽らない")
		var original_stream := AudioStreamWAV.load_from_file(path)
		_check(original_stream != null and wave.data == original_stream.data, "従来のPCMとバイト単位で一致")
		_check(FileAccess.get_sha256(path) == original_hash, "準備によって入力を書き換えない")
	_check(reader.prepare(invalid, WINDOW).is_empty(), "タグ3を通常PCM16と誤認しない")
	_check(reader.prepare("user://missing-" + suffix + ".wav", WINDOW).is_empty(), "欠落を従来の失敗処理へ戻す")
	_check(reader.prepare(clip, {"first":0.95,"end":1.05,"columns":520}).peaks.end_frame == RATE, "クリップの終端へ切り詰め")
	await _board_test(path, clip)
	# 作った検査ファイルのみ片付ける。
	for temporary: String in [path,invalid,clip]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	print("WAV_FIRST_VISIBLE_RESULT ", passed, " pass ", failed, " fail")
	quit(int(failed > 0))

# 実際のレイヤー取り込み・選択・履歴の入口で、準備結果が使われるかを確認する。
func _board_test(path: String, short_file: String) -> void:
	var board: Control = Board.new()
	root.size = Vector2i(1600, 900)
	root.gui_embed_subwindows = true
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	board.edit_shot({"duration": 125.0, "layer_order": "free", "tracks": []})
	await process_frame
	var line: Control = board.get("_timeline")
	line.set("_scale_level", 18)
	line.set("_drag_scale", float(line.call("_timeline_width")) / 60.0)
	line.call("scroll_to_time", 0.0)
	var started := Time.get_ticks_usec()
	board.call("_import_dropped_media", PackedStringArray([ProjectSettings.globalize_path(path)]), {"layer": 1, "at": 0.0})
	var timeout := Time.get_ticks_msec() + 9500
	while board.get("_media_import_thread") != null and Time.get_ticks_msec() < timeout:
		await process_frame
	var drops_us := Time.get_ticks_usec() - started
	var tracks: Array = board.get("shot").tracks
	_check(tracks.size() == 1 and tracks[0].end == 120.0, "既存のレイヤーへ正常配置し、素材尺を維持")
	print("WAV_BOARD_LOGICAL_FIRST_US ", drops_us, " visible_view=1s; 実画面の時刻ではない")
	var enabled := tracks.size() == 1 and line.has_method("_visible_wav_tile")
	_check(enabled, "可視準備を実ツールの帯へ接続")
	if enabled:
		var tile: Dictionary = line.call("_visible_wav_tile", tracks[0])
		_check(not tile.is_empty() and tile.peaks.maxima[roundi(tile.peaks.maxima.size() * 0.35)] == 24000, "最初の帯に元の音声の波形")
		var source: String = ProjectSettings.globalize_path(path)
		var canvas: Control = board.get("_canvas")
		var sounds: Dictionary = canvas.get("_sounds")
		_check(not tile.is_empty() and is_same(sounds.get(source), tile.stream), "同じ資源を編集プレビュー再生へ使用")
		line.call("scroll_to_time", 90.0)
		line.call("_visible_wav_tile", tracks[0])
		timeout = Time.get_ticks_msec() + 3500
		var deep: Dictionary = {}
		while Time.get_ticks_msec() < timeout:
			await process_frame
			deep = line.call("_visible_wav_tile", tracks[0])
			if not deep.is_empty():
				break
		_check(not deep.is_empty() and deep.peaks.maxima[roundi(deep.peaks.maxima.size() * 0.625)] == 24000 and is_same(deep.stream, tile.stream), "90秒の別の形へ移っても再生用PCMは同じ")
		timeout = Time.get_ticks_msec() + 3000
		while board.get("_wav_inspector_waiting") and Time.get_ticks_msec() < timeout:
			await process_frame
		var settings: Control = board.get("_fields")
		var input: SpinBox = settings.find_child("StoryAudioSourceIn", true, false) as SpinBox
		if input != null and input.editable:
			input.get_line_edit().grab_focus()
			input.value = 0.25
		_check(input != null and input.editable and root.gui_get_focus_owner() == input.get_line_edit()
			and is_equal_approx(float(board.call("_current").get("source_in", 0.0)), 0.25),
			"設定欄の入力とフォーカスが、後から正しい帯につながる")
		_check(board.undo_edit() and float(board.call("_current").get("source_in", 0.0)) == 0.0, "音源位置変更だけをまず戻す")
		_check(board.undo_edit() and board.get("shot").tracks.is_empty(), "取り込み全体を1度で元に戻す")
		_check(board.redo_edit() and board.get("shot").tracks.size() == 1, "やり直しは元の帯を復元")
		# 操作できない履歴の指定では、まだ切替中の古い設定欄を見せない。
		board.set("_wav_inspector_waiting", true)
		_check(not board.restore_edit_history_position(-10) and board.get("_wav_inspector_waiting"),
			"存在しない履歴では先行描画中の設定状態を壊さない")
		board.call("_clear_wav_inspector_wait")
		var inspector: Variant = board.get("_inspector")
		var old_mode: int = inspector.contents.process_mode
		board.call("_start_wav_inspector_wait")
		board.call("_start_wav_inspector_wait")
		board.call("_clear_wav_inspector_wait")
		_check(inspector.contents.process_mode == old_mode and inspector.contents.modulate.a == 1.0,
			"連続で設定欄の切替を予約しても無効状態が残らない")
		# 実際の終了入力で帯を短くしたとき、窓側が素材の1秒を縮めて表示しない。
		board.select_track(0)
		var main_fields: Control = board.get("_fields")
		var end_time := main_fields.find_child("StoryTrackEnd", true, false) as SpinBox
		if end_time != null:
			end_time.value = 0.45
		line.call("scroll_to_time", 0.0)
		var retained_track: Dictionary = board.get("shot").tracks[0]
		# #2434：最後の音声帯が履歴で外れた後は取り込み直後用のPCMを解放し、通常の波形表示になる。
		_check(line.call("_visible_wav_tile", retained_track).is_empty() and board.get("_wav_drop_seed").is_empty(),
			"取り込みを戻してやり直した帯は、取り込み直後用のPCMを再投入しない")
		# 通常の解析は120秒分を少しずつ読むので、完了してから描いた線を読む。
		timeout = Time.get_ticks_msec() + 30000
		var drawn: Dictionary = {}
		while Time.get_ticks_msec() < timeout:
			line.queue_redraw()
			await process_frame
			var wave: RefCounted = line.call("_audio_waveform", retained_track)
			if wave != null and wave.done:
				break
		line.queue_redraw()
		await process_frame
		await process_frame
		drawn = line.get("_wave_lines").get(retained_track.id, {})
		# 素材の頭から帯の長さ0.45秒ぶんだけを使う（全体を帯へ縮めていない）。
		var finished: RefCounted = line.call("_audio_waveform", retained_track)
		_check(finished != null and finished.done and not drawn.is_empty()
			and is_equal_approx(float(drawn.get("fraction", -1.0)), 0.45 / float(finished.seconds))
			and is_zero_approx(float(drawn.get("source_fraction", -1.0))),
			"切った帯の波形は素材の頭から0.45秒ぶんだけを使う")
		var limit_x: float = line.call("pixel", float(retained_track.end)) + 1.0
		var inside: bool = not drawn.is_empty() and not drawn.lines.is_empty() and drawn.rect.end.x <= limit_x
		if inside:
			for point: Vector2 in drawn.lines:
				inside = inside and point.x <= limit_x
		_check(end_time != null and is_equal_approx(float(retained_track.end), 0.45) and inside,
			"途中で切った帯に通常の波形を描き、終端後の音の波形は描かない")
		var on_screen := false
		if inside:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			# 一番高い縦線の先寄りを読み、帯の地色より明るいことを確かめる。
			var top := 0
			for i in range(0, drawn.lines.size(), 2):
				if drawn.lines[i].y < drawn.lines[top].y:
					top = i
			var probe: Vector2 = drawn.lines[top].lerp(drawn.lines[top + 1], 0.2)
			# 画面は拡大縮小して描くので、最後の変換まで掛けた位置を読む。波形の上の余白は帯の地色。
			var to_image: Transform2D = root.get_final_transform() * line.get_global_transform_with_canvas()
			var at: Vector2 = to_image * probe
			var base: Vector2 = to_image * Vector2(probe.x, drawn.rect.position.y + 2.5)
			var wave_light := image.get_pixelv(Vector2i(at)).get_luminance()
			var base_light := image.get_pixelv(Vector2i(base)).get_luminance()
			print("WAV_REDO_WAVE_PIXEL ", wave_light, " base ", base_light, " at ", at, " points ", drawn.lines.size())
			on_screen = wave_light > base_light + 0.1
		_check(on_screen, "やり直した帯の波形が画面に実際に出る")
		_check(board.undo_edit() and float(board.get("shot").tracks[0].end) == 120.0, "終了位置のUndoを取り込みと分離")
		var checkpoint: int = int(board.get("_history_position"))
		board.call("_import_dropped_media", PackedStringArray([source]), {"layer": 0, "at": 0.0})
		timeout = Time.get_ticks_msec() + 9000
		while board.get("_media_import_thread") != null and Time.get_ticks_msec() < timeout:
			await process_frame
		_check(board.get("shot").tracks.size() == 1 and int(board.get("_history_position")) == checkpoint,
			"配置不能では先行波形が準備済みでも帯と履歴を増やさない")
		board.call("_import_dropped_media", PackedStringArray([source]), {"layer": 2, "at": 0.0})
		board.call("_cancel_media_import")
		timeout = Time.get_ticks_msec() + 9000
		while board.get("_media_import_thread") != null and Time.get_ticks_msec() < timeout:
			await process_frame
		_check(board.get("shot").tracks.size() == 1 and int(board.get("_history_position")) == checkpoint,
			"取消で準備結果を公開しない")
		# 同じ素材でも、時間の違う未選択の帯が選択中の窓を横取りしない。
		board.call("_import_dropped_media", PackedStringArray([source]), {"layer": 2, "at": 0.0})
		timeout = Time.get_ticks_msec() + 10000
		while (board.get("_media_import_thread") != null or board.get("_wav_inspector_waiting")) and Time.get_ticks_msec() < timeout:
			await process_frame
		var pair: Array = board.get("shot").tracks
		if pair.size() == 2:
			board.select_track(0)
			var first_fields: Control = board.get("_fields")
			var first_offset := first_fields.find_child("StoryAudioSourceIn", true, false) as SpinBox
			if first_offset != null:
				first_offset.value = 0.5
			board.select_track(1)
			line.call("scroll_to_time", 5.0)
			line.call("_visible_wav_tile", pair[1])
			line.call("_visible_wav_tile", pair[0])
			var request: Dictionary = line.get("_wav_view_request")
			_check(not request.is_empty() and request.get("track") == pair[1].id, "同じ素材の未選択帯に選択中の波形更新を奪われない")
			timeout = Time.get_ticks_msec() + 5000
			while (line.get("_wav_view_worker") != null or not line.get("_wav_view_request").is_empty()) \
					and Time.get_ticks_msec() < timeout:
				await process_frame
			line.set_process(false)
			line.set("_wav_view_request", {})
			if line.get("_wav_view_worker") != null and not line.get("_wav_view_worker").is_alive():
				line.call("_advance_wav_view")
			var late := Thread.new()
			var slow := func() -> Dictionary:
				OS.delay_msec(220)
				return {}
			if line.get("_wav_view_worker") == null and late.start(slow) == OK:
				line.set("_wav_view_worker", late)
				line.set("_wav_view_running", {"track":pair[1].id})
				var host: Node = line.get_parent()
				var start := Time.get_ticks_usec()
				host.remove_child(line)
				host.add_child(line)
				_check(Time.get_ticks_usec() - start < 130000 and line.get("_wav_view_running").is_empty(),
					"処理中の別窓の移し替えは待たず、次の要求を妨げない")
				line.call("scroll_to_time", 17.0)
				line.call("_visible_wav_tile", pair[1])
				line.call("_advance_wav_view")
				var exclusive := late.is_alive() and line.get("_wav_view_worker") == null
				host.remove_child(line)
				host.add_child(line)
				line.call("scroll_to_time", 20.0)
				line.call("_visible_wav_tile", pair[1])
				line.call("_advance_wav_view")
				_check(exclusive and late.is_alive() and line.get("_wav_view_worker") == null
					and not line.get("_wav_view_request").is_empty(), "別窓を2回移しても退役中の1作業と最新待ち1件だけ")
				var resumed: Dictionary = {}
				timeout = Time.get_ticks_msec() + 4000
				while Time.get_ticks_msec() < timeout:
					await process_frame
					resumed = line.call("_visible_wav_tile", pair[1])
					if not resumed.is_empty():
						break
				_check(not resumed.is_empty() and resumed.peaks.first_frame == 20 * RATE,
					"退役後に旧17秒でなく最新の20秒の窓を取得する")

			else:
				_check(false, "別窓の移し替えの遅延条件")
		else:
			_check(false, "同じ素材の2帯を用意")
	# 元のドロップがフォルダや既存動画の差し替えなら新しいWAV経路を使わない。
	var isolated := ProjectSettings.globalize_path("user://direct-drag-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_absolute(isolated)
	var copy := isolated.path_join("sole.wav")
	DirAccess.copy_absolute(ProjectSettings.globalize_path(short_file), copy)
	for reason in ["folder", "replace"]:
		var args := PackedStringArray([isolated if reason == "folder" else ProjectSettings.globalize_path(path)])
		var target := {"layer":3,"at":0.0}
		if reason == "replace":
			target.video_id = "not-a-video"
		board.call("_import_dropped_media", args, target)
		var job: RefCounted = board.get("_media_import_job")
		_check(job != null and job.get("wav_view").is_empty(), "単体直接ファイル以外を先行準備に入れない " + reason)
		board.call("_cancel_media_import")
		var done := Time.get_ticks_msec() + 9500
		while board.get("_media_import_thread") != null and Time.get_ticks_msec() < done:
			await process_frame
	DirAccess.remove_absolute(copy)
	DirAccess.remove_absolute(isolated)
	board.edit_shot({"duration":1.0,"tracks":[]})
	board.queue_free()
	await create_timer(0.25).timeout
