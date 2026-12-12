# 再修復した配布作品をゲームに同梱し、移設先を通常ランチャーから登録する。
# 登録したタイトルから出撃し、戦場で鳴る二つのWAVの内容と参照先を確かめる。
extends "res://tests/editor_issue_1426_battle_cutscene_audio_repair.gd"

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const LAUNCHER_SCENE := "res://scenes/game_launcher.tscn"
const TITLE := "再修復した戦場音声"
const SCENARIO_ID := "repaired_siege"
const PROFILE_PREFIX := "vahren-registered-audio-"
const PROFILE_ARG := "registered-audio-profile="


# 実際の登録処理を、専用のユーザーデータを持つ子プロセスだけで実行する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_isolated()
		return
	var profile := ""
	if args.size() == 1 and args[0].begins_with(PROFILE_ARG):
		profile = Marshalls.base64_to_utf8(args[0].trim_prefix(PROFILE_ARG)).replace("\\", "/").simplify_path()
	var user_data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if DisplayServer.get_name() != "headless" or not profile.is_absolute_path() \
			or not profile.get_file().begins_with(PROFILE_PREFIX) \
			or not user_data.to_lower().begins_with(profile.to_lower() + "/") \
			or DirAccess.dir_exists_absolute(Catalog.Portable.REGISTRY_DIR):
		push_error("戦場音声の試験には未登録の専用プロフィールが必要です。")
		quit(1)
		return
	await super._run()


