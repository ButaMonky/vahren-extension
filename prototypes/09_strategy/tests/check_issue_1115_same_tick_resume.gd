# 同じ刻みの複数イベントを通常登録、実F5、別起動のEnter/Ctrlで照合する。
extends "res://tests/editor_active_battle_save.gd"

const BattleDeadline := preload("res://scripts/battle_time.gd")
const TRIGGER_TICK := 6
const TIMEOUT_SECONDS := 2
const SHOT_A := {"duration": 1.0, "tracks": [
	{"id": "dialogue_a", "kind": "text", "start": 0.0, "end": 1.0, "properties": {"text": "橋が崩れた。隊列を整えろ。"}}],
	"markers": [{"kind": "stop", "time": 0.25, "name": "最初の会話"}]}
const SHOT_B := {"duration": 1.0, "tracks": [
	{"id": "dialogue_b", "kind": "text", "start": 0.0, "end": 1.0, "properties": {"text": "予備隊が到着した。"} }],
	"markers": [{"kind": "stop", "time": 0.25, "name": "次の会話"}]}
const SIGNAL_ID := "木橋の同刻崩落"
const RESERVE := "escort"
const HOLD_PERSON := "pilot"
const BAND_TIME := 0.2
const FRONT_SAMPLE := "res://data/battle/cutscenes/temae_yarare_sample.json"
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const PROFILE_ARG := "1115-profile="
const REGISTERED_DIR := "user://registered-1115/"
const FrontCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")
var _normal_result := {}
var _authored_hold_map := ""
var _game_id := ""


# 四つの決着で保存・再開の操作と同刻の台本を共有する。
func _outcome() -> String:
	return "win"


# 親は保存と再開を別プロセスで起動し、同じ専用プロフィールだけを渡す。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_isolated()
		return
	if args.size() != 2 or not args[0].begins_with(PROFILE_ARG) or args[1] not in ["capture", "resume"]:
		push_error("保存試験には専用プロフィールと実行段階が必要です。")
		quit(1)
		return
	var profile := Marshalls.base64_to_utf8(args[0].trim_prefix(PROFILE_ARG)).replace("\\", "/").simplify_path()
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not _check(profile.get_file().begins_with("profile-1115-") and user_dir.to_lower().begins_with(profile.to_lower() + "/"),
		"試験専用プロフィールを使う"):
		quit(1)
		return
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path(BUNDLE).trim_suffix("/")
	if args[1] == "capture":
		_authored_hold_map = await _author_order([false, true], "release-hold")
		if not _authored_hold_map.is_empty():
			await _diagnose_capture()
	else:
		_game_id = String(Loader.load_json(REGISTERED_DIR.path_join("game.json")).get("id", ""))
		if _check(not _game_id.is_empty(), "別起動で登録済みの作品を特定する"):
			await _diagnose_resume(false)
			if _failed == 0:
				_bridge.battle_request.clear()
				_bridge.battle_result.clear()
				await _diagnose_resume(true)
	print("SAME_TICK_COUNTS=%d,%d" % [_passed, _failed])
	quit(int(_failed != 0))


# 音を出さず、作者の通常プロフィールには登録や保存を書かない。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join("profile-1115-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("同刻イベント試験の専用プロフィールを用意できませんでした。")
		quit(1)
		return
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		OS.set_environment(key, profile)
	var total := 0
	for phase: String in ["capture", "resume"]:
		var output := []
		var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--max-fps", "120",
			"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--",
			PROFILE_ARG + Marshalls.utf8_to_base64(profile), phase], output, true)
		var log := "".join(output)
		print(log.strip_edges())
		var counts := RegEx.create_from_string("SAME_TICK_COUNTS=([0-9]+),([0-9]+)").search(log)
		if status != 0 or counts == null or counts.get_string(2) != "0" or "SCRIPT ERROR" in log or "\nERROR:" in log:
			push_error("同じ刻みのイベントの保存・再開が確認できませんでした。段階 " + phase)
			quit(1)
			return
		total += int(counts.get_string(1))
	print("同じ戦闘刻みの保存と再開　成功 %d、失敗 0" % total)
	quit(0)


