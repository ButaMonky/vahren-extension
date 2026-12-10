# 音声帯から音源の終点を開き、字幕・分割・持ち運びと照合する。
extends "res://tests/editor_cutscene_waveform.gd"

const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const END := 5.25
const CAPTION := "渡し守が鐘を合図にする"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var local_folder := "user://audio-source-end-%d" % Time.get_ticks_usec()
	var folder := ProjectSettings.globalize_path(local_folder)
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	var wav := local_folder.path_join("source/voice.wav")
	var mp3 := local_folder.path_join("source/end.mp3")
	if not _check(_wav(wav, false) and _write(mp3, Marshalls.base64_to_raw(SILENCE_MP3)),
			"長さが分かるWAVと波形のないMP3を用意する"):
		_finish_source()
		return
	var narration := _audio("voice", "声の帯", wav, 2.0, 7.0)
	narration.source_in = 0.75
	narration.properties = {"volume": 0.5}
	var shot := {"duration": 8.0, "tracks": [narration,
		{"id": "caption", "kind": "caption", "start": 4.8, "end": 5.8, "properties": {"text": CAPTION}},
		_audio("short", "帯を先に切った声", wav, 0.0, 0.5),
		_audio("missing", "見つからない声", source.path_join("missing.wav"), 0.0, 1.0),
		_audio("mp3", "圧縮音声", mp3, 6.0, 7.5)]}
	var work := Editor.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot(shot)
	await process_frame
	var packaged := await _exercise_source(work, folder, source)
	work.queue_free()
	await process_frame
	if packaged and _check(DirAccess.rename_absolute(source, folder.path_join("元の作品")) == OK,
			"送り出し側を閉じて、音源フォルダーを元のパスから外す"):
		var receiver := Editor.new()
		root.add_child(receiver)
		receiver.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _read_moved(receiver, folder, wav)
		receiver.queue_free()
		await process_frame
	_finish_source()


func _exercise_source(work, folder: String, source: String) -> bool:
	var jump := _audio_button(work, 0)
	if not _check(jump != null and not jump.disabled, "音声帯の「素材と時間」から音源の終わりへ移れる"):
		return false
	var old: Dictionary = work.shot.duplicate(true)
	var edits := [0]
	work.edited.connect(func(): edits[0] += 1)
	work._timeline._zoom = 4.0
	work._timeline._view_start = 0.0
	work.seek(4.9)
	work._toggle()
	work.set_process(false)
	_check(work._canvas._playing.has("voice")
		and is_equal_approx(db_to_linear(work._canvas._playing.voice.volume_db), 0.5), "音量50%で台詞が再生される")
	jump.pressed.emit()
	_check(is_equal_approx(work.time, END) and work._current().id == "voice" and not work._playing,
		"移動ボタンは同じ帯を選んだまま、進行を止めて音源が尽きる時刻へ移る")
	var shown: Array = work._canvas._pose.captions
	_check(shown.size() == 1 and shown.front().pose.text == CAPTION and work._canvas._playing.is_empty(),
		"音源の終わりで字幕は残り、台詞の音は止まっている")
	_check(work._timeline.pixel(END) < work._timeline.size.x and work._timeline._zoom == 4.0,
		"拡大率を保ち、画面外だった終点を時間軸に出す")
	_check(edits[0] == 0 and work.shot == old, "移動しても作品のデータと履歴を変更しない")
	var in_point := work.find_child("StoryAudioSourceIn", true, false) as SpinBox
	if not _check(in_point != null and work._canvas._sounds.size() == 1, "音源の長さは再生と同じ一つの読み込みを使う"):
		return false
	in_point.value = 4.5
	_check(jump.disabled, "素材の終わりを越える開始位置では移動ボタンを切る")
	in_point.value = 0.75
	_check(not jump.disabled and is_equal_approx(work._audio_source_end_at, END),
		"開始位置の入力を戻すと同じ画面で終点表示が更新される")

	for index: int in [2, 3]:
		jump = _audio_button(work, index)
		var info := work.find_child("StoryAudioSourceEndInfo", true, false) as Label
		_check(jump != null and jump.disabled and info != null and ("範囲外" if index == 2 else "取得できません") in info.text,
			"帯の範囲外と素材欠落を区別し、編集位置を動かさない")
	jump = _audio_button(work, 4)
	if not _check(jump != null and not jump.disabled, "波形を表示しないMP3にも終わりの表示がある"):
		return false
	var mp3 := Canvas.load_audio(work._current().source)
	jump.pressed.emit()
	_check(is_equal_approx(work.time, 6.0 + mp3.get_length()), "MP3も再生側と同じ長さで時刻を示す")

	_audio_button(work, 0)
	work.seek(4.0)
	var split := work.find_child("StoryTrackSplit", true, false) as Button
	if not _check(split != null and not split.disabled, "同じ音声帯を途中で分割できる"):
		return false
	split.pressed.emit()
	jump = _audio_button(work, 1)
	if not _check(jump != null and not jump.disabled and work._current().has("source_clock"), "分割後の右帯を選ぶ"):
		return false
	jump.pressed.emit()
	_check(is_equal_approx(work.time, END), "素材時計を保つ右帯も分割する前と同じ終点へ移る")
	var capture := OS.get_environment("VAHREN_AUDIO_SOURCE_END_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK,
			"字幕と時刻、選択した音声帯の終了欄を実画面に残す")

	var document := Author.new()
	document.data = Loader.load_json("res://data/strategy/city_workshop.json")
	var portable_shot: Dictionary = work.shot.duplicate(true)
	portable_shot.tracks = portable_shot.tracks.filter(func(track): return track.id != "missing")
	document.data.events[0].nodes[0].shot = portable_shot
	var draft := source.path_join("台本.json")
	var package := folder.path_join("送り出す作品")
	return _check(document.save(draft) == OK and document.open(draft) == OK
		and document.export_portable(package) == OK
		and DirAccess.rename_absolute(package, folder.path_join("受け取る作品")) == OK,
		"字幕と声を保存し、書き出した作品を別の場所へ移す")


func _read_moved(work, folder: String, original_wav: String) -> void:
	var document := Author.new()
	var path := folder.path_join("受け取る作品").path_join(Author.Assets.FILE_NAME)
	if not _check(not FileAccess.file_exists(original_wav) and document.open(path) == OK, "元の声を参照せず移設先の演出を開く"):
		return
	work.edit_shot(document.data.events[0].nodes[0].shot)
	var jump := _audio_button(work, 1)
	if not _check(jump != null and not jump.disabled and work._current().source.begins_with(path.get_base_dir()),
			"移設先の声の帯を選ぶ"):
		return
	jump.pressed.emit()
	_check(is_equal_approx(work.time, END) and work._canvas._pose.captions.size() == 1,
		"作品を移した後も音が終わる同じ位置で字幕を確認できる")
	work.seek(4.9)
	work._toggle()
	work.set_process(false)
	_check(not work._canvas._playing.is_empty(), "移設した音声を実際に再生できる")
	work.pause()


func _audio_button(work, index: int) -> Button:
	work.select_track(index)
	if not work._settings_open:
		for child: Node in work._fields.get_children():
			if child is Button and "素材と時間" in child.text:
				child.pressed.emit()
				break
	return work.find_child("StoryAudioSourceEnd", true, false) as Button


func _finish_source() -> void:
	print("音源と字幕の位置　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
