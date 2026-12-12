# 西の野戦の結末を作者画面で修復し、移設先の通常プレイでF5から再開する。
extends "res://tests/check_issue_1121_siege_outcomes_resume.gd"

const CHAPTER := "w_field"
const ENDING := "w_field_win_result"
const NEXT_CHAPTER := "w_works"
const TARGET := "west_reed"
const FACTION := "boat_union"
const ARMY := ["saya", "w_line"]


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_isolated()
		return
	var profile := ""
	if args.size() == 1 and args[0].begins_with(ACCEPTANCE_ARG):
		profile = Marshalls.base64_to_utf8(args[0].trim_prefix(ACCEPTANCE_ARG)).replace("\\", "/").simplify_path()
	var user_data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not profile.is_absolute_path() or not profile.get_file().begins_with("vahren-withdraw-resume-") \
			or not user_data.to_lower().begins_with(profile.to_lower() + "/") \
			or DirAccess.dir_exists_absolute(Catalog.Portable.REGISTRY_DIR):
		push_error("修復と再開の試験には未登録の専用プロフィールが必要です。")
		quit(1)
		return
	var folder := user_data.path_join("repaired-ending")
	if _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "試験用のフォルダーを作る"):
		if await _prepare_game(folder):
			await _play_repaired_ending()
	print("WITHDRAW_COUNTS=%d,%d" % [_passed, _failed])
	quit(int(_failed != 0))


# ディスク上で次章だけが壊れた作品を通常の「開く…」から開く。
func _prepare_game(folder: String) -> bool:
	var damaged: Dictionary = Loader.load_json(CAMPAIGN)
	var ending := _ending(damaged)
	if not _check(ending.get("next_event") == NEXT_CHAPTER, "元作品の西の野戦勝利と次章を確かめる"):
		return false
	ending.next_event = "missing_west_chapter"
	var broken := folder.path_join("broken.json")
	var source := FileAccess.open(broken, FileAccess.WRITE)
	if not _check(source != null, "試験作品の次章参照を壊した状態で保存する"):
		return false
	source.store_string(JSON.stringify(damaged))
	source.close()
	var broken_hash := FileAccess.get_sha256(broken)
	var invalid := damaged.duplicate(true)
	for invalid_chapter: Variant in [12, " ", CHAPTER]:
		_ending(invalid).next_event = invalid_chapter
		if not _check(not Document.validate(invalid, true, true, true, true).is_empty(),
				"制作での読み込みを許すのは正しい形式の未定義IDだけ"):
			return false
	var strict := Document.new()
	if not _check(strict.open(broken) != OK and ENDING in strict.problem, "通常の厳格読込では壊れた次章を拒む"):
		return false
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	if not await _choose_document(editor, "開く…", broken):
		editor.queue_free()
		return false
	if not _check(_ending(editor.doc.data).get("next_event") == "missing_west_chapter",
			"通常の作者画面で、保存済みの次章切れ作品を開く — " + editor._status.text):
		editor.queue_free()
		return false
	var authored := folder.path_join("repaired.json")
	if not await _check_broken_work_is_blocked(editor, folder, authored):
		editor.queue_free()
		return false
	var verified := await _repair_and_save(editor, authored)
	editor.queue_free()
	await process_frame
	if not verified or not _check(FileAccess.get_sha256(broken) == broken_hash, "壊れた元の文書を上書きしない"):
		return false
	return await _register_moved_game(folder, authored, broken)


func _choose_document(editor: Control, label: String, path: String, directory := false) -> bool:
	if not _check(Menu.press_item(editor, label), "作者画面で「%s」を選ぶ" % label):
		return false
	await process_frame
	var chooser: FileDialog
	for dialog: FileDialog in editor.find_children("*", "FileDialog", true, false):
		if dialog.visible:
			chooser = dialog
			break
	if not _check(chooser != null, "ファイル選択窓を通す"):
		return false
	if directory:
		chooser.dir_selected.emit(path)
	else:
		chooser.file_selected.emit(path)
	await process_frame
	return true


