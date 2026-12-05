# 同じゲームを2つのセーブ環境に登録し、持ち運んだフォルダーで続きから遊ぶ。
extends "res://tests/editor_game_launcher.gd"

const Doc := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const SOURCE := "res://data/strategy/wanderer_snow_trial.json"
const ART := "res://assets/illustrations/river_gate_twilight.png"
const MUSIC := "res://data/games/waterways_title.ogg"
const TRANSFER_GAME := "移設したゲーム"
const TRANSFER_SAVE := "持ち運ぶ戦闘セーブ.json"
const TRANSFER_CHECK := "移設確認.json"
var trial: String
var bridge: Node


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	trial = OS.get_environment("VAHREN_REGISTERED_GAME_TRIAL").replace("\\", "/").simplify_path()
	bridge = root.get_node("Bridge")
	bridge.settings["auto_battle_default"] = false
	if not _check(trial.is_absolute_path() and DirAccess.dir_exists_absolute(trial), "準備した独立試験フォルダーを使う"):
		_finish()
		return
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	if "resume" in OS.get_cmdline_user_args():
		await _resume_game()
	else:
		await _create_and_play()
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	_finish()


func _new_scenario(path: String, title: String, faction_id: String) -> Error:
	var source: Dictionary = Loader.load_json(SOURCE)
	var document := Doc.new()
	document.begin_new()
	for key: String in ["bases", "roads", "factions", "persons"]:
		document.data[key] = source[key]
	document.data.name = title
	for row: Dictionary in document.data.factions:
		if row.id == "blue":
			row.id = faction_id
			row.player = false
	for row: Dictionary in document.data.bases:
		if row.owner == "blue":
			row.owner = faction_id
	for row: Dictionary in document.data.persons:
		if row.id == "p01" or row.faction == "blue":
			row.faction = faction_id
	document.data.person_starts = ["p01"]
	return document.save(path)


func _create_and_play() -> void:
	var first := trial.path_join("作者の作品1.json")
	var second := trial.path_join("作者の作品2.json")
	if not _check(_new_scenario(first, "北の峠", "blue") == OK and _new_scenario(second, "西の砦", "azure") == OK,
			"空の作品に独立した勢力IDと本人の開始設定を作って保存する"): return
	var launcher := current_scene
	if not _check(_press(launcher, "CreateRegisteredGame"), "ゲーム選択の制作ツールから登録画面を開く"): return
	await process_frame
	var editor: Window = launcher.get_node_or_null("GameRegistration")
	if not _check(editor != null and editor.visible, "ゲームの設定を編集できる"): return
	_write_field(editor, "GameRegistrationName", "峠の向こう")
	_write_field(editor, "GameRegistrationDescription", "峠を越える旅人と領主の物語")
	_write_field(editor, "GameRegistrationBackground", ProjectSettings.globalize_path(ART))
	_write_field(editor, "GameRegistrationIcon", ProjectSettings.globalize_path(ART))
	_write_field(editor, "GameRegistrationMusic", ProjectSettings.globalize_path(MUSIC))
	for row in [[first, "blue"], [second, "azure"]]:
		var problem: String = editor.add_scenario(row[0])
		if not _check(problem.is_empty(), "保存済みシナリオを追加する　" + problem): return
		_write_field(editor, "GameRegistrationRole_faction_" + row[1], "voyagers")
		_write_field(editor, "GameRegistrationRoleName_faction_" + row[1], "峠の領主")
		_write_field(editor, "GameRegistrationRole_person_p01", "scout")
		_write_field(editor, "GameRegistrationRoleName_person_p01", "旅人")
	if not _check(editor.submit(trial), "タイトル素材と2作品を同梱して登録"): return
	await process_frame
	var id: String = launcher._selected
	var game := Catalog.game(id)
	if not _check(Catalog.Portable.valid_game_id(id) and game.scenarios.size() == 2
			and FileAccess.file_exists(game.music_path) and FileAccess.file_exists(game.background),
			"登録したゲーム、曲、絵がゲーム選択に載る"): return
	await _capture("VAHREN_REGISTERED_GAME_CAPTURE", "作者のゲームを選んだ写真を保存")
	if not _check(_press(launcher, "LaunchSelectedGame"), "作者のゲームを起動する"): return
	await scene_changed
	var board := current_scene
	if not _check(_press(board, "GameMenuNew") and _button(board, "GameFaction_voyagers") != null
			and _press(board, "GameFaction_scout"), "ゲームのタイトルで勢力と人材を選び分ける"): return
	if not _check(_button(board, "GameScenario_scenario_1") != null and _press(board, "GameScenario_scenario_2"),
			"旅人に対応する二つの作品を並べ、西の砦を開始する"): return
	if not _check(bridge.core.player_person_id == "p01" and bridge.core.player_faction() == "azure"
			and bridge.core.scenario.name == "西の砦", "シナリオ固有の勢力IDの人材本人で始まる"): return
	if not _check(_press_text(board, "出撃"), "自分の部隊を出撃させる"): return
	board.on_map_click(board.base_pos("b15"), MOUSE_BUTTON_LEFT)
	if not _check(_press_text(board.dialog, "戦う（戦闘画面へ）"), "通常の出撃確認から戦う"): return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	for _step in 8:
		battle._process(battle.sim.dt)
	_key(KEY_F5)
	if not _check("戦闘中" in bridge.save_info(0), "作者ゲーム専用の通常枠に戦闘を途中保存できる"): return
	var original: String = String(game.manifest_path).get_base_dir()
	var moved := trial.path_join(TRANSFER_GAME)
	if not _check(original.get_base_dir().simplify_path() == trial.simplify_path()
			and not DirAccess.dir_exists_absolute(moved), "試験用フォルダーの内側だけで作品を移す"): return
	var saved: String = ProjectSettings.globalize_path(bridge.save_path(0))
	var exported_save := trial.path_join(TRANSFER_SAVE)
	if not _check(DirAccess.copy_absolute(saved, exported_save) == OK
			and DirAccess.rename_absolute(original, moved) == OK, "ゲームと戦闘セーブを別の場所へ移す"): return
	var state := {"id": id, "tick": battle.sim.tick}
	_check(Doc._write_document(trial.path_join(TRANSFER_CHECK), state) == OK, "受け取り側に移動先を受け渡す")


