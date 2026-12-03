# 音の帯でPCM波形・無音・素材の終わりを確かめ、戻り方向へのスクラブと再生を試す。
extends SceneTree

const Editor := preload("res://scripts/strategy/cutscene_editor.gd")
const Waveform := preload("res://scripts/strategy/cutscene_waveform.gd")
const SILENCE_MP3 := "/+MYxAAAAANIAAAAAExBTUUzLjEwMSAoYmV0YSAzKVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxDsAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxHYAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV/+MYxLEAAANIAAAAAFVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV"

var passed := 0
var failed := 0


# 場面の初期化後に試験画面を開く。
func _initialize() -> void:
	call_deferred("_run")


# ゲームの再生機能を残したまま、実際の編集画面に波形が出ることを確かめる。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://waveform-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var work := Editor.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _exercise(work, folder)
	work.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await process_frame
	print("音の波形　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 4秒のPCMを2種類と、既存再生用の短い無音MP3を1本使う。
func _exercise(work, folder: String) -> void:
	var mono := folder.path_join("mono.wav")
	var stereo := folder.path_join("stereo.wav")
	var mp3 := folder.path_join("silence.mp3")
	var compressed := Marshalls.base64_to_raw(SILENCE_MP3)
	if not _check(_wav(mono, false) and _wav(stereo, true) and _write(mp3, compressed),
			"無音と強弱を持つ8ビット、片方だけ鳴る16ビット、MP3の素材を作る"):
		return
	var tracks := [
		_audio("mono", "素材の後ろに空き", mono, 2.0, 7.0),
		_audio("stereo", "途中で切る音", stereo, 0.5, 3.0),
		_audio("mp3", "圧縮音声", mp3, 8.0, 10.0),
		{"id": "title", "kind": "caption", "title": "場面の字幕", "start": 0.0, "end": 11.0,
			"properties": {"text": "港の鐘
音の長さと無音をタイムラインで確認", "x": 960.0, "y": 540.0}, "keys": {}},
	]
	var original := tracks.duplicate(true)
	work.edit_shot({"duration": 11.0, "tracks": tracks})
	if not _check(work._timeline.has_method("_audio_waveform"), "タイムラインに波形表示がある"):
		return
	var wait_until := Time.get_ticks_msec() + 4000
	while work._timeline.is_processing() and Time.get_ticks_msec() < wait_until:
		await process_frame
	var waves: Array = [work._timeline._audio_waveform(tracks[0]), work._timeline._audio_waveform(tracks[1]),
		work._timeline._audio_waveform(tracks[2])]
	if not _check(waves.all(func(wave): return wave != null and wave.done), "編集を止めず2つのWAVの解析を終える"):
		return
	var a = waves[0]
	var b = waves[1]
	_check(is_equal_approx(a.seconds, 4.0) and is_equal_approx(b.seconds, 4.0), "モノラルとステレオの実際の素材長は4秒")
	if not _check(not a.peaks.is_empty() and not b.peaks.is_empty(), "8ビットと16ビットの波形を作る"):
		return
	_check(_peak(a, 0.5) == 0.0 and is_equal_approx(_peak(a, 1.5), 0.75) and _peak(a, 2.5) == 0.0,
		"8ビットの無音と強い区間を区別する")
	_check(is_equal_approx(_peak(b, 1.5), 0.5) and is_equal_approx(_peak(b, 3.5), 0.375),
		"16ビットの左右をまとめ、片側の負のピークも描く")
	_check(waves[2].peaks.is_empty() and waves[2].message.contains("波形なし"), "MP3は波形なしと区別する")
	var partial := Waveform.new(mono)
	partial.advance()
	partial.advance()
	_check(not partial.done and partial.analyzed > 0.0 and partial.analyzed < partial.seconds,
		"すべて読み終える前に解析済みの箇所を表示できる")

	await _check_screen(work)
	_check(work._timeline._audio_waveform(tracks[0]) == a, "スクラブで波形を解析し直さない")
	_check(work.shot.tracks == original, "波形で保存データを変えない")
	work.seek(3.4)
	work._toggle()
	work.set_process(false)
	_check(work._canvas._playing.has("mono") and work._canvas._playing.mono.stream is AudioStreamWAV
		and not work._canvas._playing.has("stereo"), "WAVを再生し、帯が終わった音は鳴らさない")
	work.seek(6.5)
	_check(not work._canvas._playing.has("mono"), "帯が続いていても素材の終わりで再生が止まる")
	work.seek(8.02)
	_check(work._canvas._playing.has("mp3") and work._canvas._playing.mp3.stream is AudioStreamMP3,
		"波形のない実ファイルのMP3も再生できる")
	work.pause()


# 帯を越える音が描かれず、タイムラインを押したまま逆にドラッグすると再生位置も戻る。
func _check_screen(work) -> void:
	var timeline: Control = work._timeline
	await process_frame
	_mouse(timeline, work._timeline.pixel(6.5), true)
	var before: float = work.time
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = timeline.get_global_transform() * Vector2(work._timeline.pixel(3.0), 14)
	root.push_input(motion)
	_check(absf(before - 6.5) < 0.02 and absf(work.time - 3.0) < 0.02 and work._timeline.dragging,
		"離す前の逆ドラッグで再生位置を3秒へ戻す")
	_mouse(timeline, work._timeline.pixel(3.0), false)
	await process_frame
	await RenderingServer.frame_post_draw
	var scene := root.get_texture().get_image()
	var loud := _pixel(scene, work, 3.5, 0, 5.0)
	var silence := _pixel(scene, work, 4.5, 0, 5.0)
	var long_band := _pixel(scene, work, 6.5, 0, 0.0)
	var active_band := _pixel(scene, work, 5.5, 0, 0.0)
	var trimmed := _pixel(scene, work, 3.5, 1, 0.0)
	var within_trim := _pixel(scene, work, 2.25, 1, 0.0)
	_check(loud.g > silence.g + 0.1, "波形が鳴る所と無音を画面で見分けられる")
	_check(active_band.g > long_band.g + 0.1 and within_trim.g > trimmed.g + 0.1,
		"素材長と帯の終了のうち早い時刻まで波形を描く")
	var capture := OS.get_environment("VAHREN_CUTSCENE_WAVEFORM_CAPTURE")
	if not capture.is_empty():
		_check(scene.save_png(capture) == OK, "1920×1080の編集画面を保存する")


# 音の帯の指定時刻を、画面上の画素へ変換して読む。
func _pixel(image: Image, work, at: float, row: int, offset: float) -> Color:
	var local := Vector2(work._timeline.pixel(at), Editor.Timeline.HEADER + Editor.Timeline.ROW * row + 11.0 - offset)
	return image.get_pixelv(Vector2i(work._timeline.get_global_transform() * local))


# 時間の目盛りの位置に、実際のGUIの押下または解放を送る。
func _mouse(timeline: Control, x: float, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = timeline.get_global_transform() * Vector2(x, 14)
	root.push_input(event)


# 素材の時刻から、一致するピークを読む。
func _peak(wave, at: float) -> float:
	return wave.peaks[floori(at * wave.peaks.size() / wave.seconds)]


# 既存の音トラック形式で、開始・終了と素材を指定する。
func _audio(id: String, title: String, path: String, start: float, end: float) -> Dictionary:
	return {"id": id, "kind": "audio", "title": title, "start": start, "end": end,
		"source": path, "properties": {}, "keys": {}}


# Godotに保存させたWAVを別に読み、実際の8/16ビット変換と照らし合わせる。
func _wav(path: String, stereo: bool) -> bool:
	const RATE := 8000
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.stereo = stereo
	stream.format = AudioStreamWAV.FORMAT_16_BITS if stereo else AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(RATE * 4 * (4 if stereo else 1))
	for i in RATE * 4:
		var part := float(i % RATE) / RATE
		var envelope := 0.25 + 0.75 * pow(0.5 + 0.5 * cos(TAU * (part - 0.5) * 2.0), 1.5)
		if absf(part - 0.5) < 0.025:
			envelope = 1.0
		var tone := sin(TAU * float(i % 32) / 32.0)
		if stereo and i >= RATE:
			var strength := 16384 if i < RATE * 3 else 12288
			samples.encode_s16(i * 4 + 2, roundi(-envelope * absf(tone) * strength))
		elif not stereo and i >= RATE and i < RATE * 2:
			samples.encode_s8(i, roundi(envelope * tone * 96))
		elif not stereo and i >= RATE * 3:
			samples.encode_s8(i, roundi(envelope * tone * 48))
	stream.data = samples
	return stream.save_to_wav(path) == OK


# 同梱した試験用MP3のバイト列を一時ファイルにする。
func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	return true


# 不一致だけを出し、最後に成功数と失敗数をまとめる。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", label)
	return ok
