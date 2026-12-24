# 親子をまたぐ台詞・音楽の音量を、制作・持ち運び・戦略・戦闘で確かめる。
extends "res://tests/editor_cutscene_track_audition.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Compose := preload("res://scripts/strategy/cutscene_composition.gd")
const BattleCutscenes := preload("res://scripts/battle_cutscene.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-audio-mix-%d" % Time.get_ticks_usec())
	var assets := folder.path_join("原本")
	DirAccess.make_dir_recursive_absolute(assets)
	if _wave(assets.path_join("long.wav"), 5.0, 140.0) and _wave(assets.path_join("short.wav"), 0.5, 230.0):
		var received := await _author_mix(_fixture(assets), folder, assets)
		if not received.is_empty():
			await _play_mix(received, folder)
	else:
		_check(false, "長い音と先に終わる音を用意する")
	if not _release_ids.is_empty():
		await _check_audio_release()
	_remove(folder)
	print("演出の音量と台詞の下見　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _wave(path: String, duration: float, pitch: float) -> bool:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 8000
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var count := roundi(duration * wave.mix_rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i: int in count:
		bytes.encode_s16(i * 2, roundi(sin(TAU * float(i) * pitch / float(wave.mix_rate)) * 1000))
	wave.data = bytes
	return wave.save_to_wav(path) == OK


# 初めは区分の無い旧形式で、子と親の両方に声と音楽を置ける場面。
func _fixture(assets: String) -> Dictionary:
	var source: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var long := assets.path_join("long.wav")
	var short := assets.path_join("short.wav")
	var child := {"duration": 5.0, "tracks": [_voice_track("child_music", long, 0.0, 5.0, 0.6),
		_voice_track("child_voice", long, 2.0, 3.0, 0.75)]}
	var parent := {"duration": 5.0, "tracks": [
		_voice_track("music", long, 0.0, 5.0, 0.8),
		_voice_track("voice", long, 1.0, 2.0, 0.5),
		_voice_track("noise", long, 0.0, 5.0, 0.6),
		_voice_track("legacy", long, 0.0, 5.0, 0.3),
		_voice_track("silent", long, 3.0, 3.5, 0.0),
		_voice_track("short", short, 3.5, 4.75, 1.0),
		{"id": "inside", "kind": "composition", "start": 0.0, "end": 5.0, "shot_ref": {"event": "mix", "node": "child"}}]}
	source.events = [{"id": "mix", "name": "音の試験", "start": "start", "nodes": [
		{"id": "start", "kind": "shot", "title": "親の演出", "next": "done", "shot": parent},
		{"id": "child", "kind": "shot", "title": "子の演出", "next": "done", "shot": child},
		{"id": "done", "kind": "end"}]}]
	source.intro_events = {"blue": "mix"}
	return source


func _voice_track(id: String, path: String, start: float, end: float, gain: float) -> Dictionary:
	return {"id": id, "kind": "audio", "start": start, "end": end, "source": path, "properties": {"volume": gain}}


func _author_mix(source: Dictionary, folder: String, assets: String) -> String:
	var map := Editor.new()
	map.initial_data = source
	root.add_child(map)
	var events = map._open_events("mix", "start")
	var editor = events._shot
	await process_frame
	_click(editor._play)
	editor.set_process(false)
	editor.seek(1.5)
	var canvas = editor._canvas
	_remember_audio(canvas)
	_check(_gain(canvas, "music", 0.8) and _gain(canvas, ["inside", "child_music"], 0.6)
		and _gain(canvas, "noise", 0.6) and _gain(canvas, "voice", 0.5), "旧形式は声と他の音が重なっても元の音量")
	var invalid: Dictionary = editor.shot.duplicate(true)
	invalid.audio_mix = {"music": 101.0}
	_check(Cuts.validate(invalid).contains("0〜100%"), "範囲外の音量を作品の検査で拒む")
	invalid.erase("audio_mix")
	invalid.tracks[0].audio_group = "unexpected"
	_check(Cuts.validate(invalid).contains("音の区分"), "対応していない音の区分を作品の検査で拒む")
	editor.pause()
	if not _check(editor.find_child("StoryAudioMix", true, false) is Button,
			"演出の音量を設定する欄が画面にある"):
		map.queue_free()
		await process_frame
		return ""
	if not _check(_assign_root(editor), "親の音を画面から音楽・台詞・効果音に分類"):
		map.queue_free()
		await process_frame
		return ""
	events.select_node(1)
	if not _check(_choose_group(editor, 0, "music") and _choose_group(editor, 1, "voice"),
			"子の音も画面で分類する"):
		map.queue_free()
		await process_frame
		return ""
	events.select_node(0)
	await process_frame
	var mix := editor.find_child("StoryAudioMix", true, false) as Button
	# 補助バーは初期状態で非表示。再配置を待ち、設定欄の末尾へスクロールする。
	editor._show_aux_bars(true)
	await process_frame
	await process_frame
	var scroll: ScrollContainer = editor._inspector.contents
	scroll.ensure_control_visible(mix)
	await process_frame
	if not _check(scroll.get_global_rect().has_point(mix.get_global_rect().get_center()), "全体音量ボタンが設定欄内にある"):
		map.queue_free()
		await process_frame
		return ""
	_click(mix)
	await process_frame
	for pair: Array in [["voice", 80.0], ["music", 50.0], ["sfx", 40.0], ["duck_music", 25.0]]:
		var field := editor.find_child("StoryAudioMix_" + pair[0], true, false) as SpinBox
		if not _check(field != null, "演出全体の音量を入力する"):
			map.queue_free()
			await process_frame
			return ""
		field.value = pair[1]
	_check(editor.can_undo_edit() and editor.undo_edit() and not editor.shot.audio_mix.has("duck_music")
		and editor.redo_edit() and editor.shot.audio_mix.duck_music == 25.0, "台詞の間の音量を履歴で往復できる")
	_click(editor._play)
	editor.set_process(false)
	_check_frame(editor, 1.5, 0.1, 0.075, "親の台詞中は親と子の音楽を下げる")
	var parent_music: AudioStreamPlayer = canvas._playing.get("music")
	_check(_gain(canvas, "voice", 0.4) and _gain(canvas, "noise", 0.24) and _gain(canvas, "legacy", 0.3),
		"台詞・効果音は各音量を使い、未分類の帯は元の音量")
	_check_frame(editor, 2.0, 0.1, 0.075, "親の台詞が終わったコマから子の台詞で音楽を下げる")
	_check(_gain(canvas, ["inside", "child_voice"], 0.6) and not canvas._playing.has("voice"), "子の台詞の音量にも親の設定を使う")
	_check_frame(editor, 3.2, 0.4, 0.3, "声の帯が音量ゼロなら音楽を下げない")
	_check_frame(editor, 3.7, 0.1, 0.075, "読み込んだ短い台詞が鳴っている間だけ下げる")
	_check_frame(editor, 4.25, 0.4, 0.3, "帯が残っていても台詞の音声が尽きたら戻る")
	_check_frame(editor, 0.4, 0.4, 0.3, "台詞の前に巻き戻すと元の音量に戻る")
	_check(canvas._playing.get("music") == parent_music, "音量の往復で音楽の再生部品を作り直さない")
	await _check_audition(editor)
	var voice_gain := editor.find_child("StoryAudioMix_voice", true, false) as SpinBox
	if _check(voice_gain != null, "台詞の音量欄を開いたまま調整できる"):
		voice_gain.value = 0.0
		_check_frame(editor, 1.5, 0.4, 0.3, "演出全体の台詞を0%にしたときも音楽は下がらない")
		voice_gain.value = 80.0
		_check_frame(editor, 1.5, 0.1, 0.075, "台詞の音量を戻すと同じ時刻で台詞中の音量に戻る")
	await process_frame
	var capture := OS.get_environment("VAHREN_CUTSCENE_MIX_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "設定したミキサーを画面に記録する")
	_remember_audio(canvas)
	editor.pause()
	var packed := folder.path_join("持ち運ぶ作品")
	var sent: bool = map.doc.export_portable(packed) == OK
	_check(sent, "分類と音量を素材付き戦略作品として保存する")
	map.queue_free()
	await process_frame
	if not sent:
		return ""
	var away := folder.path_join("原本退避")
	_check(DirAccess.rename_absolute(assets, away) == OK, "元の音声を別の場所に移した")
	return packed.path_join(SCENARIO)


func _assign_root(editor) -> bool:
	return (_choose_group(editor, 0, "music") and _choose_group(editor, 1, "voice")
		and _choose_group(editor, 2, "sfx") and _choose_group(editor, 4, "voice") and _choose_group(editor, 5, "voice"))


func _choose_group(editor, track: int, group: String) -> bool:
	editor.select_track(track)
	var picker := editor.find_child("StoryAudioGroup", true, false) as OptionButton
	if picker == null:
		var button: Button
		for candidate: Button in editor._fields.find_children("*", "Button", true, false):
			if candidate.text.contains("素材と時間"):
				button = candidate
				break
		if button == null:
			return false
		button.pressed.emit()
		picker = editor.find_child("StoryAudioGroup", true, false) as OptionButton
	if picker == null:
		return false
	for i: int in picker.item_count:
		if picker.get_item_metadata(i) == group:
			picker.select(i)
			picker.item_selected.emit(i)
			return editor.shot.tracks[track].get("audio_group") == group
	return false


func _check_frame(editor, at: float, music: float, child: float, title: String) -> void:
	editor.seek(at)
	_remember_audio(editor._canvas)
	_check(_gain(editor._canvas, "music", music) and _gain(editor._canvas, ["inside", "child_music"], child), title)


func _check_audition(editor) -> void:
	editor.seek(1.5)
	editor.select_track(1)
	var mute := editor.find_child("StoryPreviewMute", true, false) as Button
	# 「隠す」から「消音」に切り替わった後の位置を使う。
	await process_frame
	await process_frame
	_check(mute.is_visible_in_tree(), "試聴操作を表示")
	_click(mute)
	_check(_gain(editor._canvas, "music", 0.4) and not editor._canvas._playing.has("voice"),
		"台詞を消音すると音楽を下げずに聞ける")
	editor.select_track(0)
	var solo := editor.find_child("StoryPreviewSolo", true, false) as Button
	_click(solo)
	_check(_gain(editor._canvas, "music", 0.4) and editor._canvas._playing.size() == 1,
		"音楽の単独試聴では台詞や子の音による効果が入らない")
	var reset := editor.find_child("StoryPreviewReset", true, false) as Button
	_click(reset)
	_remember_audio(editor._canvas)
	_check(_gain(editor._canvas, "music", 0.1), "下見の一時設定を解除すると台詞の効果が戻る")


func _play_mix(path: String, folder: String) -> void:
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "素材を移した先で保存した作品を開き直す"):
		return
	var event: Dictionary = doc.data.events[0]
	var node: Dictionary = event.nodes[0]
	var resolved := Compose.resolve(node.shot, doc.data, {"event": event.id, "node": node.id})
	if not _check(resolved.problem.is_empty() and node.shot.audio_mix == {"voice": 80.0, "music": 50.0, "sfx": 40.0, "duck_music": 25.0}
			and String(node.shot.tracks[0].source).begins_with(path.get_base_dir().path_join("assets") + "/"),
			"分類と親の音量を読み直し、音は同梱した先を開く"):
		return
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "通常の戦略イベントを始める"):
		player.set_process(false)
		player._canvas.seek(2.5, true)
		_remember_audio(player._canvas)
		_check(_gain(player._canvas, "music", 0.1) and _gain(player._canvas, ["inside", "child_music"], 0.075),
			"通常戦略でも子の台詞中の音量が編集時と同じ")
		player._canvas.seek(4.25, true)
		_check(_gain(player._canvas, "music", 0.4), "通常戦略でも台詞の終わりで復帰する")
		player._canvas.seek(4.25, false)
	player.queue_free()
	await process_frame
	await _battle_mix(BattleCutscenes.copy_shot(resolved.shot, path), folder)


func _battle_mix(shot: Dictionary, folder: String) -> void:
	var model := MapModel.blank_dict(24, 18)
	model.gimmicks = ["mix"]
	model.gimmick_scripts = {"mix": {"name": "音量の実戦", "start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 0.0, "shot": shot}]}}
	var path := folder.path_join("battle.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MapModel.dict_to_text(model))
	file.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	# a8f0c2b7：戦場の演出にはプレイヤーの音量設定も掛かる。保存せずに値を決め、終わったら戻す。
	var saved_settings: Dictionary = bridge.settings.duplicate()
	bridge.settings["bgm_volume"] = 70
	bridge.settings["se_volume"] = 80
	bridge.settings["voice_volume"] = 80
	var battle: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(battle)
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, 2.5)
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null, "通常戦闘で持ち運んだ演出を始める"):
		_remember_audio(canvas)
		_check(_gain(canvas, "music", 0.1 * 0.7) and _gain(canvas, ["inside", "child_music"], 0.075 * 0.7)
			and _gain(canvas, "noise", 0.24 * 0.8) and _gain(canvas, ["inside", "child_voice"], 0.6 * 0.8),
			"通常戦闘でも親子間で台詞中の音量が一致し、BGM・SE・声の設定が掛かる")
		_tick_to(battle, 4.25)
		battle._process(0.0)
		_check(_gain(canvas, "music", 0.4 * 0.7), "通常戦闘でも台詞終了後に音楽の音量を戻す")
		# 設定が100なら、演出で決めた音量そのままになる。
		for key: String in ["bgm_volume", "se_volume", "voice_volume"]:
			bridge.settings[key] = 100
		canvas.seek(2.5, true)
		_remember_audio(canvas)
		_check(_gain(canvas, "music", 0.1) and _gain(canvas, ["inside", "child_music"], 0.075),
			"音量設定100の通常戦闘でも親子間で台詞中の音量が一致する")
		canvas.seek(4.25, true)
		_check(_gain(canvas, "music", 0.4), "音量設定100の通常戦闘でも台詞終了後に音楽の音量を戻す")
		canvas.seek(4.25, false)
	bridge.settings = saved_settings
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


func _gain(canvas: Control, id: Variant, level: float) -> bool:
	var player: AudioStreamPlayer = canvas._playing.get(id)
	return player != null and player.bus == "Master" and is_equal_approx(db_to_linear(player.volume_db), level)
