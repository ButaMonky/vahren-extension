extends "res://tests/editor_scenario_asset_repair.gd"

const DialogueMap := preload("res://scripts/strategy/strategy_map_editor.gd")
const DialogueWork := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://voiced-dialogue-%d" % Time.get_ticks_usec())
	var authored := _folder.path_join("authors")
	DirAccess.make_dir_recursive_absolute(authored)
	var first := authored.path_join("first.wav")
	var second := authored.path_join("second.wav")
	if _check(_make_wav(first, 8000) and _make_wav(second, 12000), "区別する試験用の音声を二つ作る"):
		await _edit_and_move(first, second)
	if _owns_quick_save and FileAccess.file_exists(_bridge.save_path(0)):
		DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	await create_timer(0.25).timeout
	_remove_tree(_folder)
	print("戦略会話の台詞の音声　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _make_wav(path: String, rate: int) -> bool:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	var bytes := PackedByteArray()
	bytes.resize(rate * 6)
	for i in range(rate * 3):
		bytes.encode_s16(2 * i, roundi(1200.0 * sin(TAU * 330.0 * i / rate)))
	sample.data = bytes
	return sample.save_to_wav(path) == OK


func _edit_and_move(first: String, second: String) -> void:
	var editor := DialogueMap.new()
	editor.initial_data = Loader.load_json(DialogueWork)
	root.add_child(editor)
	await process_frame
	editor.doc.data.intro_events = {"ferrymen": "voice_trial"}
	editor.doc.data.events = [{"id": "voice_trial", "name": "声の知らせ", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "speaker": "門番", "text": "門を開けます。", "next": "end"},
		{"id": "end", "kind": "end", "text": "二つの知らせを受け取った。"}]}]
	editor.doc.data.events.append({"id": "library_audio", "name": "ライブラリの音", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "lines": [{"speaker": "", "text": "雷の音。",
			"voice": "res://assets/sounds/thunder.wav"}], "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]})
	if not await _author_voice(editor, first, second):
		editor.queue_free()
		return
	var from := _folder.path_join("exported")
	var moved := _folder.path_join("received")
	if not _check(editor.doc.export_portable(from) == OK and DirAccess.rename_absolute(from, moved) == OK,
			"作品と二つの音声を一緒に移動"):
		editor.queue_free()
		return
	var path := moved.path_join("シナリオ.json")
	var doc := RepairDocument.new()
	if not _check(doc.open(path) == OK, "移動した作品を通常の読み込みで開く"):
		editor.queue_free()
		return
	var bundled: String = doc.data.events[1].nodes[0].lines[0].voice
	_check(bundled.begins_with(moved) and FileAccess.file_exists(bundled), "ライブラリから選んだ音声も作品内へ同梱")
	var lines: Array = doc.data.events[0].nodes[0].lines
	if not _check(String(lines[0].voice).begins_with(moved) and String(lines[1].voice).begins_with(moved)
			and lines[0].voice != lines[1].voice, "台詞ごとの音声が別々に移動先へ解決される"):
		editor.queue_free()
		return
	var restore := _folder.path_join("saved-second.wav")
	if not _check(DirAccess.rename_absolute(lines[1].voice, restore) == OK
			and DirAccess.rename_absolute(first.get_base_dir(), _folder.path_join("offline")) == OK,
			"二行目だけ欠け、元の音声は参照できない状態にする"):
		editor.queue_free()
		return
	if await _open_project(editor, path) and await _repair_voice(editor, restore):
		var repaired := _folder.path_join("repaired")
		var verified := RepairDocument.new()
		if _check(editor.doc.export_portable(repaired) == OK and verified.open(repaired.path_join("シナリオ.json")) == OK,
				"修復した音声を別の作品に書き出し再読込"):
			editor.queue_free()
			await process_frame
			await _play_voice(verified.data)
			return
	editor.queue_free()


func _author_voice(editor: Control, first: String, second: String) -> bool:
	if not _check(_press(editor, "イベントを作る"), "会話の編集画面を開く"):
		return false
	await process_frame
	var events := editor.get_child(editor.get_child_count() - 1) as Control
	if not await _choose_wav(events, first):
		return false
	var preview: AudioStreamPlayer
	if _check(_press(events, "試聴"), "一行目の音声を試聴"):
		preview = events.find_child("ScenarioDialogueVoicePreview", true, false) as AudioStreamPlayer
		_check(_rate(preview) == 8000 and preview.playing, "試聴で一行目の音声を再生")
	if not _check(_press(events, "台詞を足す") and preview != null and preview.stream == null,
			"別の行に移ると試聴を停止"):
		return false
	var words := events.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	words.text = "次の使いが着きました。"
	words.text_changed.emit()
	if not await _choose_wav(events, second):
		return false
	var capture := OS.get_environment("VAHREN_VOICE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "音声を付けた作者画面を保存")
	if not _check(_press(events, "台詞を足す"), "無音の三行目を追加"):
		return false
	words = events.find_child("ScenarioDialogueLineText", true, false) as TextEdit
	words.text = "返事を待ちます。"
	words.text_changed.emit()
	_press(events, "地図に戻る")
	await process_frame
	return true


func _choose_wav(events: Control, path: String) -> bool:
	if not _check(_press(events, "音声を選ぶ…"), "台詞の音声選択を開く"):
		return false
	var file := _last_file(events)
	if not _check(file != null, "音声のファイル選択窓を表示"):
		return false
	file.file_selected.emit(path)
	await process_frame
	var label := events.find_child("ScenarioDialogueVoiceFile", true, false) as Label
	return _check(label != null and label.text == path.get_file(), "選んだ音声名を表示")


func _repair_voice(editor: Control, path: String) -> bool:
	var list := await _repair_list(editor)
	if not _check(list != null, "移動先で欠落の修復を案内"):
		return false
	for i in list.item_count:
		var item: Dictionary = list.get_item_metadata(i)
		if item.get("node") != "talk" or item.get("field") != "voice" or item.get("dialogue_line") != 1:
			continue
		list.select(i)
		list.item_selected.emit(i)
		_press(_window(editor, "欠落素材を修復"), "問題の場所へ")
		await process_frame
		var picker := editor.find_child("ScenarioDialogueRows", true, false) as OptionButton
		var dialog := _window(editor, "演出素材の修復")
		if not _check(picker != null and picker.selected == 1 and dialog != null
				and _press(dialog, "素材を選び直す…"), "欠落一覧から二行目を選び直す"):
			return false
		var file := _last_file(dialog)
		if not _check(file != null, "修復先の音声を選ぶ"):
			return false
		file.file_selected.emit(path)
		await process_frame
		picker = editor.find_child("ScenarioDialogueRows", true, false) as OptionButton
		return _check(editor.doc.asset_issues().is_empty() and picker != null and picker.selected == 1,
			"修復後も対象の台詞を選んだ状態に戻る")
	return _check(false, "欠落一覧が二行目の音声を特定")


func _play_voice(work: Dictionary) -> void:
	if not _check(not FileAccess.file_exists(_bridge.save_path(0)), "空の保存枠で試す"):
		return
	_owns_quick_save = true
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "本編の開始会話から再生"):
		return
	await process_frame
	var view: Node = game._story_view
	var player := _voice_player(view)
	if not _check(_rate(player) == 8000 and player.playing, "一行目で割り当てた音声を再生"):
		return
	if not _check(_press(view, "次へ") and _rate(player) == 12000 and player.playing,
			"次へで修復した二行目の音声へ切り替える"):
		return
	await create_timer(0.35).timeout
	var old_position := player.get_playback_position()
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "二行目の途中でF5保存"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルから保存枠を開く"):
		return
	await process_frame
	view = game._story_view
	player = _voice_player(view)
	var words := view.find_child("ScenarioDialogueText", true, false) as Label
	_check(_rate(player) == 12000 and player.playing and words.text == "次の使いが着きました。"
		and player.get_playback_position() < old_position, "同じ二行目の音声を先頭から再生")
	_check(_press(view, "次へ") and player.stream == null and not player.playing, "無音の三行目へ送ると音声を停止")
	_check(_press(view, "次へ") and player.stream == null and not player.playing, "会話の後の場面に音声を持ち越さない")


func _voice_player(view: Node) -> AudioStreamPlayer:
	return view.find_child("ScenarioDialogueVoice", true, false) as AudioStreamPlayer if is_instance_valid(view) else null


func _rate(player: AudioStreamPlayer) -> int:
	return player.stream.mix_rate if is_instance_valid(player) and player.stream is AudioStreamWAV else 0