# 開き直せても次章を直すまで通常保存・配布・試遊には進めない。
func _check_broken_work_is_blocked(editor: Control, folder: String, authored: String) -> bool:
	if not await _choose_document(editor, "名前を付けて保存…", authored):
		return false
	if not _check(not FileAccess.file_exists(authored) and ENDING in editor._status.text,
			"壊れた次章を持つ作品は通常保存できない"):
		return false
	var directories := DirAccess.get_directories_at(folder)
	if not await _choose_document(editor, "作品を書き出す…", folder, true):
		return false
	if not _check(DirAccess.get_directories_at(folder) == directories and "作品を書き出せません" in editor._status.text,
			"壊れた次章を持つ作品は書き出せない"):
		return false
	var trials := []
	editor.play_requested.connect(func(data: Dictionary) -> void: trials.append(data))
	return _check(_press(editor, "試遊") and trials.is_empty() and ENDING in editor._status.text,
		"壊れた次章を持つ作品は試遊を始められない")


func _repair_and_save(editor: Control, authored: String) -> bool:
	if not _check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く"):
		return false
	await process_frame
	var list := _visible_issue_list(editor)
	var row := _ending_issue(list)
	if not _check(row >= 0, "検査に西の野戦勝利の次章切れが出る"):
		return false
	list.select(row)
	if not _check(_press(list.get_window(), "問題の場所へ"), "検査の［問題の場所へ］を押す"):
		return false
	await process_frame
	await process_frame
	var picker := editor.find_child("EndingNextEvent", true, false) as OptionButton
	if not _check(picker != null and picker.is_visible_in_tree(), "結末の次章を選ぶ実際の欄が見える"):
		return false
	var events := picker.get_parent()
	while events != null and not events.has_method("_node"):
		events = events.get_parent()
	if not _check(events != null and events._event().get("id") == CHAPTER and events._node().get("id") == ENDING,
			"検査が正しい章と結末を選ぶ"):
		return false
	for index in picker.item_count:
		if "海辺の再開発" in picker.get_item_text(index):
			picker.select(index)
			picker.item_selected.emit(index)
			break
	if not _check(_ending(editor.doc.data).get("next_event") == NEXT_CHAPTER
			and _press(events, "地図に戻る"), "この結末の次章を海辺の再開発へ戻す"):
		return false
	await process_frame
	if not _check(Menu.press_item(editor, "作品の検査…"), "修復後に同じ作品を再検査する"):
		return false
	await process_frame
	if not _check(_ending_issue(_visible_issue_list(editor)) < 0, "次章の指摘が再検査で消える"):
		return false
	if not await _choose_document(editor, "名前を付けて保存…", authored):
		return false
	if not await _choose_document(editor, "開く…", authored):
		return false
	var strict := Document.new()
	return _check(_ending(editor.doc.data).get("next_event") == NEXT_CHAPTER
		and strict.open(authored) == OK and _ending(strict.data).get("next_event") == NEXT_CHAPTER,
		"別名保存した修復作を作者画面と厳格読込から開き直す")


func _visible_issue_list(editor: Control) -> ItemList:
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if list.get_window().visible:
			return list
	return null


func _ending_issue(list: ItemList) -> int:
	if list != null:
		for index in list.item_count:
			var issue: Dictionary = list.get_item_metadata(index)
			if issue.get("id") == CHAPTER and issue.get("node") == ENDING and "次章" in issue.get("message", ""):
				return index
	return -1


