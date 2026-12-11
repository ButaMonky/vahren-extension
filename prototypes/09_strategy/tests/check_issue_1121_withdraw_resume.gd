# 東西の野戦から手動撤退し、移設した登録作品のF5再開を保存なしの経路と比べる。
extends "res://tests/check_issue_1121_timeout_resume.gd"

const Menu := preload("res://tests/strategy_menu_test_input.gd")
const ACCEPTANCE_ARG := "withdraw-resume-profile="


# 登録とセーブを行うので、当試験専用のプロフィールを明示して起動する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_isolated()
		return
	var profile := ""
	if args.size() == 1 and args[0].begins_with(ACCEPTANCE_ARG):
		profile = Marshalls.base64_to_utf8(args[0].trim_prefix(ACCEPTANCE_ARG)).replace("\\", "/")
	var data_path := OS.get_user_data_dir().replace("\\", "/")
	if not profile.get_file().begins_with("vahren-withdraw-resume-") or not data_path.to_lower().begins_with(profile.to_lower() + "/"):
		push_error("手動撤退試験の専用プロフィールを指定してください。")
		quit(1)
		return
	var folder := data_path.path_join("withdraw-" + Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(folder)
	if await _prepare_game(folder):
		for west: bool in [true, false]:
			var direct := await _retreat(west, false)
			var resumed := await _retreat(west, true)
			_check(not direct.is_empty() and direct == resumed, "同じ勢力の戦果と結末が保存なし・再開後で一致")
	print("WITHDRAW_COUNTS=%d,%d" % [_passed, _failed])
	quit(int(_failed != 0))


# 通常の試験ランナーでも、登録先とセーブを専用フォルダーに隔離する。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join("vahren-withdraw-resume-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("手動撤退試験の専用プロフィールを作れませんでした。")
		quit(1)
		return
	var previous := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		previous[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var logs := []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--",
		ACCEPTANCE_ARG + Marshalls.utf8_to_base64(profile)], logs, true)
	for key: String in previous:
		if String(previous[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	var log := "".join(logs)
	print(log.strip_edges())
	var counts := RegEx.create_from_string("WITHDRAW_COUNTS=([0-9]+),([0-9]+)").search(log)
	if counts == null or status != 0 or log.contains("SCRIPT ERROR") or log.contains("\nERROR:"):
		push_error("手動撤退再開の試験が正常終了しませんでした。")
		quit(1)
		return
	print("登録作品の手動撤退と再開　成功 %s、失敗 %s" % [counts.get_string(1), counts.get_string(2)])
	quit(int(counts.get_string(2) != "0"))


# 作者画面の保存を通し、元ファイルを隠してから移設先の登録を行う。
func _prepare_game(folder: String) -> bool:
	var workshop := Editor.new()
	root.add_child(workshop)
	await process_frame
	workshop._load(CAMPAIGN)
	var authored := folder.path_join("author.json")
	if not _check(Menu.press_item(workshop, "名前を付けて保存…"), "作者画面の名前を付けて保存を開く"):
		workshop.free()
		return false
	var files := workshop.find_children("*", "FileDialog", true, false)
	if not _check(files.size() == 1 and files[0].visible, "作品の保存窓が出る"):
		workshop.free()
		return false
	(files[0] as FileDialog).file_selected.emit(authored)
	workshop.free()
	var reopened := Document.new()
	if not _check(reopened.open(authored) == OK, "保存先から作品を厳格に読み直す"):
		return false
	var factions: Array = [
		{"id": "boat_union", "name": "汐杭の舟組", "kind": "faction"},
		{"id": "beacon_watch", "name": "岬守の烽火隊", "kind": "faction"},
	]
	var export := Catalog.Portable.export_game(folder, {"name": "返し潮の手動撤退受入", "factions": factions,
		"scenarios": [{"id": "returning", "name": "返し潮の灯台", "source": authored,
			"factions": {"boat_union": "boat_union", "beacon_watch": "beacon_watch"}}]})
	if not _check(export.problem.is_empty(), "保存した作品を書き出す"):
		print(export.problem)
		return false
	var moved := folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(String(export.path).get_base_dir(), moved) == OK
			and DirAccess.rename_absolute(authored, authored + ".offline") == OK, "ゲームを移設して元の作品を隠す"):
		return false
	var manifest := moved.path_join("game.json")
	var definition: Dictionary = Loader.load_json(manifest)
	_game_id = String(definition.id)
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	if not _check(Catalog.game(_game_id).is_empty() and _press_named(current_scene, "RegisterExistingGame"), "移設先で登録窓を開く"):
		return false
	var dialogs := current_scene.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1 and dialogs[0].visible, "game.json の選択窓が出る"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	return _check(Catalog.game(_game_id).get("manifest_path") == manifest, "移設先を通常ゲームとして登録する")


# 本番用のゲーム選択から開始し、戦闘画面の案内に従って撤退する。
func _retreat(west: bool, save_result: bool) -> Dictionary:
	var faction := "boat_union" if west else "beacon_watch"
	var target := "west_reed" if west else "east_flat"
	var origin := "west_quay" if west else "east_lodge"
	var branch := "w_field_retreat" if west else "e_field_retreat"
	var army := ["saya", "w_line"] if west else ["toma", "e_line"]
	var bridge := root.get_node("Bridge")
	var game := await _open_registered_title()
	if game == null:
		return {}
	var save: String = bridge.save_path(0)
	if not _check(bridge.game_profile == _game_id and not bridge.trial_play and save.begins_with("user://game_saves/" + _game_id + "/") and not FileAccess.file_exists(save)
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_" + faction), "登録先の通常タイトルから空の枠で勢力を選ぶ"):
		return {}
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == target, "作品の野戦章から戦略地図へ進む"):
		return {}
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	var attack: Dictionary = game.core.make_attack(army, target)
	var base: Dictionary = game.core.bases[target]
	if not _check(attack.from == origin and base.owner == "shore_watch" and base.battle_time_limit_sec == 180,
			"元作品どおりの出撃元・領有・制限時間を使う"):
		return {}
	var initial := _campaign_state(game, army, target)
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃確認から戦闘へ入る"):
		return {}
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.native != null and bridge.battle_request.stage.map == base.maps.default,
			"移設した作品の戦場で戦闘を開始する"):
		return {}
	battle.paused = true
	await process_frame
	if not _check(battle.sim.winner == -1 and "退却して戦略画面へ" in battle.hud.text, "戦闘が継続中で手動撤退の案内が出る"):
		return {}
	var survivors := {}
	for commander: String in army:
		var slot: int = bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, "撤退を指示する隊長が戦場にいる"):
			return {}
		var squad: int = battle.sim.stage_squad_ids[slot]
		var members: Array = battle.sim.squad_members[squad]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(battle.sim.alive[soldier])
		survivors[commander] = count
	_enter()
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.get("battle_withdrew") == true
			and game.core.story.get("battle_won") == false and not game.core.story.get("battle_timed_out", false),
			"Enterで撤退し、敗北・時間切れと区別する"):
		return {}
	var result := _campaign_state(game, army, target)
	_check(result.owner == initial.owner, "守備側の領有を維持する")
	_check(result.withdraw_logs == initial.withdraw_logs + 1, "撤退の戦果記録は1件だけ増える")
	for commander: String in army:
		_check(survivors[commander] > 0 and result[commander] == [origin, survivors[commander], true, initial[commander][3]], "生存兵数と経験値を保って出撃元に帰る")
	if save_result:
		game = await _resume_retreat(game, bridge, save, army, target, result, branch)
		if game == null:
			return {}
	elif not _check(_press(game.dialog, "閉じる [Esc]"), "対照は保存せずに戦果を閉じる"):
		return {}
	var deadline := Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	var line := "先に客舟を逃がす。水路を空けて帰ろう。" if west else "火を渡すのは次だ。今は人が戻れる明かりをつけよう。"
	if not _check(story != null and story.flow.current_id == branch and _displays(story, line), "勢力固有の撤退台詞を表示する"):
		return {}
	if not _check(_press(story, "次へ") and story.flow.current_id == branch + "_end"
			and _displays(story, "撤退。生存者は出撃元へ帰還した。"), "撤退専用の結末へ進む"):
		return {}
	_check(_press(story, "閉じる") and game.core.story.is_empty() and _campaign_state(game, army, target) == result,
		"結末を閉じても戦果の値は変わらない")
	if save_result:
		_check(DirAccess.remove_absolute(save) == OK, "試験専用の枠を片づける")
	print("REGISTERED_WITHDRAW ", faction, " ", save_result, " ", JSON.stringify(result))
	return {"result": result, "branch": branch, "line": line}


# 資金などが同値でも、戦果の処理を二重に通れば履歴が増える。
func _campaign_state(game: Node, army: Array, target: String) -> Dictionary:
	var result := super._campaign_state(game, army, target)
	var logs := 0
	for line: String in game.core.log_lines:
		if line.ends_with("の守りを破れなかった"):
			logs += 1
	result.withdraw_logs = logs
	return result


# 同じ戦果枠を通常タイトルで二度開き、状態と保存バイト列を照合する。
func _resume_retreat(game: Node, bridge: Node, save: String, army: Array, target: String, result: Dictionary, branch: String) -> Node:
	_send_key(KEY_F5)
	await process_frame
	var record: Variant = Loader.load_json(save)
	if not _check(record is Dictionary and record.get("game_profile") == _game_id and not record.has("active_battle")
			and record.get("story", {}).get("battle_withdrew") == true, "実F5で撤退戦果を登録ゲーム専用枠へ保存する"):
		return null
	var digest := FileAccess.get_sha256(save)
	for attempt in range(2):
		game = await _open_registered_title()
		if game == null or not _check(_press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true), "通常タイトルの続きからで同じ戦果枠を開く"):
			return null
		await process_frame
		if not _check(bridge.save_path(0) == save and FileAccess.get_sha256(save) == digest
				and game._story_view != null and game._story_view.flow.current_id == branch
				and not game.core.story.has("battle_withdrew") and not game.core.story.has("battle_won")
				and not game.core.story.has("battle_timed_out") and bridge.battle_request.is_empty()
				and _campaign_state(game, army, target) == result, "再開後は撤退結果を消費し、戦闘を再要求せずに同じ会話へ進む"):
			return null
	return game
