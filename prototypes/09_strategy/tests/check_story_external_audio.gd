extends "res://tests/check_story_editor.gd"


const AUDIO_RELEASE_TIMEOUT_MS := 1500


func _run() -> void:
	var playback_ids: Array[int] = []
	var folder := "user://author-audio-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var a := folder.path_join("雨の音.wav")
	var b := folder.path_join("鐘の音.wav")
	var doc_path := folder.path_join("scene.json")
	_write_sound(a, 1500, 262)
	_write_sound(b, 2200, 392)

	var workshop := MapEditor.new()
	workshop.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(workshop)
	await process_frame
	workshop._open_events()
	var editor: Control = workshop.get_child(workshop.get_child_count() - 1)
	var box = editor._shot
	box.select_track(4)
	var track: Dictionary = box.shot.tracks[4]
	for control in box._fields.get_children():
		if control is Button and control.text.ends_with("素材と時間"):
			control.pressed.emit()
			break
	var original := String(track.source)
	var chooser := _open_source(box)
	_check(chooser != null and chooser.access == FileDialog.ACCESS_FILESYSTEM,
		"音のトラックでプロジェクト外の音声を選べる")
	chooser.file_selected.emit(ProjectSettings.globalize_path(folder.path_join("missing.wav")))
	_check(track.source == original, "開けない音声で指定を上書きしない")
	await process_frame
	chooser = _open_source(box)
	chooser.file_selected.emit(ProjectSettings.globalize_path(a))
	_check(track.source == ProjectSettings.globalize_path(a), "選んだ音声を割り当てる")
	await process_frame
	box.seek(0.6)
	box._toggle()
	var player: AudioStreamPlayer = box._canvas._playing.get("rain")
	remember_playback(player, playback_ids)
	_check(player != null and player.playing and is_equal_approx(player.stream.get_length(), 1.5),
		"外部の音声を再生する")
	var first_stream := player.stream
	chooser = _open_source(box)
	chooser.file_selected.emit(ProjectSettings.globalize_path(b))
	remember_playback(player, playback_ids)
	_check(player.stream != first_stream and is_equal_approx(player.stream.get_length(), 2.2)
		and player.playing, "下見中に別の音声へ切り替わる")
	box.pause()
	_check(box._canvas._playing.is_empty(), "一時停止中は音声を止める")
	box.seek(2.5)
	box._toggle()
	_check(box._canvas._playing.is_empty(), "音源の終わりを過ぎたら鳴らさない")
	box.pause()

	var restored := MapEditor.Document.new()
	_check(workshop.doc.save(doc_path) == OK and restored.open(doc_path) == OK, "音声を割り当てたシナリオを保存して開き直す")
	workshop.queue_free()
	await process_frame
	var game_view := preload("res://scripts/strategy/scenario_event_view.gd").new()
	root.add_child(game_view)
	game_view.begin(restored.data.events[0], {})
	game_view._process(0.9)
	var game_sound: AudioStreamPlayer = game_view._canvas._playing.get("rain")
	remember_playback(game_sound, playback_ids)
	_check(game_sound != null and game_sound.playing and is_equal_approx(game_sound.stream.get_length(), 2.2)
		and absf(game_sound.volume_db - linear_to_db(0.32)) < 0.01, "ゲームと同じ画面で再読込した外部音源と音量を使う")
	game_view._advance()
	_check(game_view.flow.current().kind == "dialogue" and game_view._canvas._playing.is_empty(), "会話の入力待ちになると止まる")
	game_view.queue_free()
	# 停止した音声は、ノードが消えた後も音声サーバーの次の処理まで残る。
	var deadline := Time.get_ticks_msec() + AUDIO_RELEASE_TIMEOUT_MS
	await process_frame
	while playback_ids.any(is_instance_id_valid):
		if Time.get_ticks_msec() >= deadline:
			_check(false, "停止した音声の解放を確認できなかった")
			break
		await process_frame
	for path: String in [a, b, doc_path]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	print("戦略演出の外部音声　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func remember_playback(player: AudioStreamPlayer, playback_ids: Array[int]) -> void:
	if player != null and player.has_stream_playback():
		playback_ids.append(player.get_stream_playback().get_instance_id())


func _open_source(box: Control) -> FileDialog:
	for node in box._fields.get_children():
		if node is Button and node.text == "素材を選ぶ…":
			node.pressed.emit()
			for dialog in box.get_children():
				if dialog is FileDialog and not dialog.is_queued_for_deletion():
					return dialog
	return null


func _write_sound(path: String, ms: int, hz: float) -> void:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(ms * 8)
	for i in samples.size():
		samples[i] = int(sin(TAU * hz * i / 8000.0) * 20.0) & 255
	stream.data = samples
	_check(stream.save_to_wav(path) == OK, "試験用の音声を書き出す")