func _ending(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.get("events", []):
		if event.id == CHAPTER:
			for node: Dictionary in event.nodes:
				if node.id == ENDING:
					return node
	return {}


func _register_moved_game(folder: String, authored: String, broken: String) -> bool:
	var exported := Catalog.Portable.export_game(folder, {"name": "修復した返し潮の灯台",
		"factions": [{"id": FACTION, "name": "汐杭の舟組", "kind": "faction"}],
		"scenarios": [{"id": "returning", "name": "返し潮の灯台", "source": authored,
			"factions": {FACTION: FACTION}}]})
	if not _check(exported.problem.is_empty(), "修復した作品を通常ゲームとして書き出す — " + exported.problem):
		return false
	var moved := folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(String(exported.path).get_base_dir(), moved) == OK
			and DirAccess.rename_absolute(authored, authored + ".offline") == OK
			and DirAccess.rename_absolute(broken, broken + ".offline") == OK,
			"ゲームを移設し、修復前後の作者用文書を元の場所から外す"):
		return false
	var manifest := moved.path_join("game.json")
	var definition: Dictionary = Loader.load_json(manifest)
	_game_id = String(definition.get("id", ""))
	if not _check(Catalog.Portable.valid_game_id(_game_id)
			and change_scene_to_file("res://scenes/game_launcher.tscn") == OK, "通常ランチャーで登録を始める"):
		return false
	await scene_changed
	if not _check(Catalog.game(_game_id).is_empty() and _press_named(current_scene, "RegisterExistingGame"),
			"未登録の状態からゲームの登録を開く"):
		return false
	var dialogs := current_scene.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1 and dialogs[0].visible, "登録のファイル選択窓が開く"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	return _check(Catalog.game(_game_id).get("manifest_path") == manifest, "移設先の game.json を登録する")


func _play_repaired_ending() -> void:
	var bridge := root.get_node("Bridge")
	var game := await _open_registered_title()
	if game == null:
		return
	var save: String = bridge.save_path(0)
	if not _check(bridge.game_profile == _game_id and not bridge.trial_play
			and save.begins_with("user://game_saves/" + _game_id + "/") and not FileAccess.file_exists(save)
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_" + FACTION),
			"通常タイトルで汐杭の舟組を選び、空き枠で開始する"):
		return
	if not _check(game.core.story.event == CHAPTER and _press(game._story_view, "次へ")
			and _press(game._story_view, "戦略地図へ") and game.core.story.get("base") == TARGET,
			"西の野戦章から葦の渡りへ出撃できる"):
		return
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	var attack: Dictionary = game.core.make_attack(ARMY, TARGET)
	attack.seed = 643
	var target: Dictionary = game.core.bases[TARGET]
	var participants: Array = ARMY + attack.defenders
	var initial := _campaign_state(game, participants, TARGET)
	if not _check(attack.from == "west_quay" and target.owner == "shore_watch"
			and game.core.can_attack(ARMY, TARGET).is_empty(), "西側本隊と野戦の守備隊を正しく編成する"):
		return
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃確認で野戦へ入る"):
		return
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.native != null and bridge.battle_request.stage.map == target.maps.default
			and bridge.battle_request.attack.to == TARGET, "登録先の章が指定する野戦へ出撃する"):
		return
	var verdict := _win_field(battle, bridge)
	if verdict.is_empty():
		return
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.event == CHAPTER and game.core.story.get("battle_won") == true
			and game.dialog != null and game._story_view == null, "勝利した戦果画面へ戻る"):
		return
	var result := _campaign_state(game, participants, TARGET)
	var battle_log: String = "%s が %s を攻め落とした" % [game.core.faction_name(FACTION), target.name]
	if not _check(result.owner == FACTION and result.logs.count(battle_log) == initial.logs.count(battle_log) + 1
			and result.money == initial.money and result.defender_money == initial.defender_money,
			"勝利で領有と戦果一件を反映し、両勢力の資金を照合する"):
		return
	for id: String in ARMY:
		var survivor: Dictionary = verdict.survivors[id]
		var advances: bool = survivor.leader and not survivor.get("withdrawn", false)
		var xp: int = initial[id][3] + (int(game.core.rules.get("exp_per_win", 1)) if advances else 0)
		var level: int = initial.levels[id]
		if xp >= int(game.core.rules.get("exp_per_level", 3)):
			xp = 0
			level += 1
		if not _check(result[id][0] == (TARGET if advances else attack.from) and result[id][1] == survivor.troops
				and result[id][3] == xp and result.levels[id] == level,
				"戦場の生存兵と勝利時の経験値を引き継ぐ " + id):
			return
	await _resume_repaired_result(game, bridge, save, participants, result)


