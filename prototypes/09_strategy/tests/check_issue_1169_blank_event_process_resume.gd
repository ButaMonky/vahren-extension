# 新規制作した登録作品を、選択待ち・戦闘中・戦果の三つの保存境界で別起動から続ける。
extends "res://tests/check_issue_1169_blank_event_release.gd"

const RESTART_PREFIX := "vahren-blank-restart-"
const RECEIPT := "user://blank-restart-receipt.json"
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const PHASES := ["author", "sortie", "battle", "ending"]

var _receipt := {}


# 一つの試験用プロフィールを順番に四つの別プロセスで使う。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_sequence()
		return
	var expected := Marshalls.base64_to_utf8(args[1]).replace("\\", "/") if args.size() == 2 else ""
	var actual := OS.get_user_data_dir().replace("\\", "/")
	if not expected.get_file().begins_with(RESTART_PREFIX) or not actual.to_lower().begins_with(expected.to_lower() + "/") \
			or args[0] not in PHASES:
		push_error("別起動の受入専用プロフィールを指定してください。")
		quit(1)
		return
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_folder = actual.path_join("blank-event-work")
	var phase: String = args[0]
	var phase_index := PHASES.find(phase)
	var finished := false
	if phase == "author":
		finished = await _save_choice()
	elif _load_receipt(PHASES[phase_index - 1]):
		match phase:
			"sortie":
				finished = await _start_saved_sortie()
			"battle":
				finished = await _finish_saved_battle()
			"ending":
				finished = await _read_saved_ending()
	_check(finished, phase + "：この起動の確認を最後まで通した")
	print("BLANK_RESTART_COUNTS=%s,%d,%d" % [phase, _passed, _failed])
	quit(int(_failed > 0))


# 子プロセスを終了まで待ち、異常終了や確認の抜けがあれば次の段階に進まない。
func _run_sequence() -> void:
	var profile := OS.get_temp_dir().path_join(RESTART_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("別起動の受入専用プロフィールを作れませんでした。")
		quit(1)
		return
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		OS.set_environment(key, profile)
	var summary := RegEx.create_from_string("BLANK_RESTART_COUNTS=([a-z]+),([0-9]+),([0-9]+)")
	for phase: String in PHASES:
		var output := []
		var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
			"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
			"--quit-after", "4500", "--", phase, Marshalls.utf8_to_base64(profile)], output, true)
		var log := "".join(output)
		var counts := summary.search(log)
		if status != 0 or counts == null or counts.get_string(1) != phase or counts.get_string(3) != "0" \
				or "SCRIPT ERROR" in log or "\nERROR:" in log:
			print(log.strip_edges())
			push_error(phase + " の起動を正常終了できませんでした。")
			quit(1)
			return
		_passed += counts.get_string(2).to_int()
		print("別起動 %s　成功 %d" % [phase, counts.get_string(2).to_int()])
	print("登録作品を別起動で続ける　成功 %d、失敗 0" % _passed)
	quit()


# 白紙から制作・下見・保存・移設した作品の二択をF5で保存する。
func _save_choice() -> bool:
	if not _check(not DirAccess.dir_exists_absolute(_folder) and DirAccess.make_dir_recursive_absolute(_folder.path_join("source")) == OK
			and DirAccess.make_dir_recursive_absolute(_folder.path_join("out")) == OK, "新規制作に空の専用フォルダーを使う"):
		return false
	var source := _folder.path_join("source/grassland.json")
	if not await _new_map(source):
		return false
	var moved := await _author_and_move(source)
	if moved.is_empty() or not await _register(moved):
		return false
	var game := await _registered_title()
	if game == null or not _check(_bridge.game_profile == _registered and not _bridge.trial_play
			and _named(game, "GameMenuNew") and _named(game, "GameFaction_" + _factions[0]) and _show_choice(game._story_view),
			"移設先の通常タイトルから作者の二択を表示する"):
		return false
	var slot: String = _bridge.save_path(0)
	if not _check(not FileAccess.file_exists(slot), "F5に使う登録専用枠は空"):
		return false
	var node: String = game._story_view.flow.current_id
	var saved := await _save_slot()
	if not _check(not saved.is_empty() and saved.story.node == node and not saved.story.context.has("choice")
			and not saved.has("active_battle"), "まだ選んでいない同じ場面を保存する"):
		return false
	_receipt = {"game": _registered, "manifest": Catalog.game(_registered).manifest_path,
		"factions": _factions, "bases": _bases, "people": _people, "node": node, "chapter": saved.story.event}
	return _write_receipt("author")