func _diagnose_capture() -> void:
	if not _check(_install_fixture(null), "同じ刻みに成立する統合試料を書き出す") or not await _register_fixture():
		return
	var game := await _registered_title()
	if not _check(game != null and _bridge.game_profile == _game_id and not FileAccess.file_exists(_bridge.save_path(0))
		and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_blue"),
		"移設登録した作品の通常タイトルで、専用の空の枠から評議会を開始"):
		return
	var story: Control = game._story_view
	if not _check(story != null, "通常の冒頭演出"):
		return
	if not _check(_press(story, "戦略地図へ"), "出撃できる戦略状態"):
		return
	if not _check(game.core.bases.workshop_city.owner != "blue" and _victory_log_count(game) == 0
		and game.core.persons.pilot.exp == 0 and game.core.persons.escort.exp == 0,
		"出撃前は未占領、両隊の経験値と勝利記録はゼロ"):
		return
	var attack: Dictionary = game.core.make_attack(["pilot", RESERVE], "workshop_city")
	if not _check(not attack.is_empty(), "隊長と予備隊が選べる"):
		return
	attack.seed = 41902
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘選択"):
		return
	var battle := await _wait_for_scene("res://scenes/main.tscn")
	if not _check(battle != null and String(_bridge.battle_request.stage.map).begins_with(ProjectSettings.globalize_path(REGISTERED_DIR)),
		"移設先の同梱地図で通常の戦闘画面へ移る"):
		return
	battle.set_process(false)
	var sim = battle.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var first_size: int = sim.n
	if not _check(ClassDB.class_has_method("BattleNative", "deploy_reserve") and sim.battle_person_state(RESERVE) == "absent"
		and sim.map.object_by_event_name("試験の橋").id == "bridge_wood" and not _world(sim).hold,
		"崩落前・予備隊は未登場・対象部隊の台本待機なし"):
		return
	for attempt in 12:
		battle._process(sim.dt)
		if battle.gimmick_view.dialogue_active():
			break
	var view = battle.gimmick_view
	if not _check(view.dialogue_active() and sim.tick == TRIGGER_TICK, "同じ戦闘刻みの最初の会話で停止"):
		print("観測された刻み ", sim.tick, " 台本 ", _program_starts(sim))
		return
	battle._process(0.6)
	var world := _world(sim)
	var reserve_squad: int = world.reserve_squad
	if not _check(world.bridge == "bridge_debris" and world.signals == [SIGNAL_ID] and reserve_squad >= 0 and world.hold
		and world.bridge_pending == 0 and not world.signal_pending
		and sim.n == first_size + sim.squad_members[reserve_squad].size()
		and _program_starts(sim) == [TRIGGER_TICK, TRIGGER_TICK, TRIGGER_TICK],
		"同じ刻みで橋崩落・合図・増援が一度起き、最後の待機指示も成立"):
		print("観測された刻み ", sim.tick, " 台本 ", _program_starts(sim), " 世界 ", world)
		return
	_check(_front_with_dialogue(view), "通常戦闘で最初の会話と手前やられが同刻に共存し、戦闘時計の位置に留まる")
	var state: Dictionary = view.dialogue_state()
	if not _check(view._dialogue.track.shot.tracks[0].id == "dialogue_a" and state.clock.waiting and view._dialogue_continue.visible,
		"一つ目の台詞がクリック待ち"):
		return
	var checkpoint: PackedByteArray = sim.capture_checkpoint()
	_key(KEY_F5)
	await process_frame
	var path: String = _bridge.save_path(0)
	var saved: Dictionary = Loader.load_json(path)
	var active: Dictionary = saved.get("active_battle", {})
	var saved_dialogue: Dictionary = active.get("view", {}).get("dialogue", {})
	var saved_clock: Dictionary = saved_dialogue.get("clock", {})
	_check(int(active.get("tick", -1)) == TRIGGER_TICK and saved_dialogue.get("id") == state.id
		and saved.get("game_profile") == _game_id and path.begins_with("user://game_saves/" + _game_id + "/")
		and saved_clock.get("waiting") == true and is_equal_approx(float(saved_clock.get("t", -1.0)), state.clock.t)
		and is_equal_approx(float(saved_clock.get("e", -1.0)), state.clock.e)
		and not checkpoint.is_empty() and Marshalls.base64_to_raw(String(active.get("checkpoint", ""))) == checkpoint,
		"実F5が同じ刻み・クリック待ち・戦闘状態をクイック枠へ保存")
	print("F5: tick=", sim.tick, " dialogue=", state, " world=", world, " path=", path, " save_problem=", _bridge.save_problem)