func _win_field(battle: Node, bridge: Node) -> Dictionary:
	battle.paused = true
	var sim = battle.sim
	var limit: int = sim.time_limit_ticks()
	if not _check(limit == 180 * sim.rate(), "元作品どおりの180秒の野戦を使う"):
		return {}
	sim.set_auto(0, true)
	while sim.winner == -1 and sim.tick < limit:
		sim.step()
	battle._process(0.0)
	if not _check(sim.winner == 0 and battle.end_label.visible and "勝利" in battle.end_label.text,
			"ネイティブの野戦が勝利を表示する（%d刻み、判定%d）" % [sim.tick, sim.winner]):
		return {}
	_enter()
	var verdict: Dictionary = bridge.battle_result.duplicate(true)
	if not _check(verdict.get("winner") == "attack" and verdict.get("ticks") == sim.tick,
			"Enterで同じ野戦の勝者と刻みを戦略へ渡す"):
		return {}
	return verdict


func _campaign_state(game: Node, army: Array, target: String) -> Dictionary:
	var result := super._campaign_state(game, army, target)
	# F5は保存成功の通知を保存後に追加する。照合するのは戦果などの履歴。
	result.logs = result.logs.filter(func(line: String) -> bool: return not line.begins_with("（すばやくセーブしました："))
	return result


func _resume_repaired_result(game: Node, bridge: Node, save: String, participants: Array, result: Dictionary) -> void:
	if not _check(not FileAccess.file_exists(save), "戦果画面のF5の前に保存枠は空である"):
		return
	_send_key(KEY_F5)
	await process_frame
	var record: Dictionary = Loader.load_json(save)
	if not _check(record.get("game_profile") == _game_id and record.get("game_scenario") == "returning"
			and not record.has("active_battle") and record.get("story", {}).get("event") == CHAPTER
			and record.get("story", {}).get("battle_won") == true, "実F5が勝利反映済みの戦果を専用枠に保存する"):
		return
	var digest := FileAccess.get_sha256(save)
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦果画面から直接進む対照"):
		return
	var direct := await _finish_repaired_chapter(game, participants, result)
	if direct.is_empty():
		return
	for attempt in range(1, 3):
		game = await _open_registered_title()
		if game == null or not _check(_press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
				"通常タイトルの続きから同じF5枠を開く %d" % attempt):
			return
		if not _check(await _finish_repaired_chapter(game, participants, result) == direct
				and bridge.save_path(0) == save and FileAccess.get_sha256(save) == digest
				and bridge.battle_request.is_empty() and bridge.battle_result.is_empty(),
				"再開後も戦果、修復先、保存バイト列が直接進んだ経路と一致する %d" % attempt):
			return


func _finish_repaired_chapter(game: Node, participants: Array, result: Dictionary) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == ENDING and _displays(story, "野戦拠点を確保した。")
			and _campaign_state(game, participants, TARGET) == result, "戦果を再適用せず西の野戦勝利の結末へ進む"):
		return {}
	var old_town: String = game.core.bases.west_quay.name
	if not _check(old_town != "返し潮の船渠" and _press(story, "閉じる"), "勝利の結末から修復した次章へ一度だけ進む"):
		return {}
	story = game._story_view
	if not _check(story != null and game.core.story.event == NEXT_CHAPTER and story.flow.current_id == "w_works_opening"
			and game.core.bases.west_quay.name == "返し潮の船渠" and _campaign_state(game, participants, TARGET) == result,
			"海辺の再開発が町を更新し、戦果と資金を保つ"):
		return {}
	if not _check(_press(story, "次へ") and story.flow.current_id == "w_pass_choice"
			and game.core.story.event == NEXT_CHAPTER and not game.core.roads.west_reed.has("west_slip"),
			"再開発の台詞を一度進めると、再開発へ戻らず山道の選択に着く"):
		return {}
	return {"chapter": game.core.story.event, "node": story.flow.current_id, "town": game.core.bases.west_quay.name}
