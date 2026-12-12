# 区域条件が成立した後、雨と合図の開始までの残り時間を通常のF5保存で保つ。
extends "res://tests/check_issue_801_area_battle_branch.gd"

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const LAUNCHER_SCENE := "res://scenes/game_launcher.tscn"
const PROFILE_PREFIX := "vahren-area-delay-"
const RECEIPT := "user://area-delay-receipt.json"
const SIGNAL_NAME := "AREA_SIGNAL"
const BEFORE_SAVE_TICKS := 5
var _game_id := ""


# 作成と再開は別プロセスで行い、通常のユーザー設定には触れない。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 2 or args[0] not in ["save", "resume"] or not _isolated_profile(args[1]):
			push_error("区域条件の再開試験には専用プロフィールが必要です。")
			quit(1)
			return
		root.size = Vector2i(1920, 1080)
		if args[0] == "save":
			await _save_phase()
		else:
			await _resume_phase()
		print("AREA_DELAY_COUNTS=%d,%d" % [passed, failed])
		quit(int(failed != 0))
		return
	var profile := OS.get_temp_dir().path_join(PROFILE_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("専用プロフィールを作れません。")
		quit(1)
		return
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		OS.set_environment(key, profile)
	for phase: String in ["save", "resume"]:
		if not _run_child(phase, profile):
			failed += 1
			break
	print("区域条件の発動待ちと再開 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 子プロセスが本当に試験専用の保存先を開いたことを確認する。
func _isolated_profile(encoded: String) -> bool:
	var expected := Marshalls.base64_to_utf8(encoded).replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	return expected.get_file().begins_with(PROFILE_PREFIX) and actual.to_lower().begins_with(expected.to_lower() + "/")


# 子プロセスの結果を照合し、失敗した場合だけ詳細ログを出す。
func _run_child(phase: String, profile: String) -> bool:
	var output := []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--max-fps", "120",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
		"--quit-after", "8000", "--", phase, Marshalls.utf8_to_base64(profile)], output, true)
	var log := "".join(output)
	var counts := RegEx.create_from_string("AREA_DELAY_COUNTS=([0-9]+),([0-9]+)").search(log)
	if status != 0 or counts == null or counts.get_string(2) != "0" or "\nERROR:" in log or "SCRIPT ERROR" in log:
		print(log.strip_edges())
		return false
	passed += counts.get_string(1).to_int()
	return true


# 作者の地図を移設し、保存なしの対照を終えてから予約途中のF5枠を作る。
func _save_phase() -> void:
	if not (await _author_condition() and await _register_game()):
		return
	var control := await _begin_mission()
	if control.is_empty():
		return
	var without := await _finish(control.battle, control.schedule)
	if without.is_empty():
		return
	var held := await _begin_mission()
	if held.is_empty():
		return
	var battle: Node = held.battle
	var sim = battle.sim
	for step in BEFORE_SAVE_TICKS:
		battle._process(sim.dt)
	var expected_start: int = held.schedule
	var tick: int = sim.tick
	var bridge := root.get_node("Bridge")
	var slot: String = bridge.save_path(0)
	if not _check(_next_start(battle) == expected_start and tick == held.arrival + 1 + BEFORE_SAVE_TICKS
			and bridge.game_profile == _game_id and slot.begins_with("user://game_saves/" + _game_id + "/")
			and not FileAccess.file_exists(slot), "合図と雨が始まる10刻み前に登録作品の空の枠を使う"):
		return
	_key(KEY_F5)
	await process_frame
	var saved: Dictionary = Data.load_json(slot)
	var active: Dictionary = saved.get("active_battle", {})
	if not _check(saved.get("game_profile") == _game_id and int(active.get("tick", -1)) == tick
			and not String(active.get("checkpoint", "")).is_empty(),
			"実F5で発動待ち中の戦闘枠を保存する " + bridge.save_problem):
		return
	_check(_write(RECEIPT, {"game_id": _game_id, "tick": tick, "schedule": expected_start,
		"sha": FileAccess.get_sha256(slot), "without_save": without}), "独立した対照の結果と保存枠を別起動へ渡す")