func _resume_game() -> void:
	var state: Variant = Loader.load_json(trial.path_join(TRANSFER_CHECK))
	if not _check(state is Dictionary and Catalog.game(state.id).is_empty(), "登録情報のない別環境から開始"): return
	var manifest := trial.path_join(TRANSFER_GAME).path_join("game.json")
	var save_path := trial.path_join(TRANSFER_SAVE)
	var carried: Variant = Loader.load_json(save_path)
	if not _check(carried is Dictionary and carried.get("game_profile") == state.id
			and carried.get("active_battle", {}) is Dictionary
			and not String(carried.get("active_battle", {}).get("id", "")).is_empty()
			and carried.get("portable_work", {}) is Dictionary
			and not String(carried.get("portable_work", {}).get("path", "")).is_empty()
			and not FileAccess.file_exists(String(carried.portable_work.path)),
			"移したセーブは作者側の作品パスを保持し、受け取り側からその原本は開けない"): return
	var launcher := current_scene
	if not _check(_press(launcher, "RegisterExistingGame"), "別環境のゲーム選択から登録を開く"): return
	var dialogs := launcher.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1, "game.json を選ぶ画面を開く"): return
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	var game := Catalog.game(state.id)
	if not _check(launcher._selected == state.id and game.manifest_path == manifest
			and String(game.music_path).begins_with(String(manifest).get_base_dir()),
			"登録した後の画像・曲・ゲームIDが移動先を参照する"): return
	if not _check(_press(launcher, "LaunchSelectedGame"), "移設したゲームのタイトルを開く"): return
	await scene_changed
	var board := current_scene
	var path: String = ProjectSettings.globalize_path(bridge.save_path(0))
	if not _check(DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK
			and DirAccess.copy_absolute(save_path, path) == OK, "持ち運んだセーブを同じゲームの保存枠に置く"): return
	if not _check(_press(board, "GameMenuContinue") and _press_text(board.dialog, "すばやく 0", true),
			"専用タイトルの続きから戦闘を再開"): return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	if not _check(bridge.battle_save_id == carried.active_battle.id
			and battle.sim.tick >= int(state.tick) and bridge.core.player_person_id == "p01"
			and bridge.core.player_faction() == "azure" and bridge.game_scenario_id == "scenario_2"
			and String(bridge.core.portable_work.path).begins_with(String(manifest).get_base_dir()),
			"戦闘の刻みと本人の所属・シナリオ・移設した素材を復元"): return
	battle.paused = false
	for _step in 180:
		if battle.sim.winner != -1: break
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner != -1, "移設先で通常戦闘の決着まで進む"): return
	_key(KEY_ENTER)
	await scene_changed
	_check(bridge.game_profile == state.id and not "戦闘中" in bridge.save_info(0),
		"移設先の同じゲーム枠に戦果を保存する")
	board = current_scene
	board._system_item("title")
	var scenario: String = game.scenarios[1].source
	var held := scenario + ".trial-missing"
	if not _check(DirAccess.rename_absolute(scenario, held) == OK, "移設先の試験用シナリオを一時的に外す"): return
	var opened := _press(board, "GameMenuContinue") and _press_text(board.dialog, "すばやく 0", true)
	var warning := board.find_child("LoadSlotProblem", true, false) as Label
	_check(opened and warning != null and warning.is_visible_in_tree() and "登録し直して" in warning.text,
		"タイトルのロードから欠落に気づき、登録し直す場所が分かる")
	_check(DirAccess.rename_absolute(held, scenario) == OK, "試験用シナリオを元の場所へ戻す")


func _write_field(editor: Node, control: String, value: String) -> void:
	var input := editor.find_child(control, true, false)
	if _check(input is LineEdit or input is TextEdit, "登録画面に「%s」の入力欄がある" % control):
		input.text = value


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)


func _capture(variable: String, text: String) -> void:
	var path := OS.get_environment(variable)
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, text)

func _finish() -> void:
	var phase := "受け取り側" if "resume" in OS.get_cmdline_user_args() else "書き出し側"
	print("ゲーム登録・移設 %s　成功 %d、失敗 %d" % [phase, passed, failed])
	quit(int(failed > 0))
