# 白紙の作品で会話・演出・選択・戦闘をつなぎ、下見と移設先のF5を照合する。
extends "res://tests/editor_blank_project_campaign.gd"

const Deployment := preload("res://tests/first_battle_deployment_author.gd")
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const PROFILE_ARG := "blank-event-test="
const SHOT_TEXT := "街道で二つの旗が出会った。"
const STAY_TEXT := "争わず、街道の見回りを続けた。"
const QUESTION := "見張りの合図を受けて出撃する？"

var _registered := ""


# 作者作業・ゲーム登録・F5を本物のプロフィールから分離する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_isolated()
		return
	var profile := Marshalls.base64_to_utf8(args[0].trim_prefix(PROFILE_ARG)).replace("\\", "/")
	if args.size() != 1 or not args[0].begins_with(PROFILE_ARG) or not profile.get_file().begins_with("vahren-blank-event-") \
			or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile.to_lower() + "/"):
		push_error("新規イベント試験の専用プロフィールを指定してください。")
		quit(1)
		return
	await super._run()
	print("BLANK_EVENT_COUNTS=%d,%d" % [_passed, _failed])


# 既存の試験ランナーから呼ばれた場合は専用プロフィールで起動する。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join("vahren-blank-event-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("新規イベント試験の専用プロフィールを用意できませんでした。")
		quit(1)
		return
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		OS.set_environment(key, profile)
	var output := []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--",
		PROFILE_ARG + Marshalls.utf8_to_base64(profile)], output, true)
	var log := "".join(output)
	print(log.strip_edges())
	var counts := RegEx.create_from_string("BLANK_EVENT_COUNTS=([0-9]+),([0-9]+)").search(log)
	if counts == null or status != 0 or log.contains("SCRIPT ERROR") or log.contains("\nERROR:"):
		push_error("新規イベントの受入が正常終了しませんでした。")
		quit(1)
		return
	print("白紙からのイベント制作と通常プレイ　成功 %s、失敗 %s" % [counts.get_string(1), counts.get_string(2)])
	quit(int(counts.get_string(2) != "0"))


# 白紙の地図を選び、攻守の区域は既存の作者操作で描く。
func _start_strategy_test_work(editor: Control) -> bool:
	return _press(editor, "新規") and _press(editor.find_child("StrategyNewMapBackground", false, false), "白紙で始める")


func _author_battlefield(editor: Node) -> bool:
	return _check(await Deployment.place(editor, self), "新規地図で攻守の出撃区域を描く")


# 出撃した側の勝利と敗北を両方試せるよう、作者画面で片側の兵数を少なくする。
func _add_people_and_skill(editor: Control) -> bool:
	if not await super._add_people_and_skill(editor) or not _press(editor, "人材…"):
		return false
	var people := _last_dialog(editor)
	var list := people.find_child("StrategyPersonList", true, false) as ItemList
	var row := -1
	for i in list.item_count:
		if editor.doc.data.persons[list.get_item_metadata(i)].id == _people[1]:
			row = i
			break
	if not _check(row >= 0, "作者画面で少人数側の人材を選ぶ"):
		return false
	list.select(row)
	list.item_selected.emit(row)
	people.find_child("StrategyPersonTroops", true, false).value = 1
	people.find_child("StrategyPersonApply", true, false).pressed.emit()
	_close_window(people)
	await process_frame
	if not _check(editor.doc.data.persons[0].troops == 8 and editor.doc.data.persons[1].troops == 1, "作者が兵数8人と1人の対照を作る"):
		return false
	if not _check(_press(editor, "勢力…"), "少人数側の進行順を作者画面で調整する"):
		return false
	var factions := _last_dialog(editor)
	if not _check(_pick_listed(factions.find_child("StrategyFactionList", true, false), FACTIONS[1]), "少人数の勢力を選ぶ"):
		return false
	factions.find_child("StrategyFactionInitiative", true, false).value = 999
	_close_window(factions)
	await process_frame
	return _check(editor.doc.data.factions[1].initiative == 999, "少人数側は先に自分から出撃できる設定にする")


