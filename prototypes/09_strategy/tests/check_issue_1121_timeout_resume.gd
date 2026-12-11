# 登録・移設した作品の東西の野戦で、時間切れの結末とF5再開を照合する。
extends "res://tests/check_returning_tide_campaign.gd"

const BattleTime := preload("res://scripts/battle_time.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const PROFILE_ARG := "timeout-resume-profile="
const BATTLE_SCENE := "res://scenes/main.tscn"


var _f5_case := false
var _outcomes: Array = []
var _game_id := ""

# 起動時に既存プロフィールから分離したGodotで試験する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0].begins_with(PROFILE_ARG):
		var profile := Marshalls.base64_to_utf8(args[0].trim_prefix(PROFILE_ARG)).replace("\\", "/")
		var data_path := OS.get_user_data_dir().replace("\\", "/")
		if not profile.get_file().begins_with("vahren-timeout-resume-") or not data_path.to_lower().begins_with(profile.to_lower() + "/"):
			push_error("試験専用のプロフィールが使われていません。")
			quit(1)
			return
		await _run_cases()
		return
	var profile := OS.get_temp_dir().path_join("vahren-timeout-resume-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("時間切れ再開試験用のプロフィールを作れません。")
		quit(1)
		return
	var original := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		original[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var output := []
	var result := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--",
		PROFILE_ARG + Marshalls.utf8_to_base64(profile)], output, true)
	for key: String in original:
		if String(original[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, original[key])
	# Windowsの子プロセスの出力は文字コードが異なる場合がある。
	var log := "".join(output)
	print(log.strip_edges())
	var counts := RegEx.create_from_string("TIMEOUT_COUNTS=([0-9]+),([0-9]+)").search(log)
	if counts == null or result != 0 or log.contains("SCRIPT ERROR") or log.contains("\nERROR:"):
		push_error("時間切れ後の戦果と再開の試験が正常終了しませんでした。")
		quit(1)
		return
	print("時間切れ後の戦果と再開　成功 %s、失敗 %s" % [counts.get_string(1), counts.get_string(2)])
	quit(int(counts.get_string(2) != "0"))


# 東西それぞれの条件で保存あり・なしを確かめる。
func _run_cases() -> void:
	var folder := ProjectSettings.globalize_path("user://timeout-registered-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	if await _prepare_game(folder):
		for west: bool in [true, false]:
			_outcomes.clear()
			for test: bool in [false, true]:
				_f5_case = test
				await _field_timeout(west)
				if _failed > 0:
					break
			_check(_outcomes.size() == 2 and _outcomes[0] == _outcomes[1], "保存なしと再開で戦果・結末が一致する")
			if _failed > 0:
				break
	print("TIMEOUT_COUNTS=%d,%d" % [_passed, _failed])
	quit(int(_failed != 0))


# 出撃前に作者の設定を保存してからゲームとして登録し、移設した登録元から始める。
func _prepare_game(folder: String) -> bool:
	var doc := Document.new()
	if not _check(doc.open(CAMPAIGN) == OK, "既存の返し潮の作品を読む"):
		return false
	var factions: Array = []
	var links := {}
	for item: Array in [["boat_union", "汐杭の舟組"], ["beacon_watch", "岬守の烽火隊"]]:
		factions.append({"id": item[0], "name": item[1], "kind": "faction"})
		links[item[0]] = item[0]
	for target: String in ["west_reed", "east_flat"]:
		var base: Dictionary = doc.get_base(target)
		if not _check(base.get("battle_time_limit_sec") == 180, "元作品の制限時間は180秒"):
			return false
		base.battle_time_limit_sec = 2
	var authored := folder.path_join("author.json")
	if not _check(doc.save(authored) == OK, "両野戦を2秒にした調整版を保存"):
		print(doc.problem)
		return false
	var export := Catalog.Portable.export_game(folder, {"name": "返し潮の時間切れ受入", "factions": factions,
		"scenarios":[{"id":"returning","name":"返し潮の灯台","source":authored,"factions":links}]})
	if not _check(export.problem.is_empty(), "保存した作品を登録用ゲームに書き出す"):
		print(export.problem)
		return false
	var moved := folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(String(export.path).get_base_dir(), moved) == OK
			and DirAccess.rename_absolute(authored, authored + ".offline") == OK, "元の作品を外し、ゲームを移設"):
		return false
	var manifest := moved.path_join("game.json")
	var definition: Dictionary = Loader.load_json(manifest)
	_game_id = String(definition.id)
	if not _check(Catalog.game(_game_id).is_empty(), "移設先のプロフィールに新しいゲームは未登録"):
		return false
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	await process_frame
	var launcher := current_scene
	if not _check(_press_named(launcher, "RegisterExistingGame"), "ゲーム選択から移設したゲームを登録する"):
		return false
	var dialogs := launcher.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1 and dialogs[0].visible, "game.json の選択窓を開く"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	var entry := Catalog.game(_game_id)
	return _check(entry.get("manifest_path") == manifest and launcher._selected == _game_id,
		"選択した移設先が通常ゲームの登録元になる")


# ゲーム選択を開き直してから登録作品の通常タイトルに入る。
func _open_registered_title() -> Node:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	await process_frame
	var launch := current_scene
	if not _check(_press_named(launch, "GameSelect_" + _game_id) and _press_named(launch, "LaunchSelectedGame"), "ゲーム選択から新規登録ゲームを起動"):
		return null
	await scene_changed
	return current_scene

# 同じ名前の別ボタンと区別して、登録ゲームの操作を送る。
func _press_named(parent: Node, name: String) -> bool:
	var btn := parent.find_child(name, true, false) as Button
	if btn == null or btn.disabled or not btn.is_visible_in_tree():
		return false
	btn.pressed.emit()
	return true

# F5は画面の入力処理に送る。
func _send_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		root.push_input(key, true)

# 分岐に消費される値を除き、時間切れで変わった戦略の状態を記録する。
func _campaign_state(game: Node, army: Array, target: String) -> Dictionary:
	var result := {"owner": game.core.bases[target].owner,
		"money": game.core.faction(game.core.player_faction()).money, "defender_money": game.core.faction("shore_watch").money}
	for id: String in army:
		var person: Dictionary = game.core.persons[id]
		result[id] = [person.base, person.troops, person.acted, person.exp]
	return result

# 同じ側の保存あり・なしで、時間切れから結末までを確認する。
func _field_timeout(west: bool) -> void:
	var faction := "boat_union" if west else "beacon_watch"
	var title := "汐杭の舟組" if west else "岬守の烽火隊"
	var chapter := "w_field" if west else "e_field"
	var origin := "west_quay" if west else "east_lodge"
	var target := "west_reed" if west else "east_flat"
	var army := ["saya", "w_line"] if west else ["toma", "e_line"]
	var speaker := "櫂のサヤ" if west else "灯守のトウマ"
	var dialogue := "満ち潮だ。これ以上は浅瀬に残れない。" if west else "霧が降りる前の刻限だ。火打ち原を離れよう。"
	var bridge := root.get_node("Bridge")
	var game := await _open_registered_title()
	if game == null:
		return
	var default_save: String = bridge.save_path(0)
	if not _check(bridge.game_profile == _game_id and not bridge.trial_play
			and default_save.begins_with("user://game_saves/" + _game_id + "/") and not FileAccess.file_exists(default_save)
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_" + faction)
			and game.core.player_faction() == faction and game.core.story.event == chapter
			and not bridge.trial_play and not game.core.portable_work.is_empty(),
			title + "：通常タイトルで勢力と野戦章を選ぶ（登録先の空の枠）"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("waiting") and game.core.story.base == target, title + "：野戦の出撃待ち"):
		return

	# 作品の戦場と部隊をそのまま使い、試遊中の拠点だけを短い制限にする。
	var base: Dictionary = game.core.bases[target]
	if not _check(base.battle_time_limit_sec == 2 and base.owner == "shore_watch",
			title + "：保存した制限時間2秒と番衆の領有を使う"):
		return
	game.core.weather["center"] = "clear"
	game.core.rng.seed = 643
	var attack: Dictionary = game.core.make_attack(army, target)
	var battle_seed: int = attack.seed
	if not _check(attack.from == origin and attack.defender == base.owner and not attack.defenders.is_empty(),
			title + "：自陣から番衆の守備隊へ出撃"):
		return
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), title + "：通常戦闘を選ぶ"):
		return
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.native != null and bridge.battle_request.stage.map == base.maps.default,
			title + "：作品の戦場で戦闘エンジンを起動"):
		return
	var deadline := Time.get_ticks_msec() + 15000
	while battle.sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(battle.sim.winner == BattleTime.TIMEOUT_WINNER and battle.sim.tick == 60
			and battle.end_label.visible and "守り側の勝ち" in battle.end_label.text, title + "：60刻みで防衛勝利"):
		return
	var tick: int = battle.sim.tick
	# 帰還後に表示される兵数は、戦場で実際に生きていた兵から独立して数える。
	var survivors := {}
	for commander: String in army:
		var slot: int = bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, title + "：出撃した隊長を戦場で照合　" + commander):
			return
		var squad: int = battle.sim.stage_squad_ids[slot]
		var members: Array = battle.sim.squad_members[squad]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(battle.sim.alive[soldier])
		survivors[commander] = count
	_enter()
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.bases[target].owner == "shore_watch"
			and game.core.story.get("battle_timed_out") and game.core.story.get("battle_won") == false,
			title + "：Enterで戦略に戻り、番衆が野戦拠点を保つ"):
		return
	for commander: String in army:
		var person: Dictionary = game.core.persons[commander]
		_check(survivors[commander] > 0 and person.troops == survivors[commander] and person.base == origin
				and person.acted, title + "：戦場の生存兵が出撃元に帰還　" + commander)
	var before := _campaign_state(game, army, target)
	if _f5_case:
		_send_key(KEY_F5)
		await process_frame
		var save: String = bridge.save_path(0)
		if not _check(FileAccess.file_exists(save), "空だった登録ゲーム枠を実F5で作成"):
			return
		var record: Dictionary = Loader.load_json(save)
		if not _check(not record.has("active_battle")
				and record.get("game_profile") == _game_id and record.get("game_scenario") == "returning"
				and record.get("story", {}).get("battle_timed_out") and record.story.battle_won == false,
				"戦果画面の実F5で時間切れを登録ゲーム専用枠へ保存"):
			return
		var saved_hash := FileAccess.get_sha256(save)
		for attempt in range(1, 3):
			game = await _open_registered_title()
			if game == null:
				return
			if not _check(_press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
					"通常タイトルで同じ戦果枠を再開 %d" % attempt):
				return
			await process_frame
			if not _check(bridge.save_path(0) == save and FileAccess.get_sha256(save) == saved_hash
					and _campaign_state(game, army, target) == before and game._story_view != null
					and game._story_view.flow.current_id == chapter + "_timeout"
					and not game.core.story.has("battle_timed_out") and not game.core.story.has("battle_won"),
					"保存内容、帰還、兵数、領有、専用分岐が同じ %d" % attempt):
				return
	elif not _check(_press(game.dialog, "閉じる [Esc]"), "対照では保存せず戦果画面を閉じる"):
		return
	deadline = Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == chapter + "_timeout"
			and _displays(story, speaker) and _displays(story, dialogue), title + "：時間切れ専用の話者と台詞"):
		return
	if not _check(_press(story, "次へ") and story.flow.current_id == chapter + "_timeout_end"
			and _displays(story, "時間切れ。生存者は出撃元へ帰還した。"), title + "：作者が設定した結末の文章"):
		return
	_outcomes.append({"battle": [battle_seed, tick], "result": before, "ending": story.flow.current_id,
		"survivors": survivors, "chapter_flags_consumed": not game.core.story.has("battle_timed_out")})
	_check(_campaign_state(game, army, target) == before, "専用の結末でも戦果を再適用しない")
	print("REGISTERED_TIMEOUT ", "west" if west else "east", " ", "resumed" if _f5_case else "control", " ", JSON.stringify(_outcomes.back()))
	_check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null,
			title + "：結末を閉じて戦略に戻る")
	if _f5_case:
		_check(DirAccess.remove_absolute(default_save) == OK, "試験専用の戦果枠を片づける")


# 場面切替が終わるまで待つ。試験を無期限には続けない。
func _wait_for_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene


# 勝敗表示で案内されるEnterから戦略に戻る。
func _enter() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)


# 実際に表示中の台詞や話者名を探す。
func _displays(story: Control, value: String) -> bool:
	for label: Label in story.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == value:
			return true
	return false