func _diagnose_resume(use_ctrl: bool) -> void:
	var game := await _registered_title()
	if game == null:
		return
	var path: String = _bridge.save_path(0)
	var untouched := FileAccess.get_file_as_bytes(path)
	var saved: Dictionary = Loader.load_json(path)
	if not _check(not untouched.is_empty() and saved.get("game_profile") == _game_id and saved.has("active_battle"),
		"別プロセスで作った登録作品専用のF5枠を確認する"):
		return
	var active: Dictionary = saved.active_battle
	if not _check(_bridge.core == null and _press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
		"通常タイトルの続きからでF5枠を選ぶ"):
		return
	var battle := await _wait_for_scene("res://scenes/main.tscn")
	if not _check(battle != null, "別プロセスが通常戦闘へ切り替わる"):
		return
	battle.set_process(false)
	var sim = battle.sim
	var view = battle.gimmick_view
	var world := _world(sim)
	var state: Dictionary = view.dialogue_state()
	if not _check(sim.tick == TRIGGER_TICK and state.id == active.view.dialogue.id and state.clock.waiting and view._dialogue_continue.visible
		and state.clock.t == active.view.dialogue.clock.t and state.clock.e >= active.view.dialogue.clock.e
		and sim.capture_checkpoint() == Marshalls.base64_to_raw(String(active.checkpoint))
		and world.bridge == "bridge_debris" and world.signals == [SIGNAL_ID] and world.reserve_squad >= 0 and world.hold
		and world.bridge_pending == 0 and not world.signal_pending
		and FileAccess.get_file_as_bytes(path) == untouched,
		"同じ会話の待ち・橋・増援・部隊待機を復元し、元ファイルは保持"):
		print("再開: tick=", sim.tick, " dialogue=", state, " world=", world)
		return
	battle._process(0.2)
	_check(sim.tick == TRIGGER_TICK and _world(sim) == world, "待ち中は戦闘の刻みも世界の変化も進まない")
	_check(_front_with_dialogue(view), "F5から戻っても最初の会話と手前やられが共存する")
	if use_ctrl:
		_set_test_ctrl(true)
		var held := Input.is_key_pressed(KEY_CTRL)
		battle._process(0.8)
		_set_test_ctrl(false)
		_check(held and not Input.is_key_pressed(KEY_CTRL), "Godotの入力にCtrlの押下と解除が届く")
	else:
		_key(KEY_ENTER)
		battle._process(0.8)
	var key_name := "Ctrl" if use_ctrl else "Enter"
	_check(not view.dialogue_active() and sim.tick == TRIGGER_TICK, "%sで最初の会話だけ終える" % key_name)
	battle._process(0.5)
	if not _check(view.dialogue_active() and view._dialogue.track.shot.tracks[0].id == "dialogue_b" and view.dialogue_state().clock.waiting
		and sim.tick == TRIGGER_TICK and _world(sim) == world, "同刻の二つ目の会話に順に移る"):
		print("二つ目: tick=", sim.tick, " dialogue=", view.dialogue_state(), " world=", _world(sim))
		return
	_check(_front_with_dialogue(view), "同刻の二つ目の会話でも手前やられは同じ位置のまま残る")
	var second_id: String = view.dialogue_state().id
	_key(KEY_ENTER)
	battle._process(0.8)
	for attempt in 5:
		battle._process(sim.dt)
	_check(sim.tick > TRIGGER_TICK and not view.dialogue_active() and view.dialogue_state().completed == [active.view.dialogue.id, second_id]
		and _world(sim) == world and _program_starts(sim) == [TRIGGER_TICK, TRIGGER_TICK, TRIGGER_TICK]
		and FileAccess.get_file_as_bytes(path) == untouched, "会話が順に一度だけ完了、橋・合図・人員に重複なし")
	var front := _front(view)
	var seconds := front.seconds if front != null else -1.0
	_check(front != null and front.visible and is_equal_approx(seconds, (sim.tick - TRIGGER_TICK) * sim.dt),
		"両会話の完了後は手前やられが戦闘の刻みと同時に進み、一時停止を起こさない")
	var result := {"tick": sim.tick, "dialogue": view.dialogue_state(), "world": _world(sim),
		"starts": _program_starts(sim), "front_seconds": seconds}
	if use_ctrl:
		_check(result == _normal_result, "同じF5枠のEnter送りとCtrl送りで停止順・最終戦闘刻み・世界状態が一致")
	else:
		_normal_result = result
	print("再開完了 ", key_name, " ", result)
	if use_ctrl:
		await _finish_and_reload(battle, path)