# 基底試験の会話・勝敗分岐にテキスト演出と戦わない結末を画面から足す。
func _author_events(editor: Control) -> bool:
	if not await super._author_events(editor) or not _press(editor, "イベントを作る"):
		return false
	var events := editor.get_child(-1)
	var fields: Container = events._fields
	for side in FACTIONS.size():
		if not _check(_pick_text(events._events, "%sの道" % FACTIONS[side])
				and _pick_id(events._new_kind, "end") and _press(events, "場面を足す"), "戦わない場合の結末を追加"):
			return false
		_edit_line(fields, "場面名", "戦わない結末")
		_edit_area(fields, "結末", STAY_TEXT)
		_selected_row(events._nodes, "会話", "opening")
		if not _check(_pick_id(events._new_kind, "shot") and _press(events, "場面を足す")
				and _edit_line(fields, "場面名", "街道の演出") and _open_aux_bars(events._shot)
				and _press(events._shot, "＋テキスト"),
				"会話の次に演出とテキスト帯を追加"):
			return false
		var text_field := events._shot.find_child("TextBody", true, false) as TextEdit
		if not _check(text_field != null, "テキスト帯の本文欄を開く"):
			return false
		text_field.text = SHOT_TEXT
		text_field.text_changed.emit()
		if not _check(_pick_id(events._new_kind, "choice") and _press(events, "場面を足す")
				and _edit_line(fields, "場面名", "出撃を選ぶ") and _press(events, "選択肢を足す"), "演出の次に二択を追加"):
			return false
		_edit_area(fields, "質問", QUESTION)
		if not _check(_set_text(fields.find_child("EventChoiceLabel1", true, false), "出撃する")
				and _set_text(fields.find_child("EventChoiceLabel2", true, false), "見回りに戻る")
				and _pick_text(fields.find_child("EventChoiceDestination1", true, false), "戦闘　草原への出撃")
				and _pick_text(fields.find_child("EventChoiceDestination2", true, false), "結末　戦わない結末"),
				"二択それぞれの行き先を画面から選ぶ"):
			return false
		var authored: Dictionary = events._event()
		var kinds: Array = authored.nodes.map(func(node: Dictionary) -> String: return node.kind)
		if not _check(kinds.size() == 7 and kinds.count("dialogue") == 1 and kinds.count("shot") == 1
				and kinds.count("choice") == 1 and kinds.count("battle") == 1 and kinds.count("end") == 3,
				"Luaのない会話・演出・選択・結末を作った"):
			return false
		for outcome: String in ["勝利した場合", "敗北した場合", ""]:
			if not await _preview(events, side, outcome):
				return false
	_press(events, "地図に戻る")
	await process_frame
	return true


# 下見専用の勝敗ボタンと、戦わない選択の表示を照合する。
func _preview(events: Node, side: int, outcome: String) -> bool:
	if not _check(_press(events, "冒頭から下見") and is_instance_valid(events._preview), "作者の冒頭下見を開く"):
		return false
	var view: Control = events._preview
	if not _check(_show_choice(view), "下見で会話とテキスト演出を経て二択を表示"):
		return false
	var stayed := outcome.is_empty()
	if not _check(_press(view, "見回りに戻る" if stayed else "出撃する") and (stayed or _press(view, outcome)),
			"作者の下見で分岐を選べる"):
		return false
	var ending: String = STAY_TEXT if stayed else ENDINGS[side][0 if outcome == "勝利した場合" else 1]
	if not _check(_shows(view, ending) and _press(view, "閉じる"), "下見で選んだ結末を表示する"):
		return false
	await process_frame
	return true


# テキストはヘッドレスの描画入力にも渡ったことを調べる。
func _show_choice(view: Control) -> bool:
	if not _press(view, "次へ") or not view._shot_active:
		return false
	var frames: Array = view._canvas._pose.get("texts", [])
	return frames.any(func(frame: Dictionary) -> bool: return frame.get("pose", {}).get("text") == SHOT_TEXT) \
		and _press(view, "次へ") and _shows(view, QUESTION)


# 本文を編集した派生試験では、移設後も同じ本文を要求する。
func _expected_shot_text() -> String:
	return SHOT_TEXT