# 選択待ちを復帰し、出撃ボタンから同梱地図に入り、決着前に再び保存する。
func _start_saved_sortie() -> bool:
	var game := await _load_slot(STRATEGY_SCENE)
	if game == null or not _check(game._story_view != null and game._story_view.flow.current_id == _receipt.node
			and game.core.story.event == _receipt.chapter and not game._story_view.flow.context.has("choice")
			and _shows(game._story_view, QUESTION) and _press(game._story_view, "出撃する")
			and _press(game._story_view, "戦略地図へ"), "別起動から同じ二択を開いて出撃を選ぶ"):
		return false
	var deadline := Time.get_ticks_msec() + 10000
	while not game.core.is_player_turn() and Time.get_ticks_msec() < deadline:
		await process_frame
	var target := _bases[1]
	if not _check(game.core.is_player_turn() and game.core.story.get("base") == target
			and game.core.story.context.choice == "go", "選択値と作者が指定した出撃先を引き継ぐ"):
		return false
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	_click(game.overlay, game.base_pos(_bases[0]))
	await process_frame
	if not _check(_click_item(game.person_list, _people[0]) and _press(game, "出撃"), "戦略地図で部隊の出撃を選ぶ"):
		return false
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "指定拠点の通常戦闘へ進む"):
		return false
	var battle := await _wait_scene(BATTLE_SCENE)
	if not _check(battle != null and _uses_moved_map(battle), "同梱された作者の地図とネイティブ戦闘を開く"):
		return false
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, true)
	while sim.winner == -1 and sim.tick < 90:
		sim.step()
	var bytes: PackedByteArray = sim.capture_checkpoint()
	var saved := await _save_slot()
	var active: Dictionary = saved.get("active_battle", {})
	if not _check(sim.winner == -1 and not bytes.is_empty() and int(active.get("tick", -1)) == sim.tick and sim.tick >= 90
			and Marshalls.base64_to_raw(active.get("checkpoint", "")) == bytes and not String(active.get("id", "")).is_empty(),
			"決着前のF5が刻みと実際の戦闘チェックポイントを保存する"):
		return false
	_receipt.tick = sim.tick
	_receipt.battle_id = active.id
	print("BLANK_RESTART_TICK=%d" % sim.tick)
	return _write_receipt("sortie")


# 戦場を別起動から読み、保存時と同じ刻み・全バイト列を確認してから進める。
func _finish_saved_battle() -> bool:
	var saved: Dictionary = Loader.load_json(_receipt.slot)
	var active: Dictionary = saved.get("active_battle", {})
	var battle := await _load_slot(BATTLE_SCENE)
	if not _check(battle != null and battle.paused and _uses_moved_map(battle) and battle.sim.tick == int(_receipt.tick)
			and active.get("id") == _receipt.battle_id and int(active.get("tick", -1)) == int(_receipt.tick)
			and battle.sim.capture_checkpoint() == Marshalls.base64_to_raw(active.get("checkpoint", "")),
			"別起動でもチェックポイントと同じ戦場・刻みに戻る"):
		return false
	var sim = battle.sim
	while sim.winner == -1 and sim.tick < sim.time_limit_ticks():
		sim.step()
	if not _check(sim.winner == 0, "復帰後もネイティブ戦闘の計算で勝利する"):
		return false
	print("BLANK_RESTART_DECISION=%d" % sim.tick)
	_key(KEY_ENTER)
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.get("battle_won") == true
			and game.core.bases[_bases[1]].owner == _factions[0], "実戦の勝利を通常の戦果へ渡す"):
		return false
	var path: String = _bridge.save_path(0)
	var automatic: Variant = Loader.load_json(path)
	if not _check(path == _receipt.slot and automatic is Dictionary and not automatic.has("active_battle")
			and automatic.get("story", {}).get("battle_won") == true,
			"戦果に戻った時点で、戦闘中の枠は通常処理で戦果へ更新される"):
		return false
	if not _check(DirAccess.remove_absolute(path) == OK and not FileAccess.file_exists(path),
			"試験専用枠の自動更新分を外し、戦果画面のF5を独立して検証する"):
		return false
	var result := await _save_slot()
	if not _check(not result.has("active_battle") and result.get("story", {}).get("battle_won") == true
			and result.story.context.choice == "go", "戦果のF5に実戦の勝利と選択値を保存する"):
		return false
	_receipt.result_state = _result_state(game)
	return _write_receipt("battle")


