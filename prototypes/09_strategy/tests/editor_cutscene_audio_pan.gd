# 制作画面から左右の位置と曲線を入力し、持ち運んだ演出のステレオ信号を通常再生で測る。
extends "res://tests/editor_cutscene_audio_mix.gd"

const SCRIPT_PATH := "res://tests/editor_cutscene_audio_pan.gd"
const TONES := [200.0, 350.0, 700.0]
const MIX_OUTPUT := ["author", "rewind", "strategy", "battle"]

var _capture: AudioEffectCapture


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var arguments := OS.get_cmdline_user_args()
	_install_capture()
	if not arguments.is_empty() and arguments[0].begins_with("receive="):
		await _receive(Marshalls.base64_to_utf8(arguments[0].trim_prefix("receive=")))
		print("pan_receiver=" + ("pass" if _fails == 0 else "fail"))
	else:
		var folder := OS.get_temp_dir().path_join("pan-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		var media := folder.path_join("元の音")
		DirAccess.make_dir_recursive_absolute(media)
		if _check(_make_waves(media), "台詞と左右の効果音に、異なる周波数のPCMを用意"):
			var portable := await _author_pan(folder, media)
			if not portable.is_empty():
				_fresh_pan_profile(portable)
		_remove(folder)
	await create_timer(0.15).timeout
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	print("editor_cutscene_audio_pan: 成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _install_capture() -> void:
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.4
	AudioServer.add_bus_effect(0, _capture)


func _make_waves(media: String) -> bool:
	for i: int in TONES.size():
		if not _wave(media.path_join("%d.wav" % i), 6.0, TONES[i]):
			return false
	return true


func _pan_fixture(media: String) -> Dictionary:
	var source: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var tracks: Array[Dictionary] = []
	for i: int in TONES.size():
		var ids := ["voice", "left", "sweep"]
		var band := _voice_track(ids[i], media.path_join("%d.wav" % i), 0.0, 5.0, 0.5)
		band.audio_group = "voice" if i == 0 else "sfx"
		tracks.append(band)
	source.events = [{"id": "pan", "name": "左右に響く鐘", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "左右に響く鐘", "next": "done",
			"shot": {"duration": 5.0, "tracks": tracks}},
		{"id": "done", "kind": "end"}]}]
	source.intro_events = {"blue": "pan"}
	source.factions[0].initiative = 400
	source.factions[1].initiative = 1
	return source