# 移設した作品を作者画面でも開き、作った台本と演出を再編集できる形で確かめる。
func _author_and_move(map_path: String) -> String:
	var moved := await super._author_and_move(map_path)
	if moved.is_empty():
		return ""
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから作者画面を開き直す"):
		return ""
	var editor := game.get_child(-1)
	if not _check(_press(editor, "開く…"), "作者画面で移設した作品を選ぶ"):
		return ""
	var file := _last_file(editor)
	if not _check(file != null, "保存したシナリオを開く窓がある"):
		return ""
	file.file_selected.emit(moved)
	await process_frame
	if not _check(editor.doc.data.name == TITLE and _press(editor, "イベントを作る"), "移設した作品を再読込して台本を開く"):
		return ""
	var events := editor.get_child(-1)
	for side in FACTIONS.size():
		if not _check(_pick_text(events._events, "%sの道" % FACTIONS[side]), "保存した各勢力の台本を作者画面で選ぶ"):
			return ""
		_selected_row(events._nodes, "演出", "街道の演出")
		var shot: Dictionary = events._shot.shot
		if not _check(shot.get("tracks", []).size() == 1 and shot.tracks[0].properties.text == _expected_shot_text(),
				"開き直した作品に作者のテキスト帯が残る"):
			return ""
	return moved


# 移設した作品をゲーム選択から通常登録し、試遊枠と独立した登録作品にする。
func _register(path: String) -> bool:
	var sides := []
	var links := {}
	for index in _factions.size():
		sides.append({"id": _factions[index], "name": FACTIONS[index], "kind": "faction"})
		links[_factions[index]] = _factions[index]
	var packaged := Catalog.Portable.export_game(_folder, {"name": TITLE, "factions": sides,
		"scenarios": [{"id": "grassland", "name": TITLE, "source": path, "factions": links}]})
	if not _check(packaged.problem.is_empty(), "保存し直せる作品を登録用に書き出す"):
		print(packaged.problem)
		return false
	var transferred := _folder.path_join("登録の移設先")
	if not _check(DirAccess.rename_absolute(String(packaged.path).get_base_dir(), transferred) == OK,
			"登録用フォルダーを別の場所へ移す"):
		return false
	var manifest := transferred.path_join("game.json")
	_registered = String(Loader.load_json(manifest).id)
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	if not _check(_named(current_scene, "RegisterExistingGame"), "通常のゲーム選択で登録窓を開く"):
		return false
	var file := _last_file(current_scene)
	if not _check(file != null, "登録用のファイルを選ぶ画面が出る"):
		return false
	file.file_selected.emit(manifest)
	return _check(Catalog.game(_registered).get("manifest_path") == manifest, "移設側の作品が通常登録される")


# ゲーム選択から新規セッションで開始する。枝と勢力ごとのセーブは同じ専用枠を使う。
func _registered_title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	await process_frame
	if not _check(_named(current_scene, "GameSelect_" + _registered) and _named(current_scene, "LaunchSelectedGame"), "ゲーム選択から登録作品へ進む"):
		return null
	await scene_changed
	return current_scene


# 選択待ちと戦果にF5を使い、保存後も通常のゲーム選択から戻る。
func _play(path: String, side: int) -> void:
	if _registered.is_empty() and not await _register(path):
		return
	var game := await _registered_title()
	if game == null or not _check(_named(game, "GameMenuNew") and _named(game, "GameFaction_" + _factions[side])
			and _bridge.game_profile == _registered and not _bridge.trial_play and _show_choice(game._story_view),
			"通常タイトルから会話と演出を経て同じ二択を表示"):
		return
	if side == 0:
		if not _check(_press(game._story_view, "見回りに戻る") and _shows(game._story_view, STAY_TEXT)
				and _press(game._story_view, "閉じる"), "通常プレイでも戦わない枝を閉じる"):
			return
		await process_frame
		if not _check(current_scene == game and game.core.story.is_empty() and _bridge.battle_request.is_empty(),
				"戦わない結末の後は戦闘を要求せずに戦略地図に残る"):
			return
		game = await _registered_title()
		if game == null or not _check(_named(game, "GameMenuNew") and _named(game, "GameFaction_" + _factions[side])
				and _show_choice(game._story_view), "同じ作品を新しく開始して二択へ戻る"):
			return
	var wait_node: String = game._story_view.flow.current_id
	game = await _f5_resume()
	if game == null or not _check(game._story_view != null and game._story_view.flow.current_id == wait_node
			and _shows(game._story_view, QUESTION) and _press(game._story_view, "出撃する")
			and _press(game._story_view, "戦略地図へ"), "選択待ちのF5から同じ設問を開いて出撃する"):
		return
	var source := _bases[side]
	var target := _bases[1 - side]
	var deadline := Time.get_ticks_msec() + 6000
	while not game.core.is_player_turn() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(game.core.is_player_turn() and game.core.story.get("base") == target, "指定した隣の拠点への出撃を待つ"):
		print("SORTIE_WAIT ", FACTIONS[side], " ", game.core.current_faction(), " ", game.core.story,
			" defender_prompt=", game.waiting_player)
		return
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	_click(game.overlay, game.base_pos(source))
	await process_frame
	if not _check(_click_item(game.person_list, _people[side]) and _press(game, "出撃"), "戦略地図で部隊を選んで出撃"):
		return
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "相手の拠点で通常の戦闘に入る"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var battlefield: String = _bridge.battle_request.stage.map
	if not _check(sim.native != null and sim.map.width == 32 and sim.map.height == 24
			and battlefield.begins_with(_folder.path_join("登録の移設先") + "/") and FileAccess.file_exists(battlefield),
			"元の地図を外しても移設登録した同梱地図で実戦を開始"):
		return
	sim.set_auto(0, true)
	while sim.winner == -1 and sim.tick < sim.time_limit_ticks():
		sim.step()
	var won := side == 0
	if not _check(sim.winner == (0 if won else 1), "作者が設定した兵数でネイティブ戦闘の勝敗が決まる"):
		return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var settled := _state(game, target)
	if not _check(game.core.story.get("battle_won") == won and settled.owner == _factions[0], "通常戦果に勝敗と領有を反映"):
		return
	game = await _f5_resume()
	var ending: String = ENDINGS[side][0 if won else 1]
	if game == null or not _check(game._story_view != null and _shows(game._story_view, ending)
			and game._story_view.flow.context.battle == ("win" if won else "lose") and _bridge.battle_request.is_empty(),
			"F5再開で実際の勝敗に対応する作者の結末を表示"):
		return
	var restored := _state(game, target)
	settled.erase("story")
	restored.erase("story")
	_check(settled == restored and _press(game._story_view, "閉じる") and game.core.story.is_empty(),
		"再開で領有・兵数・経験値を変えず戦略へ戻る")
	_played += 1



# 現在の登録専用枠に実F5で書き、通常タイトルの続きから同じバイト列を開く。
func _f5_resume() -> Node:
	var save: String = _bridge.save_path(0)
	if not _check(save.begins_with("user://game_saves/" + _registered + "/"), "登録専用のF5枠を使う"):
		return null
	_key(KEY_F5)
	await process_frame
	var saved: Dictionary = Loader.load_json(save)
	if not _check(saved.get("game_profile") == _registered and not saved.has("active_battle"), "登録作品の状態をF5で保存"):
		return null
	var digest := FileAccess.get_sha256(save)
	var title := await _registered_title()
	if title == null or not _check(_named(title, "GameMenuContinue") and _press(title.dialog, "すばやく 0", true), "通常タイトルの続きからを選ぶ"):
		return null
	await process_frame
	return title if _check(title.core != null and FileAccess.get_sha256(save) == digest, "同じ保存枠を変更せず再開する") else null


# 画面名が同じ作品でもボタンの識別子を使う。
func _named(parent: Node, id: String) -> bool:
	var button := parent.find_child(id, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _shows(view: Control, expected: String) -> bool:
	for label: Label in view.find_children("*", "Label", true, false):
		if label.text == expected and label.is_visible_in_tree():
			return true
	return false