func _finish_and_reload(battle: Node, path: String) -> void:
	var sim = battle.sim
	var outcome := _outcome()
	var timeout_case := outcome == "timeout"
	var withdrew := outcome == "retreat"
	var won := outcome == "win"
	if not withdrew:
		for step in range(sim.time_limit_ticks() + 1):
			if sim.winner != -1:
				break
			battle._process(sim.dt)
	var wanted: int = {"win": 0, "lose": 1, "timeout": BattleDeadline.TIMEOUT_WINNER, "retreat": -1}[outcome]
	if not _check(sim.tick > TRIGGER_TICK and sim.battle_signals() == [SIGNAL_ID] and sim.winner == wanted,
			"意図した決着まで同じ崩落の合図を保つ"):
		print("BATTLE_END=", sim.tick, ",", sim.winner, ",", sim.battle_signals())
		return
	var verdict: String = {"win": "勝利", "lose": "敗北", "timeout": "守り側の勝ち", "retreat": "退却して戦略画面へ"}[outcome]
	var displayed: bool = not battle.end_label.visible and verdict in battle.hud.text if withdrew \
		else battle.end_label.visible and verdict in battle.end_label.text
	if not _check(displayed, "決着の表示または戦闘中の手動撤退の案内を確認"):
		return
	if timeout_case and not _check(sim.native_tick == sim.time_limit_ticks() and sim.remaining_seconds() == 0
			and sim.time_limit_ticks() == TIMEOUT_SECONDS * sim.rate(), "設定した制限まで実戦を進めた"):
		return
	if outcome == "lose":
		var reserve: int = _world(sim).reserve_squad
		var evacuation: PackedInt32Array = sim.squad_withdrawal(reserve)
		if not _check(evacuation.size() >= 2 and evacuation[1] > 0,
				"敗北までに台本が到着済みの増援を生存兵と共に退かせた"):
			return
	var attack: Dictionary = _bridge.battle_request.attack
	var survivors := _living_troops(sim, _bridge.battle_request.stage._owners, [HOLD_PERSON, RESERVE, "keeper"])
	if not won and not _check(survivors.size() == 3 and survivors[RESERVE] > 0,
			"両陣営と到着済み増援の帰還兵を戦場で数える"):
		return
	_key(KEY_ENTER)
	var game := await _wait_for_scene("res://scenes/strategy.tscn")
	if not _check(game != null, "Enterで戦果画面へ戻る"):
		return
	var saved: Dictionary = Loader.load_json(path)
	var saved_story: Dictionary = saved.get("story", {})
	if not _check(game.core.last_battle_facts.get("battle_signals") == [SIGNAL_ID]
		and game.core.story.get("battle_won") == won and not saved.has("active_battle")
		and saved_story.get("battle_won") == won
		and saved_story.get("battle_withdrew", false) == withdrew
		and saved_story.get("battle_timed_out", false) == timeout_case
		and saved_story.get("battle_signals") == [SIGNAL_ID]
		and _bridge.battle_request.is_empty() and _bridge.battle_result.is_empty(),
		"同じF5枠に決着と橋の合図が保存され、戦闘用の受け渡しを消費する"):
		return
	var expected := _strategic_state(game)
	if not won:
		if not _check(game.core.last_battle_facts.get("battle_timed_out") == timeout_case
				and game.core.last_battle_facts.get("battle_withdrawn") == withdrew
				and expected.owner == attack.defender and expected.victories == 0
				and expected.timeouts == int(timeout_case) and expected.losses == int(not timeout_case)
				and expected.people.pilot == [attack.from, survivors[HOLD_PERSON], 0, 1, true]
				and expected.people[RESERVE] == [attack.from, survivors[RESERVE], 0, 1, true]
				and expected.people.keeper.slice(0, 4) == [attack.to, survivors.keeper, 1, 1],
				"攻め側は出撃元に帰り、守り側の領有と成長を保ち、決着を一度記録する"):
			print("RESULT_STATE=", expected, " survivors=", survivors, " attack_from=", attack.from)
			return
	elif not _check(expected.owner == "blue" and expected.people.pilot == ["workshop_city", 0, 1, 1, true]
			and expected.people[RESERVE] == ["workshop_city", 12, 1, 1, true] and expected.victories == 1,
			"戦果で占領と両隊の経験値を一度反映する"):
		return
	print("CAMPAIGN_STATE=", expected)
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦果を閉じる"):
		return
	if not await _check_ending(game, "戦果の後"):
		return
	expected.money[0] += 37
	if not _check(_strategic_state(game) == expected, "橋の分岐で復旧費37金だけを一度記録する"):
		return
	var result_bytes := FileAccess.get_file_as_bytes(path)
	for attempt in 2:
		game = await _reload_chapter()
		if game == null or not await _check_ending(game, "戦果に更新された枠の再開"):
			return
		if not _check(_strategic_state(game) == expected and FileAccess.get_file_as_bytes(path) == result_bytes
				and not game.core.story.has("battle_timed_out") and not game.core.story.has("battle_won")
				and not game.core.story.has("battle_withdrew"),
			"適用済みの戦果を開き直しても章の戦果は一度ずつ %d" % (attempt + 1)):
			return
	if not _check(saved_story.get("node") == "siege", "更新前の戦果枠は戦闘ノードを指す"):
		return
	_key(KEY_F5)
	await process_frame
	var dialogue_save: Dictionary = Loader.load_json(path)
	var saved_bytes := FileAccess.get_file_as_bytes(path)
	if not _check(dialogue_save.get("story", {}).get("node") == _outcome() + "_ledger" and saved_bytes != result_bytes,
			"復旧費の会話中のF5で戦果枠を新しい位置に更新する"):
		return
	game = await _reload_chapter()
	if game == null or not await _check_ending(game, "会話中にF5した枠の再開"):
		return
	_check(_strategic_state(game) == expected and FileAccess.get_file_as_bytes(path) == saved_bytes,
		"会話中のF5から再開しても復旧費・領有・人員・成長を再適用しない")
	var story: Control = game._story_view
	_check(_press(story, "次へ") and story.flow.current_id == _outcome() + "_broken", "復旧費の会話から崩落側の結末に進む")


func _reload_chapter() -> Node:
	var game := await _registered_title()
	return game if _check(game != null and _press_named(game, "GameMenuContinue")
		and _press(game.dialog, "すばやく 0", true), "通常タイトルで同じ枠を開く") else null


func _strategic_state(game: Node) -> Dictionary:
	var people := {}
	for id: String in [HOLD_PERSON, RESERVE, "keeper"]:
		var person: Dictionary = game.core.persons[id]
		people[id] = [person.base, person.troops, person.get("exp"), person.get("level"), person.acted]
	return {"people": people, "owner": game.core.bases.workshop_city.owner,
		"money": [game.core.faction("blue").money, game.core.faction("wild").money],
		"victories": _victory_log_count(game), "timeouts": game.core.log_lines.count(
			"%s は時間切れで %s から引き上げた" % [game.core.faction_name("blue"), game.core.bases.workshop_city.name]),
		"losses": game.core.log_lines.count("%s は %s の守りを破れなかった" %
			[game.core.faction_name("blue"), game.core.bases.workshop_city.name])}


# 戦果の帰還兵数は、画面遷移前に実戦の各部隊から数える。
func _living_troops(sim, owners: Array, people: Array) -> Dictionary:
	var counts := {}
	for person: String in people:
		var slot := owners.find(person)
		if slot < 0 or slot >= sim.stage_squad_ids.size():
			continue
		var squad: int = sim.stage_squad_ids[slot]
		if squad < 0:
			continue
		var leaving: PackedInt32Array = sim.squad_withdrawal(squad)
		if not leaving.is_empty():
			counts[person] = leaving[1]
			continue
		var count := 0
		for unit: int in sim.squad_members[squad].slice(1):
			count += int(sim.alive[unit])
		counts[person] = count
	return counts


func _victory_log_count(game: Node) -> int:
	var entry := "%s が %s を攻め落とした" % [game.core.faction_name("blue"), game.core.bases.workshop_city.name]
	return game.core.log_lines.count(entry)


func _check_ending(game: Node, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if story != null and story.flow.current_id != _outcome() + "_ledger":
		print("ENDING_NODE=", story.flow.current_id)
	return _check(story != null and story.flow.current_id == _outcome() + "_ledger",
		label + "に同じ崩落の合図で正しい章へ進む")


# 物理デバイスを操作せず、本体が参照するGodotの入力状態に押下を渡す。
func _set_test_ctrl(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_CTRL
	event.physical_keycode = KEY_CTRL
	event.ctrl_pressed = pressed
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _front(view) -> FrontCanvas:
	for cue: Dictionary in view._cutscene_cues:
		var track: Dictionary = view._items[cue.index].tr
		if track.get("shot_name", "") == "手前やられ":
			return view._cutscene_overlays.get(cue.index)
	return null


func _front_with_dialogue(view) -> bool:
	var front := _front(view)
	var dialogue: FrontCanvas = view._dialogue_canvas
	return front != null and front.visible and dialogue != null and dialogue.visible \
		and front.get_parent() == dialogue.get_parent() and dialogue.z_index > front.z_index \
		and is_zero_approx(front.seconds) and not front._pose.get("portraits", []).is_empty()


func _program_starts(sim) -> Array:
	var result: Array = []
	for row: Dictionary in sim.gimmicks.gimmicks:
		if row.data.get("name") in ["会話一", "橋と増援", "会話二"]:
			result.append(row.start)
	return result


func _world(sim) -> Dictionary:
	var squads: Array = sim._battle_person_slots.get(HOLD_PERSON, [])
	var holds: bool = squads.size() == 1 and sim.scripted_squad_holds.has(squads[0])
	return {"hold": holds, "bridge": sim.map.object_by_event_name("試験の橋").get("id", ""),
		"signals": sim.battle_signals(), "reserve_squad": sim._arrived_reserves.get(RESERVE, -1),
		"bridge_pending": sim.gimmicks._object_changes.size(), "signal_pending": sim.gimmicks._result_signals.has(SIGNAL_ID),
		"units": sim.n}



# 固定した合戦の台本に、作者画面で書き出した帯を組み込む。
func _install_fixture(_game: Node) -> bool:
	var map_doc := Map.blank_dict(16, 12)
	for y in 12:
		map_doc.height[y] = "40".repeat(16)
	map_doc.objects = [{"id": "bridge_wood", "x": 13, "y": 10, "event_name": "試験の橋"}]
	map_doc.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	map_doc.areas = {"同じ区域": [[1, 2], [15, 12]], "予備隊の位置": [[3, 9], [5, 11]]}
	var trigger := {"area": "同じ区域", "lua": "return battle_tick() >= %d" % TRIGGER_TICK}
	map_doc.gimmicks = ["dialogue_a", "world", "dialogue_b"]
	map_doc.gimmick_scripts = {
		"dialogue_a": {"name": "会話一", "start": {"type": "time", "t": 0}, "trigger": trigger,
			"tracks": [{"type": "cutscene", "at": 0.0, "pause_battle": true, "overlap": true, "shot": SHOT_A}]},
		"world": {"name": "橋と増援", "start": {"type": "time", "t": 0}, "trigger": trigger, "tracks": [
			{"type": "object_change", "at": 0.0, "object": "試験の橋", "from": "bridge_wood", "to": "bridge_debris",
				"result_signal": SIGNAL_ID},
			{"type": "person_arrival", "at": 0.0, "person": RESERVE, "area": "予備隊の位置"},
			{"type": "person_arrival", "at": 0.0, "person": RESERVE, "area": "予備隊の位置"}]},
		"dialogue_b": {"name": "会話二", "start": {"type": "time", "t": 0}, "trigger": trigger,
			"tracks": [{"type": "cutscene", "at": 0.0, "pause_battle": true, "overlap": true, "shot": SHOT_B}]},
	}
	var fixture: Dictionary = Loader.load_json(FRONT_SAMPLE)
	var front: Dictionary = fixture.tracks[0].duplicate(true)
	map_doc.gimmick_scripts.world.tracks.append(front)
	if _outcome() == "lose":
		map_doc.gimmick_scripts.world.tracks.append({"type": "person_withdraw", "at": 0.35, "person": RESERVE})
	var authored: Dictionary = Loader.load_json(_authored_hold_map)
	var programs: Array = authored.get("gimmick_scripts", {}).values()
	if programs.size() != 1 or programs[0].tracks.size() != 2:
		return false
	var source_bands: Array = programs[0].tracks
	if not _check(source_bands[0].hold == false and source_bands[1].hold == true,
		"作者画面の書出し地図から解除→待機の帯を取得"):
		return false
	for original: Dictionary in source_bands:
		var band := original.duplicate(true)
		band.at = 0.0 # 同じ区域の開始条件が6刻み目なので、帯は台本の開始に合わせる。
		map_doc.gimmick_scripts.world.tracks.append(band)
	for id: String in ["dialogue_a", "dialogue_b"]:
		map_doc.gimmick_scripts[id].tracks[0].cutscene_order = 0
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map_doc))
	file.close()
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var outcome := _outcome()
	for base: Dictionary in scenario.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(FIXTURE)}
			base.battle_time_limit_sec = {"win": 4, "lose": 14, "timeout": TIMEOUT_SECONDS, "retreat": 4}[outcome]
	var event_nodes: Array = [
		{"id": "siege", "kind": "battle", "base": "workshop_city", "win": "win_signal", "lose": "lose_signal",
			"timeout": "timeout_signal", "retreat": "retreat_signal"},
		{"id": "intact", "kind": "end", "text": "橋は残っている。"},
	]
	for kind: String in ["win", "lose", "timeout", "retreat"]:
		var label: String = {"win": "勝利", "lose": "敗北", "timeout": "時間切れ", "retreat": "撤退"}[kind]
		event_nodes.append_array([
			{"id": kind + "_signal", "kind": "branch", "lua": 'return battle_signal("%s")' % SIGNAL_ID,
				"yes": kind + "_grant", "no": "intact"},
			{"id": kind + "_grant", "kind": "lua_effect", "lua": "add_faction_money('blue', 37)", "next": kind + "_ledger"},
			{"id": kind + "_ledger", "kind": "dialogue", "speaker": "隊長", "text": label + "後の復旧費37金を記録した。",
				"next": kind + "_broken"},
			{"id": kind + "_broken", "kind": "end", "text": label + "。橋は崩れ、予備隊は帰還した。"},
		])
	scenario.events = [{"id": "river_story", "name": "同じ刻みの水路戦", "start": "siege", "nodes": event_nodes}]
	var units: Dictionary = Loader.load_json("res://data/units.json")
	var weak_guard := {"speed": 0.0, "hp": 60, "atk": 0, "def": 0}
	var strong_guard := {"speed": 0.0, "hp": 120, "atk": 90, "def": 0, "range": 12.0,
		"cooldown": 0.5, "homing_shot": {"speed": 2.0, "distance": 14.0}}
	scenario.unit_defs = {
		"checkpoint_archer": units.archer.merged({"speed": 0.0, "range": 10.0, "atk": 32 if outcome == "win" else 0,
			"cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 10.0}}, true),
		"checkpoint_guard": units.archer.merged(strong_guard, true) if outcome == "lose" else units.soldier.merged(weak_guard, true),
	}
	for person: Dictionary in scenario.persons:
		if person.id == "pilot":
			person.leader = "checkpoint_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "checkpoint_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(scenario, {})
	var folder := ProjectSettings.globalize_path(BUNDLE)
	if writer.export_portable(folder) != OK:
		print(writer.problem)
		return false
	return true


# 移設先のgame.jsonを通常ランチャーから登録する。
func _register_fixture() -> bool:
	var authored := ProjectSettings.globalize_path(BUNDLE.path_join(SCENARIO_FILE))
	var packaged := Catalog.Portable.export_game(_folder, {"name": "同じ刻みの水路戦", "factions": [
			{"id": "blue", "name": "渡し場の評議会", "kind": "faction"}],
		"scenarios": [{"id": "same_tick", "name": "同じ刻みの水路戦", "source": authored, "factions": {"blue": "blue"}}]})
	if not _check(packaged.problem.is_empty(), "統合した戦場を通常登録用に書き出す"):
		print(packaged.problem)
		return false
	var moved := ProjectSettings.globalize_path(REGISTERED_DIR).trim_suffix("/")
	if not _check(DirAccess.rename_absolute(String(packaged.path).get_base_dir(), moved) == OK
		and DirAccess.rename_absolute(_folder, _folder + ".offline") == OK, "移設して元の制作作品を外す"):
		return false
	var manifest := moved.path_join("game.json")
	_game_id = String(Loader.load_json(manifest).get("id", ""))
	change_scene_to_file("res://scenes/game_launcher.tscn")
	var launcher := await _wait_for_scene("res://scenes/game_launcher.tscn")
	if not _check(launcher != null and not _game_id.is_empty() and Catalog.game(_game_id).is_empty()
		and _press_named(launcher, "RegisterExistingGame"), "移設先で未登録の作品の登録窓を開く"):
		return false
	var file := _last_file(launcher)
	if not _check(file != null, "移設したgame.jsonを選ぶ窓を開く"):
		return false
	file.file_selected.emit(manifest)
	return _check(Catalog.game(_game_id).get("manifest_path") == manifest, "移設した作品をゲーム一覧へ登録する")


# 通常ランチャーから同じ登録作品のタイトルを起動する。
func _registered_title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/game_launcher.tscn")
	var launcher := await _wait_for_scene("res://scenes/game_launcher.tscn")
	if not _check(launcher != null and _press_named(launcher, "GameSelect_" + _game_id)
		and _press_named(launcher, "LaunchSelectedGame"), "通常ランチャーから同じ登録作品を起動する"):
		return null
	var title := await _wait_for_scene("res://scenes/strategy.tscn")
	return title if _check(title != null and _bridge.game_profile == _game_id,
		"ランチャーから登録作品の通常タイトルに移る") else null


# 場面遷移が失敗しても無期限に試験を待たせない。
func _wait_for_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path:
			return current_scene
		await process_frame
	return null


# 名前付きボタンを見つけて作者・通常プレイと同じ押下を渡す。
func _press_named(parent: Node, control: String) -> bool:
	var button := parent.find_child(control, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


# 作者画面から解除・待機の二帯を作り、作業地図を再読込して書き出す。
func _author_order(flags: Array[bool], fixture: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	var editor := await _wait_for_scene("res://scenes/editor.tscn")
	if not _check(editor != null, "作者の地図エディターを開く"):
		return ""
	for frame in 3:
		await process_frame
	var map_doc := Map.blank_dict(16, 12)
	map_doc.name = "待機・解除の順序"
	map_doc.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	editor._open_dict(map_doc)
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.seek(BAND_TIME)
	var popup: PopupMenu = tool._add_track.get_popup()
	var hold_id := -1
	for i in popup.item_count:
		if popup.get_item_text(i).begins_with("部隊の待機・解除"):
			hold_id = popup.get_item_id(i)
			break
	if not _check(hold_id >= 0, "作者画面に部隊の待機・解除の帯がある"):
		return ""
	for hold: bool in flags:
		popup.id_pressed.emit(hold_id)
		var person := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
		var option := tool._props.find_child("GimmickTrack_hold", true, false) as CheckBox
		if not _check(person != null and option != null, "作者画面で対象人材と待機の有無を指定できる"):
			return ""
		person.text = HOLD_PERSON
		person.text_submitted.emit(HOLD_PERSON)
		option.button_pressed = hold
	if not _check(_band_order(tool.tracks(), flags), "指定した順に同時刻の帯を追加できる"):
		return ""
	var folder := "user://order-" + fixture
	DirAccess.make_dir_recursive_absolute(folder)
	var saved := folder.path_join("conflict.work.json")
	var exported := folder.path_join("conflict.json")
	if not _check(editor._save(saved), "作業地図に同刻の競合する二本を保存"):
		return ""
	editor.close_tab(editor.doc_i, true)
	if not _check(editor.open_tab(saved) >= 0 and editor.gimmick_docs.size() == 1
		and _band_order(editor.gimmick_docs[0].data.tracks, flags), "タブを閉じて開き直しても帯の順序を維持"):
		return ""
	if not _check(editor._export_map(exported), "開き直した順序で通常戦闘用の地図を書き出す"):
		return ""
	return ProjectSettings.globalize_path(exported)


func _band_order(tracks: Array, flags: Array[bool]) -> bool:
	if tracks.size() != flags.size():
		return false
	for i in tracks.size():
		if tracks[i].get("type") != "person_hold" or tracks[i].get("person") != HOLD_PERSON \
			or tracks[i].get("hold") != flags[i] or not is_equal_approx(float(tracks[i].at), BAND_TIME):
			return false
	return true