func _author_pan(folder: String, media: String) -> String:
	var map := Editor.new()
	map.initial_data = _pan_fixture(media)
	root.add_child(map)
	var events = map._open_events("pan", "shot")
	var editor = events._shot
	await process_frame
	var buses := AudioServer.bus_count
	_check(_set_base_pan(editor, 1, -100.0) and _set_base_pan(editor, 2, 100.0),
		"音の帯の設定で左端と右端を独立して入力")
	editor.seek(0.0)
	var keys := _set_pan_key(editor, 100.0)
	editor.seek(2.0)
	keys = keys and _set_pan_key(editor, -100.0)
	var key_list := editor.find_child("StoryKeyList", true, false) as OptionButton
	if key_list != null:
		key_list.select(0)
		key_list.item_selected.emit(0)
	var ease := editor.find_child("StoryMotionMethod", true, false) as OptionButton
	if keys and ease != null and not ease.is_item_disabled(1):
		ease.select(1)
		ease.item_selected.emit(1)
	else:
		keys = false
	var authored: Array = editor.shot.tracks[2].get("keys", {}).get("pan", []) if editor.shot.tracks.size() == 3 else []
	if not _check(keys and authored == [[0.0, 100.0, "in"], [2.0, -100.0, "linear"]],
			"キーの入力と加速イージングを画面で指定 " + str(authored)):
		map.queue_free()
		await process_frame
		return ""
	var screenshot := OS.get_environment("VAHREN_AUDIO_PAN_CAPTURE")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(screenshot) == OK, "1920×1080 の制作画面を記録")
	# 設定パネルが開くと下見の画面がいったんツリーから外れて音が止まるので、置き直しを待ってから再生する。
	for i in 4:
		await process_frame
	var started := float(editor.time)
	_play_frozen(editor)
	editor.seek(0.25)
	await _measure_center_left_right("作者の下見", MIX_OUTPUT[0])
	var canvas = editor._canvas
	_check(AudioServer.bus_count == buses + 2 and canvas._playing.has("voice") and canvas._playing.voice.bus == "Master",
		"中央の台詞は元の経路、左右の帯だけが一時バスを使う")
	# #1645（36a2ce0a）：再生中にタイムラインを押すと、既定では停止して再生開始位置へ戻る。
	await _scrub_playhead(editor, 2.0)
	_check(not editor._playing and absf(float(editor.time) - started) < 0.04 and absf(started - 0.25) > 0.1, "再生中にタイムラインを押すと停止して再生開始位置へ戻る")
	await _scrub_playhead(editor, 2.0)
	_play_frozen(editor)
	var late := await _channel_levels()
	_check(absf(float(editor.time) - 2.0) < 0.04 and _left(late[2]), "再生位置を右へドラッグすると移動する効果音が左から鳴る")
	editor.pause()
	await _scrub_playhead(editor, 0.25)
	_check(absf(float(editor.time) - 0.25) < 0.04, "停止中は再生位置を左へドラッグできる")
	_play_frozen(editor)
	await _measure_center_left_right("逆シーク", MIX_OUTPUT[1])
	# 再生中の位置の飛び先は画面の入力では変えられないので、同じ下見の seek で往復して部品の使い回しを見る。
	var original: AudioStreamPlayer = canvas._playing.get("sweep")
	editor.seek(2.0)
	editor.seek(0.25)
	await process_frame
	_check(absf(float(editor.time) - 0.25) < 0.04 and original != null and canvas._playing.get("sweep") == original
		and AudioServer.bus_count == buses + 2, "逆シークでも音声部品と一時バスを使い続ける")
	await _reopen_pan_routes(canvas, buses)
	editor.pause()
	_check(AudioServer.bus_count == buses, "停止で一時バスを返す")
	var exported := _export_pan(map.doc, editor.shot, folder)
	map.queue_free()
	await process_frame
	return _move_pan(exported, folder, media) if not exported.is_empty() else ""


# 台詞を鳴らし続けながら、他の二つの帯を下見ミックスから繰り返し出し入れする。
func _reopen_pan_routes(canvas: Control, buses: int) -> void:
	var voice: AudioStreamPlayer = canvas._playing.get("voice")
	var kept := voice != null
	for i in 24:
		var at := 0.25 + float(i) * 0.01
		canvas.set_preview_tracks({}, {"left": true, "sweep": true}, "")
		canvas.seek(at, true)
		kept = kept and AudioServer.bus_count == buses and canvas._playing.get("voice") == voice
		await process_frame
		canvas.set_preview_tracks({}, {}, "")
		canvas.seek(at, true)
		kept = kept and AudioServer.bus_count == buses + 2 and canvas._playing.get("voice") == voice
		await process_frame
	_check(kept, "台詞のプレーヤーを保ち、定位バス二本を24回出し入れできる")


func _set_base_pan(editor, track: int, amount: float) -> bool:
	editor.select_track(track)
	var channels := editor.find_child("StoryAudioChannel", true, false) as OptionButton
	if channels == null:
		return false
	for i: int in channels.item_count:
		if channels.get_item_text(i) == "左右の位置":
			channels.select(i)
			channels.item_selected.emit(i)
			break
	var field := editor.find_child("StoryAudioPanBase", true, false) as SpinBox
	if field == null or field.min_value != -100.0 or field.max_value != 100.0:
		return false
	field.value = amount
	return editor.shot.tracks[track].get("properties", {}).get("pan") == amount


func _set_pan_key(editor, amount: float) -> bool:
	var add := editor.find_child("StoryAddChannelKey", true, false) as Button
	if add == null or add.disabled:
		return false
	add.pressed.emit()
	var field := editor.find_child("StoryAudioPanKey", true, false) as SpinBox
	if field == null:
		return false
	field.value = amount
	return true


# 再生ボタンを押し、測る間は再生時計を止める。
func _play_frozen(editor) -> void:
	editor._play.pressed.emit()
	editor.set_process(false)


# Godot のイベントをタイムラインへ送って、実際のつかみと逆向きのシークを使う。
func _scrub_playhead(editor, at: float) -> void:
	var timeline: Control = editor._timeline
	var xform := timeline.get_global_transform_with_canvas()
	var first := xform * Vector2(timeline.pixel(editor.time + 0.001), 10)
	var last := xform * Vector2(timeline.pixel(at + 0.001), 10)
	_mouse_pan(first, true)
	var event := InputEventMouseMotion.new()
	event.position = last
	event.global_position = last
	event.relative = last - first
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)
	_mouse_pan(last, false)
	await process_frame


func _mouse_pan(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = pos
	event.global_position = pos
	root.push_input(event, true)


func _export_pan(doc: RefCounted, shot: Dictionary, folder: String) -> String:
	var map_path := folder.path_join("元の地図.json")
	var raw := MapModel.blank_dict(24, 18)
	raw.gimmicks = ["pan"]
	raw.gimmick_scripts = {"pan": {"format": "vahren-gimmick", "version": 1, "name": "左右に響く鐘",
		"start": {"type": "time", "t": 0.0}, "tracks": [{"type": "cutscene", "at": 0.0, "shot": shot}]}}
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "同じ演出を通常戦闘の地図へ保存"):
		return ""
	file.store_string(MapModel.dict_to_text(raw))
	file.close()
	doc.data.bases[1].maps = {"default": map_path}
	var draft := folder.path_join("draft.json")
	var packed := folder.path_join("export")
	var reopened := Editor.Document.new()
	var saved: bool = doc.save(draft) == OK and reopened.open(draft) == OK and reopened.export_portable(packed) == OK
	return packed if _check(saved, "下書きの保存・再読込と素材を含む作品出力 " + str(reopened.problem)) else ""


func _move_pan(packed: String, folder: String, media: String) -> String:
	var moved := folder.path_join("移した作品")
	var export_error := DirAccess.rename_absolute(packed, moved)
	var media_error := DirAccess.rename_absolute(media, folder.path_join("元の音を隔離"))
	var map_error := DirAccess.rename_absolute(folder.path_join("元の地図.json"), folder.path_join("元の地図を隔離.json"))
	var separated := export_error == OK and media_error == OK and map_error == OK
	return moved.path_join(SCENARIO) if _check(separated,
		"持ち運び先を変え、元の地図とWAVを隔離 %d/%d/%d" % [export_error, media_error, map_error]) else ""


func _fresh_pan_profile(path: String) -> void:
	var profile := OS.get_temp_dir().path_join("pan-recv-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(DirAccess.make_dir_absolute(profile) == OK, "受け取り側に空の保存場所を作る"):
		return
	var previous := OS.get_environment("APPDATA")
	# Linux のユーザーデータは APPDATA ではなく XDG_DATA_HOME の下にできる。
	var had_xdg := OS.has_environment("XDG_DATA_HOME")
	var previous_xdg := OS.get_environment("XDG_DATA_HOME")
	OS.set_environment("APPDATA", profile)
	OS.set_environment("XDG_DATA_HOME", profile)
	OS.set_environment("VAHREN_AUDIO_PAN_PROFILE", profile)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH,
		"--quit-after", "1400", "--", "receive=" + Marshalls.utf8_to_base64(path)])
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	if OS.is_stdout_verbose():
		args.insert(0, "--verbose")
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous)
	if had_xdg:
		OS.set_environment("XDG_DATA_HOME", previous_xdg)
	else:
		OS.unset_environment("XDG_DATA_HOME")
	OS.unset_environment("VAHREN_AUDIO_PAN_PROFILE")
	for line: String in "".join(output).split("\n"):
		if code != 0 or line.contains("pan_levels") or line.contains("pan_receiver") or line.contains("leak"):
			print(line)
	var report := "".join(output)
	_check(code == 0 and report.contains("pan_receiver=pass") and not report.contains("SCRIPT ERROR:"),
		"別のユーザーデータで通常戦略と戦闘を実測")
	_remove(profile)