# 保存した戦果を起動し直し、同じ勝利の結末と同じ領有・隊員を照合する。
func _read_saved_ending() -> bool:
	var game := await _load_slot(STRATEGY_SCENE)
	if game == null or not _check(game._story_view != null and game._story_view.flow.current().kind == "end"
			and game._story_view.flow.context.battle == "win" and _shows(game._story_view, ENDINGS[0][0])
			and _bridge.battle_request.is_empty() and _result_state(game) == _receipt.result_state,
			"別起動後に同じ結末を表示し、領有・兵数・経験値は保存時と一致する"):
		return false
	return _check(_press(game._story_view, "閉じる") and game.core.story.is_empty()
		and _result_state(game) == _receipt.result_state and _bridge.battle_request.is_empty(),
		"結末を閉じても戦果を変えず戦略画面にとどまる")


func _result_state(game: Node) -> String:
	var result := _state(game, _bases[1])
	result.erase("story")
	return JSON.stringify(result)


# 新しいBridgeから同じ登録作品を選び、F5枠を通常タイトルで開く。
func _load_slot(scene_path: String) -> Node:
	if not _check(_bridge.core == null and _bridge.battle_request.is_empty(), "新しい起動のゲーム状態は空"):
		return null
	var title := await _registered_title()
	if title == null or not _check(_bridge.game_profile == _registered and _bridge.save_path(0) == _receipt.slot
			and _named(title, "GameMenuContinue") and _press(title.dialog, "すばやく 0", true),
			"ゲーム選択と通常タイトルから同じF5枠を開く"):
		return null
	var scene := await _wait_scene(scene_path)
	await process_frame
	if not _check(scene != null and _bridge.load_problem.is_empty() and FileAccess.get_sha256(_receipt.slot) == _receipt.sha,
			"読み直した保存ファイルが元の内容と一致する"):
		return null
	return scene


# F5に送る操作以外から保存内容を書き込まない。
func _save_slot() -> Dictionary:
	var slot: String = _bridge.save_path(0)
	if not _check(not _bridge.trial_play and slot.begins_with("user://game_saves/" + _registered + "/"), "通常登録専用のF5枠を使う"):
		return {}
	_key(KEY_F5)
	await process_frame
	var saved: Variant = Loader.load_json(slot)
	if not _check(saved is Dictionary and saved.get("game_profile") == _registered and saved.get("game_scenario") == "grassland",
			"製品のF5処理が登録作品の保存を作る"):
		return {}
	return saved


# 次の起動へ照合値だけを渡し、セーブの内容は変更しない。
func _write_receipt(phase: String) -> bool:
	var slot: String = _bridge.save_path(0)
	_receipt.slot = slot
	_receipt.sha = FileAccess.get_sha256(slot)
	_receipt.phase = phase
	_receipt.pid = OS.get_process_id()
	var out := FileAccess.open(RECEIPT, FileAccess.WRITE)
	if not _check(out != null and not String(_receipt.sha).is_empty(), "次の起動へ照合値を渡す"):
		return false
	out.store_string(JSON.stringify(_receipt))
	out.close()
	return true


func _load_receipt(previous: String) -> bool:
	var data: Variant = Loader.load_json(RECEIPT)
	if not _check(data is Dictionary and data.get("phase") == previous and int(data.pid) != OS.get_process_id()
			and data.slot == "user://game_saves/" + String(data.game) + "/slot_0.json"
			and FileAccess.get_sha256(data.slot) == data.sha, "以前の起動が残した登録ID・F5枠・別PIDを照合する"):
		return false
	_receipt = data
	_registered = String(data.game)
	_factions.assign(data.factions)
	_bases.assign(data.bases)
	_people.assign(data.people)
	return _check(Catalog.game(_registered).get("manifest_path") == data.manifest and FileAccess.file_exists(data.manifest),
		"前の起動で通常登録した同じ作品を使う")


func _uses_moved_map(battle: Node) -> bool:
	var path: String = _bridge.battle_request.stage.map
	return battle.sim.native != null and battle.sim.map.width == 32 and battle.sim.map.height == 24 \
		and path.begins_with(String(_receipt.manifest).get_base_dir() + "/") and FileAccess.file_exists(path)


func _wait_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene
