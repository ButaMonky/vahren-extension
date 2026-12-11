# 敗北した遠征隊の帰還と敗北分岐が、F5再開をまたいで一度ずつ進むことを確認する。
extends "res://tests/editor_chapter_battlefield.gd"


const PROFILE_ARG := "defeat-resume-profile="

var _uninterrupted := false
var _withdraw_reserve := false
var _observed := {}
var _map_path := ""


# 起動時に既存プロフィールから分離したGodotで試験する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0].begins_with(PROFILE_ARG):
		var profile := Marshalls.base64_to_utf8(args[0].trim_prefix(PROFILE_ARG)).replace("\\", "/")
		var data_path := OS.get_user_data_dir().replace("\\", "/")
		if not profile.get_file().begins_with("vahren-defeat-resume-") or not data_path.to_lower().begins_with(profile.to_lower() + "/"):
			push_error("試験専用のプロフィールが使われていません。")
			quit(1)
			return
		await _run_cases()
		return
	var profile := OS.get_temp_dir().path_join("vahren-defeat-resume-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("敗北再開試験用のプロフィールを作れません。")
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
	var counts := RegEx.create_from_string("DEFEAT_RESUME_COUNTS=([0-9]+),([0-9]+)").search(log)
	if counts == null or result != 0 or log.contains("SCRIPT ERROR") or log.contains("\nERROR:"):
		push_error("敗北後の戦果と再開の試験が正常終了しませんでした。")
		quit(1)
		return
	print("敗北後の戦果と再開　成功 %s、失敗 %s" % [counts.get_string(1), counts.get_string(2)])
	quit(int(counts.get_string(2) != "0"))


# 各条件で保存あり・なしを同じ入力から実行する。
func _run_cases() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var slot: String = _bridge.save_path(0)
	if _check(not FileAccess.file_exists(slot) and not FileAccess.file_exists(slot + ".tmp"), "空の保存枠を使う"):
		var folder := ProjectSettings.globalize_path("user://defeat-resume-%d-%d" % [
			OS.get_process_id(), Time.get_ticks_usec()])
		DirAccess.make_dir_recursive_absolute(folder)
		_map_path = folder.path_join("withdraw.json")
		var model: Dictionary = Loader.load_json("res://data/maps/st_field.json")
		model.gimmicks = ["evacuation"]
		model.gimmick_scripts = {"evacuation": {"name": "倉の援軍を退かせる", "tracks": [
			{"type":"person_withdraw", "at":2.0, "person":"ren"}]}}
		if _check(Authoring._write_document(_map_path, model) == OK, "生存兵が帰還する戦場を用意"):
			for withdraw_reserve: bool in [false, true]:
				_withdraw_reserve = withdraw_reserve
				var reference := {}
				for uninterrupted: bool in [true, false]:
					_uninterrupted = uninterrupted
					_observed = {}
					await _expedition()
					if FileAccess.file_exists(slot):
						DirAccess.remove_absolute(slot)
					if uninterrupted:
						reference = _observed.duplicate(true)
					else:
						_check(reference.size() == 4 and _observed == reference,
							"戦果・敗北の会話・次章の記録が保存なしの対照と一致")
					if _failed > 0:
						break
				if _failed > 0:
					break
		if FileAccess.file_exists(_map_path):
			DirAccess.remove_absolute(_map_path)
		DirAccess.remove_absolute(folder)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("DEFEAT_RESUME_COUNTS=%d,%d" % [_passed, _failed])
	quit(int(_failed > 0))


# 既存シナリオの拠点と出撃を使い、敗北後の会話と次章に資金加算を置く。
func _supply_chapter() -> Dictionary:
	var doc: Dictionary = Loader.load_json(WORK).duplicate(true)
	var units: Dictionary = Loader.load_json("res://data/units.json")
	var lookout: Dictionary = units.archer.duplicate(true)
	lookout.merge({"name": "渡し場の弓番", "hp": 32, "atk": 4, "range": 7.0}, true)
	var scout: Dictionary = units.soldier.duplicate(true)
	scout.merge({"name": "峠の守備隊長", "hp": 620, "atk": 33, "range": 6.0}, true)
	doc.unit_defs = {"river_lookout": lookout, "shoal_scout": scout}
	doc.name = "渡し場の兵站日誌"
	doc.roads.append(["pass", "tower"])
	doc.roads.append(["depot", "pass"])
	for base: Dictionary in doc.bases:
		if base.id == "pass":
			base.erase("battle_gimmicks")
			base.battle_time_limit_sec = 240
			if _withdraw_reserve:
				base.maps.default = _map_path
	for p: Dictionary in doc.persons:
		if p.id == "mio":
			p.leader = "river_lookout"
			p.troops = 3
		if p.id == "ren":
			p.base = "depot"
		if p.id == "suzu":
			p.leader = "shoal_scout"
			p.troops = 0
	doc.intro_events = {"ferrymen": "rally"}
	doc.events = [
		{"id": "rally", "name": "渡し場の確保", "start": "truce", "nodes": [
			{"id": "truce", "kind": "lua_effect", "lua": "set_timed_truce('coast','ferrymen',6,true)", "next": "cross"},
			{"id": "cross", "kind": "battle", "base": "pass", "text": "見張り台を確保する。", "win": "lost", "lose": "grant"},
			{"id": "grant", "kind": "lua_effect", "lua": "add_faction_money('ferrymen', 37)", "next": "ledger"},
			{"id": "ledger", "kind": "dialogue", "speaker": "ミオ", "text": "敗北した遠征隊の救援37金を記録した。", "next": "returned"},
			{"id": "returned", "kind": "end", "text": "帰還の報告を次の章に伝える。", "next_event": "road"},
			{"id": "lost", "kind": "end", "text": "遠征隊は港へ戻った。"}]},
		{"id": "road", "name": "峠から灯台へ", "start": "welcome", "nodes": [
			{"id": "welcome", "kind": "lua_effect", "lua": "add_faction_money('ferrymen', 7)", "next": "to_tower"},
			{"id": "to_tower", "kind": "battle", "base": "tower", "text": "残った兵を補充して北の灯台へ。", "win": "end", "lose": "end"},
			{"id": "end", "kind": "end", "text": "灯台への行軍が終わった。"}]}]
	return doc


# 戦略の操作から敗北まで進め、保存をまたぐ経路と対照を三時点で照合する。
func _expedition() -> void:
	var game := await _title()
	game._workshop_scenario = _supply_chapter()
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
			"最初の章から港の遠征を開始"): return
	await process_frame
	# 開始時刻による乱数差を除き、対照と再開に同じ戦闘条件を渡す。
	game.core.seed_value = 643
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	if not _uninterrupted:
		_key(KEY_F5)
		var ready: Dictionary = Loader.load_json(_bridge.save_path(0))
		if not _check(not ready.has("active_battle") and ready.get("story", {}).get("base") == "pass",
				"出撃待ちを実F5で保存"): return
		game = await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
				and game.core.story.get("base") == "pass", "通常タイトルから出撃待ちに戻る"): return
	var original_owner: String = game.core.bases.pass.owner
	var defender_exp: int = game.core.persons.suzu.exp
	var battle := await _sortie(game, "mio")
	if battle == null: return
	var squad := _squad_for_person(battle, "mio")
	if not _check(squad >= 0 and _living_troops(battle.sim, squad) == 3, "一戦目にミオと歩兵3人が登場"): return
	if not _check(_bridge.battle_request.attack.get("reinforcements", {}).get("ren") == "depot", "通常の出撃に倉からレンを援軍として選んだ"): return
	battle.paused = false
	battle.set_process(false)
	if not battle.sim.auto_teams[0]:
		_key(KEY_C)
	for i: int in 5:
		battle._process(battle.sim.dt)
	var checkpoint_tick: int = battle.sim.tick
	var active_hash := ""
	if not _uninterrupted:
		_key(KEY_F5)
		var active: Dictionary = Loader.load_json(_bridge.save_path(0))
		if not _check(active.has("active_battle") and active.active_battle.tick == checkpoint_tick,
				"敗北前に戦闘を実F5で保存"): return
		active_hash = FileAccess.get_sha256(_bridge.save_path(0))
		game = await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
				"敗北前の戦闘中のF5を通常タイトルから再開"): return
		await scene_changed
		battle = current_scene
		if not _check(battle.sim.tick == checkpoint_tick and battle.sim.winner == -1,
				"記録した刻みと決着前の戦闘に戻る"): return
		battle.set_process(false)
		battle.paused = false
	var arrived := false
	for tick in 7000:
		if battle.sim.winner != -1: break
		battle._process(battle.sim.dt)
		arrived = arrived or battle.sim.battle_person_state("ren") == "alive"
		if tick % 120 == 0: await process_frame
	var reserve := _squad_for_person(battle, "ren")
	if not _check(reserve >= 0, "到着後の援軍の部隊を確認"): return
	var withdrawal: PackedInt32Array = battle.sim.squad_withdrawal(reserve)
	var withdrew := not withdrawal.is_empty()
	var remaining := withdrawal[1] if withdrew else _living_troops(battle.sim, reserve)
	if not _check(withdrew == _withdraw_reserve and (remaining > 0 if _withdraw_reserve else remaining == 0),
			"援軍の戦場離脱と帰還兵の有無を確認"): return
	if not _check(arrived and battle.sim.winner == 1 and "敗北" in battle.end_label.text,
			"援軍が実際に到着し、その後に通常戦闘で敗北"): return
	if not _uninterrupted:
		_key(KEY_F5)
		if not _check(FileAccess.get_sha256(_bridge.save_path(0)) == active_hash,
				"決着直後は戦闘中として保存せず、以前の枠を保つ"): return
	_observed.battle = [_bridge.battle_request.stage._seed, battle.sim.tick]
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var before := _campaign_values(game)
	_observed.result = before
	if not _check(before.owner == original_owner and before.people.mio[0] == "port" and before.people.ren[0] == "depot"
			and before.people.ren[1] == remaining and before.people.suzu[2] == defender_exp + 1
			and game.core.story.get("battle_won") == false
			and not game.core.story.has("battle_timed_out") and not game.core.story.get("battle_withdrew", false),
			"領有は守備側のまま、本隊と援軍がそれぞれの出撃元へ帰還"): return
	var expected := before.duplicate(true)
	expected.money += 37
	if _uninterrupted:
		if not _check(_press(game.dialog, "閉じる", true), "対照は戦果を閉じて進む"): return
		game._process(0.0)
	else:
		var finished: Dictionary = Loader.load_json(_bridge.save_path(0))
		if not _check(not finished.has("active_battle") and finished.get("story", {}).get("battle_won") == false,
				"戦略へ戻ると戦闘中の枠が適用済みの敗北へ更新される"): return
		if not _check(DirAccess.remove_absolute(_bridge.save_path(0)) == OK,
				"隔離された枠の自動更新分を外し、手動F5と区別"): return
		_key(KEY_F5)
		if not _check(FileAccess.file_exists(_bridge.save_path(0)), "戦果画面のF5で枠を再作成"): return
		var applied: Dictionary = Loader.load_json(_bridge.save_path(0))
		var saved_hash := FileAccess.get_sha256(_bridge.save_path(0))
		if not _check(not applied.has("active_battle") and applied.get("story", {}).get("battle_won") == false,
				"戦果画面のF5で適用済みの敗北を保存"): return
		for attempt: int in 2:
			game = await _title()
			if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
					"通常タイトルで同じ戦果枠を再開 %d" % (attempt + 1)): return
			await process_frame
			var story: Control = game._story_view
			if not _check(story != null and story.flow.current_id == "ledger"
					and _campaign_values(game) == expected and FileAccess.get_sha256(_bridge.save_path(0)) == saved_hash,
					"再開しても戦果と救援金は一度ずつ、同じ保存ファイルを保つ %d" % (attempt + 1)): return
	await process_frame
	var story: Control = game._story_view
	var ledger := _campaign_values(game)
	_observed.dialogue = ledger
	if not _check(story != null and story.flow.current_id == "ledger" and ledger == expected,
			"敗北後の台詞は資金37金だけ加え、領有・帰還先・経験値を保つ"): return
	if not _uninterrupted:
		_key(KEY_F5)
		var ledger_save: Dictionary = Loader.load_json(_bridge.save_path(0))
		if not _check(ledger_save.get("story", {}).get("node") == "ledger"
				and ledger_save.story.get("dialogue_index", -1) == 0, "敗北の会話中のF5が台詞の位置を保存"): return
		game = await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
				"通常タイトルから敗北の会話中の枠を開く"): return
		await process_frame
		story = game._story_view
		if not _check(story != null and story.flow.current_id == "ledger" and _campaign_values(game) == ledger,
				"同じ敗北の台詞に戻り救援金を再計上しない"): return
	if not _check(_press(story, "次へ") and story.flow.current_id == "returned"
			and _press(story, "閉じる"), "敗北の会話と結末を経て次章へ進む"): return
	story = game._story_view
	expected.money += 7
	if not _check(story != null and game.core.story.event == "road" and story.flow.current_id == "to_tower"
			and _campaign_values(game) == expected, "次章で7金だけを一度計上"): return
	_observed.chapter = _campaign_values(game)
	print("DEFEAT_RESUME ", "survivors" if _withdraw_reserve else "no_survivors", " ",
		"control" if _uninterrupted else "reloaded", " ", JSON.stringify(_observed))