# 通常タイトルの「続きから」が同じ発動予約を復元する。
func _resume_phase() -> void:
	var receipt: Dictionary = Data.load_json(RECEIPT)
	_game_id = receipt.get("game_id", "")
	if not _check(not _game_id.is_empty() and not Catalog.game(_game_id).is_empty(), "別起動で移設作品の登録を読む"):
		return
	var game := await _registered_title()
	var bridge := root.get_node("Bridge")
	var slot: String = bridge.save_path(0)
	var active: Dictionary = Data.load_json(slot).get("active_battle", {})
	if not _check(game != null and _button(game, "GameMenuContinue") and _quick_slot(game.dialog),
			"通常タイトルの続きからF5枠を読み込む " + bridge.load_problem):
		return
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null, "登録作品の通常戦闘を開き直す"):
		return
	var state := {"paused": battle.paused, "tick": int(battle.sim.tick), "area": _area_count(battle.sim),
		"start": _next_start(battle), "checkpoint_matches":
			battle.sim.capture_checkpoint() == Marshalls.base64_to_raw(String(active.get("checkpoint", ""))),
		"slot_matches": bridge.game_profile == _game_id and FileAccess.get_sha256(slot) == receipt.sha}
	if not _check(state.paused and state.tick == int(receipt.tick) and state.area == 4 and state.start == int(receipt.schedule)
			and state.checkpoint_matches and state.slot_matches, "同じ4人・刻み・発動予約を凍結状態で復元する"):
		print("AREA_RESTORED=", state, " expected tick=", receipt.tick, " and start=", receipt.schedule,
			" active=", battle.sim.gimmicks.gimmicks.size(), " pending=", battle.sim.gimmicks._pending.size(),
			" signals=", battle.sim.battle_signals(), " rain=", _rain(battle))
		return
	battle.set_process(false)
	_key(KEY_SPACE)
	if not _check(not battle.paused, "Spaceで保存した戦闘を通常操作から続ける"):
		return
	var resumed := await _finish(battle, int(receipt.schedule))
	var comparable: Variant = JSON.parse_string(JSON.stringify(resumed))
	_check(not resumed.is_empty() and comparable == receipt.without_save,
		"保存なしと再開後で雨の開始刻み・合図・時間切れの戦果・章の結末が一致する")


# 既存の作者画面で作った地図を同梱し、元の地図を外したゲームを登録する。
func _register_game() -> bool:
	var folder := ProjectSettings.globalize_path("user://area-delay-" + run_id)
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "試験作品のフォルダーを用意する"):
		return false
	var original := folder.path_join("作品.json")
	var doc := _area_scenario(ProjectSettings.globalize_path(game_path))
	doc.name = "区域の約束"
	if not _check(_write(original, doc), "作者の区域台本と章の行き先を作品として保存する"):
		return false
	var pack := Catalog.Portable.export_game(folder, {"name": doc.name,
		"factions": [{"id": "blue", "name": "西の渡し場", "kind": "faction"}],
		"scenarios": [{"id": "area", "name": doc.name, "source": original, "factions": {"blue": "blue"}}]})
	if not _check(pack.problem.is_empty(), "通常ゲーム用に地図と章を書き出す " + String(pack.problem)):
		return false
	var moved := folder.path_join("移設先")
	if not _check(DirAccess.rename_absolute(String(pack.path).get_base_dir(), moved) == OK
			and DirAccess.rename_absolute(original, original + ".offline") == OK
			and DirAccess.rename_absolute(ProjectSettings.globalize_path(game_path), ProjectSettings.globalize_path(game_path + ".offline")) == OK, "配布先を移し、元の作品と地図を外す"):
		return false
	var manifest := moved.path_join("game.json")
	_game_id = String(Data.load_json(manifest).get("id", ""))
	var launcher := await _launcher()
	if not _check(not _game_id.is_empty() and launcher != null and _button(launcher, "RegisterExistingGame"),
			"ゲーム選択から移設した作品を登録する"):
		return false
	var picker: FileDialog
	for dialog: FileDialog in launcher.find_children("*", "FileDialog", true, false):
		if dialog.visible:
			picker = dialog
			break
	if not _check(picker != null and picker.visible, "登録用ファイル選択が開く"):
		return false
	picker.file_selected.emit(manifest)
	return _check(Catalog.game(_game_id).get("manifest_path") == manifest, "移設先の同梱版を登録した")


# 配布後の通常戦闘で、予約される1刻みまで実際に部隊を移動する。
func _begin_mission() -> Dictionary:
	var game := await _registered_title()
	if not _check(game != null and _button(game, "GameMenuNew") and _button(game, "GameFaction_blue"),
			"登録作品の通常タイトルから出撃する"):
		return {}
	var entered := await _enter_area_battle(game, "移設した区域")
	if entered.is_empty():
		return {}
	var battle: Node = entered.battle
	var bridge := root.get_node("Bridge")
	var package := String(Catalog.game(_game_id).manifest_path).get_base_dir()
	if not _check(String(bridge.battle_request.stage.map).begins_with(package + "/"),
			"通常戦闘に移設先の地図を読む"):
		return {}
	var arrival := _send_fourth_to_area(battle, int(entered.fourth))
	if arrival < 0:
		return {}
	battle._process(battle.sim.dt)
	var start := _next_start(battle)
	if not _check(start == arrival + 16 and battle.sim.tick == arrival + 1,
			"4人が入った次の判定で15刻み先の発動が確定する"):
		return {}
	return {"battle": battle, "arrival": arrival, "schedule": start}


# 開始が確定していても、合図と雨がまだない状態だけを観測する。
func _next_start(battle: Node) -> int:
	var sim = battle.sim
	var runner = sim.gimmicks
	var start: int = runner._result_signals.get(SIGNAL_NAME, -1)
	if start <= sim.tick or not sim.battle_signals().is_empty() or not is_zero_approx(_rain(battle)):
		return -1
	var found: Array = runner.gimmicks.filter(func(row: Dictionary) -> bool: return row.data.get("result_signal") == SIGNAL_NAME)
	var still_pending: bool = runner._pending.any(func(row: Dictionary) -> bool: return row.data.get("result_signal") == SIGNAL_NAME)
	return start if found.size() == 1 and found[0].start == start and not still_pending else -1


# 合図の発生を予定刻みと照合して、通常戦果の章まで進む。
func _finish(battle: Node, schedule: int) -> Dictionary:
	var sim = battle.sim
	for step in range(maxi(0, schedule - 1 - int(sim.tick))):
		if sim.winner != -1:
			break
		battle._process(sim.dt)
	if not _check(sim.tick == schedule - 1 and _next_start(battle) == schedule, "開始直前まで雨と合図が出ない"):
		return {}
	battle._process(sim.dt)
	var amount := _rain(battle)
	if not _check(sim.tick == schedule and sim.battle_signals() == [SIGNAL_NAME]
			and is_equal_approx(amount, 0.8) and not sim.gimmicks._result_signals.has(SIGNAL_NAME),
			"予定刻みで雨0.8と章への合図が一度出る"):
		return {}
	for step in range(sim.time_limit_ticks() + 1):
		if sim.winner != -1:
			break
		battle._process(sim.dt)
	if not _check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.battle_signals() == [SIGNAL_NAME]
			and sim.gimmicks.gimmicks.size() == 1, "通常戦闘の時間切れまで同じ合図を一つだけ保つ"):
		return {}
	var result := {"start": schedule, "rain": amount, "end_tick": sim.tick}
	_key(KEY_ENTER)
	var game := await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.get("battle_timed_out")
			and game.core.last_battle_facts.get("battle_signals") == [SIGNAL_NAME], "時間切れと合図を通常戦果へ渡す"):
		return {}
	result.facts = game.core.last_battle_facts.duplicate(true)
	result.owner = game.core.bases.workshop_city.owner
	result.people = {}
	for id: String in ["pilot", "escort"]:
		var person: Dictionary = game.core.persons[id]
		result.people[id] = [person.base, person.troops, person.exp, person.acted]
	if not _check(_press(game.dialog, "閉じる [Esc]"), "通常の戦果画面を閉じる"):
		return {}
	var deadline := Time.get_ticks_msec() + 5000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == "activated" and _displays(story, "区域に到達した。"),
			"章の本文に区域へ到達した結末を表示する"):
		return {}
	result.ending = story.flow.current_id
	return result


# 実戦用ビューの降雨を読み、未表示は0とする。
func _rain(battle: Node) -> float:
	var rain = battle.gimmick_view._weather.get("rain", {}).get("rain")
	return float(rain.amount_ratio) if rain != null and rain.emitting else 0.0


# ゲーム選択を開く。前の戦闘を新しいタイトルへ渡さない。
func _launcher() -> Node:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	bridge.battle_save_id = ""
	return await _wait_for_scene(LAUNCHER_SCENE) if change_scene_to_file(LAUNCHER_SCENE) == OK else null


# 登録した作品そのものを選択する。
func _registered_title() -> Node:
	var launcher := await _launcher()
	if launcher == null or not _button(launcher, "GameSelect_" + _game_id) or not _button(launcher, "LaunchSelectedGame"):
		return null
	return await _wait_for_scene(STRATEGY_SCENE)


# 名前が一致する、操作可能なボタンだけを押す。
func _button(panel: Node, node_name: String) -> bool:
	var button := panel.find_child(node_name, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


# 登録ゲームのクイック枠を選ぶ。
func _quick_slot(panel: Node) -> bool:
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text.begins_with("すばやく 0") and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false


# 作品と照合用の記録を試験専用プロフィールに保存する。
func _write(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true
