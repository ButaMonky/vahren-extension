extends "res://tests/check_issue_1169_blank_event_voiced_wait.gd"

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_folder = OS.get_environment("VAHREN_SAMPLE_UNPACKED").replace("\\", "/")
	var expected_profile := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().to_lower() + "/"
	var actual_profile := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	if _check(not _folder.is_empty() and actual_profile.begins_with(expected_profile)
			and not DirAccess.dir_exists_absolute("user://registered_games")
			and not DirAccess.dir_exists_absolute("user://game_saves"), "空の受取側プロフィールを使う"):
		if await _verify_edit():
			await _verify_play()
	_bridge.core = null
	print("ZIP_ACCEPTANCE=%d,%d" % [_passed, _failed])
	quit(int(_failed != 0))

func _verify_edit() -> bool:
	var author := await _title()
	if not _check(_press(author.dialog, "戦略地図を作る"), "作者の通常入口"):
		return false
	var editor := author.get_child(-1)
	if not _check(_press(editor, "開く…"), "作者の開く操作"):
		return false
	var dialog := _last_file(editor)
	if not _check(dialog != null, "作品選択画面"):
		return false
	dialog.file_selected.emit(_folder.path_join("編集用/シナリオ.json"))
	await process_frame
	if not _check(editor.doc.data.name == TITLE and _press(editor, "イベントを作る"), "同梱作品を作者画面で再読込"):
		return false
	var events := editor.get_child(-1)
	var voice_hash := FileAccess.get_sha256(_folder.path_join("編集用/assets/0002.wav"))
	for side in FACTIONS.size():
		if not _check(_pick_text(events._events, "%sの道" % FACTIONS[side]), "同梱された勢力の台本"):
			return false
		_selected_row(events._nodes, "演出", "街道の演出")
		events._shot.select_track(0)
		var body := events._shot.find_child("TextBody", true, false) as TextEdit
		var voice := events._shot.find_child("TextVoice", true, false) as LineEdit
		if not _check(body != null and body.editable and body.text == _expected_shot_text()
			and voice != null and voice.editable and not voice_hash.is_empty()
			and voice.text.begins_with(_folder.path_join("編集用/assets/"))
			and FileAccess.get_sha256(voice.text) == voice_hash, "両勢力の台詞と同梱音声を編集できる"):
			return false
	return true

func _verify_play() -> void:
	var manifest := _folder.path_join("登録用/game.json")
	var definition: Dictionary = Loader.load_json(manifest)
	_registered = definition.get("id", "")
	_voice_path = _folder.path_join("登録用/scenario_1/assets/0002.wav")
	_voice_sha = FileAccess.get_sha256(_voice_path)
	if not _check(not _registered.is_empty() and not _voice_sha.is_empty(), "同梱マニフェストと音声"):
		return
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	if not _check(_named(current_scene, "RegisterExistingGame"), "通常のゲーム選択で登録"):
		return
	var dialog := _last_file(current_scene)
	if not _check(dialog != null, "通常の登録先を選ぶ窓"):
		return
	dialog.file_selected.emit(manifest)
	if not _check(Catalog.game(_registered).get("manifest_path") == manifest, "展開したgame.jsonを登録"):
		return
	for entry in definition.factions:
		var game := await _registered_title()
		if not _check(game != null and _named(game, "GameMenuNew") and _named(game, "GameFaction_" + entry.id)
			and game.core != null and game.core.player_faction() == entry.id, "通常タイトルで選んだ勢力を開始する"):
			return
		if not _reach_voiced_wait(game._story_view):
			return
		var scene_id: String = game._story_view.flow.current_id
		var event_id: String = game._story_view._document.id
		var stopped_at: float = game._story_view._clock
		game = await _f5_resume()
		if not _check(game != null and game._story_view.flow.current_id == scene_id
				and game.core != null and game.core.player_faction() == entry.id
			and game._story_view._document.id == event_id
			and is_equal_approx(game._story_view._clock, stopped_at)
			and _waiting_on_line(game._story_view), "選んだ勢力の同じ台詞へF5で復帰"):
			return
		if not _release_to_choice(game._story_view):
			return
		print("PUBLIC_SAMPLE_FACTION=", entry.id, " EVENT=", event_id)