# 戦果に関わる資金、領有、三人の所属先と成長情報を記録する。
func _campaign_values(game: Node) -> Dictionary:
	var names := {}
	for id: String in ["mio", "ren", "suzu"]:
		var person: Dictionary = game.core.persons[id]
		names[id] = [person.base, int(person.troops), int(person.exp), int(person.level)]
	return {"money": game.core.faction("ferrymen").money, "defender_money": game.core.faction("coast").money,
		"owner": game.core.bases["pass"].owner, "people": names}

# 出撃情報の人材IDから実戦の部隊を特定する。
func _squad_for_person(battle: Node, person: String) -> int:
	var slot: int = _bridge.battle_request.stage._owners.find(person)
	return int(battle.sim.stage_squad_ids[slot]) if slot >= 0 else -1


# 本隊の隊長を除く歩兵だけを数える。
func _living_troops(sim: RefCounted, squad: int) -> int:
	var number := 0
	for unit: int in sim.squad_members[squad]:
		if unit != sim.squad_leader[squad] and sim.alive[unit] and sim.type_ids[sim.utype[unit]] == "soldier":
			number += 1
	return number


# 通常の出撃確認で本隊の隣の拠点から援軍を加える。
func _sortie(game: Node, person: String) -> Node:
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == person:
			game.person_list.select(i)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃"), "本隊を選び通常出撃"): return null
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	var choose := game.dialog.find_child("SortieChooseReinforcements", true, false) as Button
	if not _check(choose != null, "通常の援軍選択を開く"): return null
	choose.pressed.emit()
	var pick := game.dialog.find_child("Reinforcement_ren", true, false) as CheckBox
	if not _check(pick != null and not pick.disabled, "倉のレンを選べる"): return null
	pick.button_pressed = true
	if not _check(_press(game.dialog, "選んだ援軍で戻る") and _press(game.dialog, "戦う（戦闘画面へ）"),
			"援軍を確定して通常戦闘へ"): return null
	await scene_changed
	current_scene.paused = true
	return current_scene