func _receive(path: String) -> void:
	var profile := OS.get_environment("VAHREN_AUDIO_PAN_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/"),
		"受け取り側は空のユーザーデータを使う")
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "素材付きの作品を受け取り側で開く " + doc.problem):
		return
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	var assets := path.get_base_dir().path_join("assets") + "/"
	if not _check(shot.tracks.size() == 3 and shot.tracks[1].properties.pan == -100.0
			and not shot.tracks[2].get("keys", {}).get("pan", []).is_empty() and shot.tracks[2].keys.pan[0][2] == "in"
			and String(shot.tracks[2].source).begins_with(assets), "左右の値と曲線が残り、移したWAVを参照"):
		return
	await _strategy_pan(path)
	await _battle_pan(doc.data.bases[1].maps.default)


func _strategy_pan(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	if not _check(_press(game.dialog, "戦略地図を作る"), "通常タイトルから作品の入口を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	var picker: FileDialog
	for choice: FileDialog in editor.find_children("*", "FileDialog", true, false):
		if choice.visible:
			picker = choice
	if not _check(picker != null, "受け取った作品を選ぶファイル画面を開く"):
		return
	picker.hide()
	picker.file_selected.emit(path)
	await process_frame
	if not _check(_press(editor, "試遊"), "通常戦略の試遊を開始"):
		return
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("渡し場の評議会　（"):
			button.pressed.emit()
			break
	var cinema = game._story_view
	if not _check(cinema != null and cinema._shot_active, "勢力を選ぶと通常の戦略開始演出が鳴る"):
		return
	var deadline := Time.get_ticks_msec() + 4000
	while cinema._clock < 0.25 and cinema._shot_active and Time.get_ticks_msec() < deadline:
		await process_frame
	await _measure_center_left_right("通常戦略", MIX_OUTPUT[2])


func _battle_pan(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711, "weather": "clear",
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, 0.25)
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null and canvas.visible and not canvas._playing.is_empty(), "通常戦闘の時刻で地図内の演出が鳴る"):
		await _measure_center_left_right("通常戦闘", MIX_OUTPUT[3])
	var before := AudioServer.bus_count
	battle.queue_free()
	await process_frame
	_check(AudioServer.bus_count == before - 2, "通常戦闘を再生中に閉じると定位バスが二本ともなくなる")
	bridge.battle_request = {}


# 環境の音量には触れず、出力バスから100msのステレオPCMを取り各音の振幅を読む。
func _channel_levels() -> Array[Vector2]:
	await create_timer(0.08).timeout
	_capture.clear_buffer()
	var sample_rate := AudioServer.get_mix_rate()
	var count := roundi(sample_rate * 0.1)
	var deadline := Time.get_ticks_msec() + 2000
	while _capture.get_frames_available() < count and Time.get_ticks_msec() < deadline:
		await process_frame
	var levels: Array[Vector2] = []
	if _capture.get_frames_available() < count:
		_check(false, "実際の音声ミックスからPCMを取得する")
		levels.assign([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		return levels
	var pcm := _capture.get_buffer(count)
	for frequency: float in TONES:
		var imaginary := Vector2.ZERO
		var real := Vector2.ZERO
		var angle := TAU * frequency / sample_rate
		for i: int in pcm.size():
			real += pcm[i] * cos(angle * i)
			imaginary += pcm[i] * sin(angle * i)
		levels.append(Vector2(Vector2(real.x, imaginary.x).length(),
			Vector2(real.y, imaginary.y).length()) * (2.0 / float(count)))
	return levels


func _measure_center_left_right(scope: String, context: String) -> void:
	var levels := await _channel_levels()
	var voice: Vector2 = levels[0]
	var left: Vector2 = levels[1]
	var right: Vector2 = levels[2]
	print("pan_levels %s %s: voice %.5f/%.5f  left %.5f/%.5f  right %.5f/%.5f" %
		[AudioServer.get_driver_name(), context, voice.x, voice.y, left.x, left.y, right.x, right.y])
	_check(voice.x > 0.006 and voice.y > 0.006 and absf(voice.x - voice.y) < 0.002,
		scope + " 中央の台詞は左右で同じ振幅")
	_check(_left(left), scope + " 左の効果音は左チャンネルで鳴る")
	_check(right.y > 0.015 and right.y > right.x * 6.0, scope + " 右の効果音は右チャンネルで鳴る")


func _left(level: Vector2) -> bool:
	return level.x > 0.015 and level.x > level.y * 6.0