# Godotが user:// を決める前に、一時フォルダーを子プロセスのデータ先にする。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join(PROFILE_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("戦場音声の試験用プロフィールを作れませんでした。")
		quit(1)
		return
	var previous := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		previous[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var lines := []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--",
		PROFILE_ARG + Marshalls.utf8_to_base64(profile)], lines, true)
	for key: String in previous:
		if String(previous[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	var log := "".join(lines).strip_edges()
	print(log)
	var counts := RegEx.create_from_string("REGISTERED_BATTLE_AUDIO_OK=([1-9][0-9]*)").search(log)
	if status != 0 or counts == null or log.contains("SCRIPT ERROR") or log.contains("\nERROR:"):
		push_error("登録した戦場音声の試験が正常終了しませんでした。")
		quit(1)
		return
	print("%s OK / 0 NG" % counts.get_string(1))
	quit(0)


# 親試験が再修復したシナリオの配布先から、登録できるゲームをさらに書き出す。
func _play_battle_audio(_data: Dictionary, package: String, replacement: String, good_sha: String) -> void:
	var source := package.path_join("シナリオ.json")
	var repaired_sha := FileAccess.get_sha256(replacement)
	var exported := Catalog.Portable.export_game(_folder, {"name": TITLE, "factions": [
		{"id": "blue", "name": "評議会", "kind": "faction"},
	], "scenarios": [
		{"id": SCENARIO_ID, "name": TITLE, "source": source, "factions": {"blue": "blue"}},
	]})
	if not _check(exported.problem.is_empty(), "再修復版のシナリオを通常ゲームとして書き出す"):
		print(exported.problem)
		return
	var original := String(exported.path).get_base_dir()
	var installed := _folder + "-registered"
	if not _check(DirAccess.rename_absolute(original, installed) == OK
			and DirAccess.rename_absolute(_folder, _folder + ".offline") == OK
			and not DirAccess.dir_exists_absolute(_folder) and not FileAccess.file_exists(source)
			and not FileAccess.file_exists(replacement),
			"ゲームを移設し、元作品・旧配布・再修復シナリオ・差し替え元を元の場所から外す"):
		return
	var game_id := await _register_game(installed.path_join("game.json"))
	if game_id.is_empty() or not await _start_sortie(game_id):
		return
	var battle := await _wait_scene(BATTLE_SCENE)
	var bridge := root.get_node("Bridge")
	var request: Dictionary = bridge.battle_request
	var map: String = request.get("stage", {}).get("map", "")
	if not _check(battle != null and request.get("attack", {}).get("to") == "workshop_city"
			and _installed_path(installed, map), "登録先だけで工作都市の戦場を開く"):
		return
	_check_battle_audio(battle, installed, repaired_sha, good_sha)


# 通常ランチャーでファイル選択を完了し、再度開いた一覧から登録済みタイトルを選ぶ。
func _register_game(manifest: String) -> String:
	var definition: Dictionary = Loader.load_json(manifest)
	var game_id: String = definition.get("id", "")
	if not _check(Catalog.Portable.valid_game_id(game_id) and change_scene_to_file(LAUNCHER_SCENE) == OK,
			"移設したゲームを登録するため通常ランチャーを開く"):
		return ""
	var launcher := await _wait_scene(LAUNCHER_SCENE)
	if not _check(launcher != null and Catalog.game(game_id).is_empty()
			and _press_named(launcher, "RegisterExistingGame"), "未登録の状態で通常の登録ボタンを押す"):
		return ""
	var files := launcher.find_children("*", "FileDialog", true, false)
	if not _check(files.size() == 1 and files[0].visible, "game.json の選択窓が開く"):
		return ""
	(files[0] as FileDialog).file_selected.emit(manifest)
	var record := Catalog.Portable.REGISTRY_DIR.path_join(game_id + ".json")
	if not _check(FileAccess.file_exists(record) and Catalog.game(game_id).get("manifest_path") == manifest,
			"ファイル選択から移設先のゲームを登録する"):
		return ""
	if not _check(reload_current_scene() == OK, "登録後に通常ランチャーを開き直す"):
		return ""
	await scene_changed
	var catalog_game := Catalog.game(game_id)
	if not _check(catalog_game.get("manifest_path") == manifest and catalog_game.get("problem") == ""
			and _press_named(current_scene, "GameSelect_" + game_id)
			and _press_named(current_scene, "LaunchSelectedGame"), "登録済み一覧で移設先のタイトルを選んで起動する"):
		return ""
	return game_id


# 登録タイトルの勢力選択から、戦略地図で一部隊を選んで通常の戦闘へ入る。
func _start_sortie(game_id: String) -> bool:
	var game := await _wait_scene(STRATEGY_SCENE)
	var bridge := root.get_node("Bridge")
	if not _check(game != null and bridge.game_profile == game_id and not bridge.trial_play
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_blue"),
			"登録ゲームの新規プレイで青勢力を選択する"):
		return false
	if not _check(bridge.game_scenario_id == SCENARIO_ID and game.core != null
			and game.core.scenario.name == TITLE and game.core.player_faction() == "blue"
			and _press_visible(game._story_view, "戦略地図へ") and game.core.story.get("base") == "workshop_city",
			"登録シナリオの攻城章から戦略地図へ進む"):
		return false
	var people: ItemList = game.person_list
	for index: int in people.item_count:
		if people.get_item_metadata(index) == "pilot":
			people.select(index)
			people.multi_selected.emit(index, true)
			break
	if not _check(_press_visible(game, "出撃"), "戦略地図の部隊一覧から出撃する"):
		return false
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	return _check(_press_visible(game.dialog, "戦う（戦闘画面へ）"), "攻城戦の出撃確認で戦うボタンを押す")


# 戦闘の進行で作られたプレーヤーから、再生状態・WAVのPCM・登録先のハッシュを取る。
func _check_battle_audio(battle: Node, installed: String, repaired_sha: String, good_sha: String) -> void:
	battle.set_process(false)
	var canvas: Control
	for step in 15:
		battle._process(battle.sim.dt)
		canvas = battle.gimmick_view._cutscene
		if canvas != null and canvas._playing.has("alarm") and canvas._playing.has("other_audio"):
			break
	if not _check(canvas != null and canvas._playing.has("alarm") and canvas._playing.has("other_audio"),
			"通常戦闘の戦場演出が二つの音声プレーヤーを作る"):
		return
	var repaired := _check_stream(canvas, installed, "alarm", REPAIRED_RATE, REPAIRED_PCM, repaired_sha)
	var unaffected := _check_stream(canvas, installed, "other_audio", 8000, 0, good_sha)
	if repaired and unaffected and _ng == 0:
		print("REGISTERED_BATTLE_AUDIO_OK=%d" % _ok)


# 帯ごとに、実際のプレーヤーの標本値と登録先WAVのハッシュを確かめる。
func _check_stream(canvas: Control, installed: String, id: String, rate: int, sample: int, expected_sha: String) -> bool:
	var player: AudioStreamPlayer = canvas._playing[id]
	var wav := player.stream as AudioStreamWAV
	var source := ""
	for track: Dictionary in canvas.shot.tracks:
		if track.id == id:
			source = String(track.source)
			break
	var digest := FileAccess.get_sha256(source) if _installed_path(installed, source) else ""
	var valid := _check(player.playing and wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS
			and wav.mix_rate == rate and wav.data.size() >= 2 and wav.data.decode_s16(0) == sample
			and not digest.is_empty() and digest == expected_sha,
			"%s の再生状態・PCM・周波数・登録先のWAVのハッシュが一致する" % id)
	if valid:
		print("REGISTERED_AUDIO ", id, " ", source, " ", digest, " ", rate, "Hz PCM=", sample)
	return valid


# 相対参照や親フォルダーを含む参照を整理してから、移設先に収まるか判定する。
func _installed_path(installed: String, path: String) -> bool:
	return path.simplify_path().begins_with(installed + "/") and FileAccess.file_exists(path)


# 通常画面のボタンをノード名で選び、接続済みの操作を送る。
func _press_named(panel: Node, button_name: String) -> bool:
	var button := panel.find_child(button_name, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true
