# 同じ区域条件を、個別・全体下見、試験戦闘、通常戦闘で確かめる。
extends "res://tests/check_issue_801_area_battle_branch.gd"

const Preview := preload("res://tests/check_issue_801_object_destruction_preview.gd")
const PROFILE_PREFIX := "vahren-area-preview-"
const PROFILE_KEY := "area_preview_profile="
const TRIAL_KEY := "editor_preview="
var _profile_arg := ""


# 試験を分離し、実際の試戦の起動引数を持つ子プロセスを別に動かす。
func _run() -> void:
	var trial := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(PROFILE_KEY):
			_profile_arg = arg
		elif arg.begins_with(TRIAL_KEY):
			trial = true
	if _profile_arg.is_empty() and not trial:
		_run_isolated()
		return
	var expected := Marshalls.base64_to_utf8(_profile_arg.trim_prefix(PROFILE_KEY)).replace("\\", "/")
	var actual := OS.get_user_data_dir().replace("\\", "/")
	if not expected.get_file().begins_with(PROFILE_PREFIX) or not actual.to_lower().begins_with(expected.to_lower() + "/"):
		push_error("区域試験専用のプロフィールを確認できません")
		quit(1)
		return
	if trial:
		await _trial()
		quit(int(failed != 0))
	else:
		await super._run()
	print("AREA_PREVIEW_COUNTS=%d,%d" % [passed, failed])


# 元のプロフィールに触れず、作者と試戦の間でだけ一時地図を共有する。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join(PROFILE_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("区域試験専用のプロフィールを作れません")
		quit(1)
		return
	# このプロセスは試験結果を集計して終了する。設定は起動する子プロセスだけに継承される。
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		OS.set_environment(key, profile)
	_collect_child(PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--",
		PROFILE_KEY + Marshalls.utf8_to_base64(profile)]), "同じ区域条件の受入を完走する")
	print("区域条件の下見と試戦　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 作者画面で保存した同じ地図を開き、試戦を通した後で通常戦闘へ進む。
func _author_condition() -> bool:
	if not await super._author_condition():
		return false
	var editor := Preview.TrialEditor.new()
	editor.files.recent_path = recent_path
	root.add_child(editor)
	await process_frame
	var success := await _preview_and_trial(editor)
	editor.queue_free()
	await process_frame
	return success


# 選んだ台本は個別に再生され、全体下見は区域条件の成立待ちを説明する。
func _preview_and_trial(editor: Preview.TrialEditor) -> bool:
	if not _check(editor._read_tab(save_path, false) >= 0, "作者が保存した区域条件の地図を開く"):
		return false
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var before: Dictionary = editor.map_for_save().duplicate(true)
	var saved_sha := FileAccess.get_sha256(save_path)
	var exported_sha := FileAccess.get_sha256(game_path)
	tool.seek(0.7)
	var rain = tool._gv._weather.get("rain", {}).get("rain")
	_check(tool._preview and not tool.ensemble_preview and tool._preview_runner.gimmicks.size() == 1
		and not tool._preview_runner.gimmicks[0].data.has("trigger") and rain != null
		and rain.emitting and is_equal_approx(rain.amount_ratio, 0.8), "個別下見で雨の演出が再生される")
	var ensemble := editor.find_child("GimmickEnsemblePreview", true, false) as CheckButton
	if not _check(ensemble != null and ensemble.is_visible_in_tree(), "全体下見を選べる"):
		return false
	ensemble.button_pressed = true
	tool.seek(0.8)
	_check(tool.ensemble_preview and tool._preview_runner.gimmicks.is_empty()
		and tool._ensemble_notice.visible and "待機中" in tool._ensemble_notice.text
		and "約束の雨" in tool._ensemble_notice.text, "全体下見では雨を始めず台本名と待機を案内する")
	var started := await _choose_trial_roster(editor)
	if not started:
		return false
	var token := ""
	var args := PackedStringArray()
	for arg: String in editor.launch_args:
		if arg.begins_with(TRIAL_KEY):
			token = arg.trim_prefix(TRIAL_KEY)
		if arg != BATTLE_SCENE:
			args.append(arg)
	if not _check(token.length() == 32 and token.is_valid_hex_number(), "編成画面が試戦を起動する"):
		return false
	var snapshot_path := "user://editor_preview_%s.json" % token
	var snapshot: Dictionary = Data.load_json(snapshot_path)
	var setup: Dictionary = snapshot.get(Data.TEST_BATTLE_SETUP_KEY, {})
	snapshot.erase(Data.TEST_BATTLE_SETUP_KEY)
	var before_serialized: Dictionary = JSON.parse_string(JSON.stringify(before))
	var teams: Array = setup.get("teams", [])
	var extra: Array = setup.get("extra_squads", [])
	_check(snapshot == before_serialized and teams.size() == 2 and teams[0].count == 2
		and extra.size() == 1 and extra[0].count == 0,
		"編成と保存元の区域条件を一時地図へ渡す")
	args.append(_profile_arg)
	var success := _collect_child(args, "試戦で区域に入る3人と4人を照合する")
	_check(not FileAccess.file_exists(snapshot_path), "試戦が一時地図を読み取って消費する")
	_check(tool._preview and tool.ensemble_preview and editor.map_for_save() == before
		and not saved_sha.is_empty() and FileAccess.get_sha256(save_path) == saved_sha
		and not exported_sha.is_empty() and FileAccess.get_sha256(game_path) == exported_sha,
		"試戦の結果が作者の下見・作業地図・書き出した地図に入らない")
	return success


# 先発は隊長と兵2人、追加部隊は隊長だけを通常の編成画面から選ぶ。
func _choose_trial_roster(editor: Preview.TrialEditor) -> bool:
	var menu_bar := editor.find_child("HeightMenuBar", true, false)
	var opened := false
	for item: Node in (menu_bar.get_children() if menu_bar != null else []):
		if item is MenuButton and item.text == "地図" and item.is_visible_in_tree():
			var popup: PopupMenu = item.get_popup()
			for index in popup.item_count:
				if popup.get_item_text(index) == "試験戦闘の編成…":
					popup.id_pressed.emit(popup.get_item_id(index))
					opened = true
					break
	if not _check(opened, "全体下見の地図メニューから試戦の編成を開く"):
		return false
	await process_frame
	var dialog := editor.get_node_or_null("TestBattleSetup") as AcceptDialog
	if not _check(dialog != null and dialog.visible, "試戦の編成画面が開く"):
		return false
	var count := dialog.find_child("TrialAttackCount", true, false) as SpinBox
	var add := dialog.find_child("TrialAddAttack", true, false) as Button
	count.value = 2
	add.pressed.emit()
	var extra := dialog.find_child("TrialExtra0", true, false)
	var extra_count := extra.find_child("Count", true, false) as SpinBox if extra != null else null
	if not _check(extra_count != null, "追加部隊の兵数欄を開く"):
		return false
	extra_count.value = 0
	if not _check(not dialog.get_ok_button().disabled, "攻めを3人と1人に分ける"):
		return false
	dialog.get_ok_button().pressed.emit()
	return true


# Godot実行ファイルへ試戦の実引数を渡し、途中停止や空の結果を不合格にする。
func _collect_child(args: PackedStringArray, description: String) -> bool:
	var command := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--script",
		get_script().resource_path, "--quit-after", "12000"])
	command.append_array(args)
	var output := []
	var status := OS.execute(OS.get_executable_path(), command, output, true)
	var log := "".join(output)
	var counts := RegEx.create_from_string("AREA_PREVIEW_COUNTS=([0-9]+),0").search(log)
	var ok := _check(status == 0 and counts != null and not log.contains("SCRIPT ERROR")
		and not log.contains("\nERROR:"), description)
	if ok:
		passed += counts.get_string(1).to_int()
	else:
		print(log)
	return ok


# 製品が開いた試戦でE・右クリックにより部隊を動かし、通常戦闘と同じ境界を検証する。
func _trial() -> void:
	root.size = Vector2i(1920, 1080)
	if not _check(change_scene_to_file(BATTLE_SCENE) == OK, "試戦を実戦闘シーンから開く"):
		return
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim != null, "一時地図の試験戦闘が起動する"):
		return
	battle.set_process(false)
	var sim = battle.sim
	if not _check(sim.stage_squad_ids.size() == 3 and sim.map.areas.get("Probe area") == AREA
			and _area_count(sim) == 0, "作者の区域と3部隊を試戦に読み込む"):
		return
	var first: int = sim.stage_squad_ids[0]
	var fourth: int = sim.stage_squad_ids[2]
	if not _check(sim.squad_members[first].size() == 3 and sim.squad_members[fourth].size() == 1,
		"試戦の攻めの部隊は3人と1人になる"):
		return
	if sim.auto_teams[0]:
		_key(KEY_C)
	if not _move(battle, first, Vector2i(7, 7)):
		return
	_step_until_arrival(sim, 3)
	for tick in 16:
		sim.step()
	if not _check(_area_count(sim) == 3 and sim.battle_signals().is_empty()
		and sim.gimmicks.gimmicks.is_empty(), "試戦でも3人のまま0.5秒待っても起きない"):
		return
	if not _move(battle, fourth, Vector2i(9, 7)):
		return
	_step_until_arrival(sim, 4)
	if not _check(_area_count(sim) == 4 and sim.battle_signals().is_empty(), "試戦でも4人の到着直後は合図が出ない"):
		return
	battle._process(0.0)
	_check(not battle.gimmick_view._weather.has("rain"), "合図が出る前の試戦の画面では雨がない")
	var arrival: int = sim.tick
	for tick in 17:
		if not sim.battle_signals().is_empty():
			break
		sim.step()
	_check(sim.tick - arrival == 16 and sim.battle_signals() == ["AREA_SIGNAL"]
		and sim.gimmicks.gimmicks.size() == 1, "次の条件判定から0.5秒で試戦の演出が一度始まる")
	battle._process(0.0)
	var rain = battle.gimmick_view._weather.get("rain", {}).get("rain")
	_check(rain != null and rain.emitting and is_equal_approx(rain.amount_ratio, 0.8),
		"発動後は試戦の画面にも個別下見と同じ強さの雨が出る")
	for tick in 30:
		sim.step()
	_check(sim.battle_signals() == ["AREA_SIGNAL"] and sim.gimmicks.gimmicks.size() == 1,
		"試戦でも待ち時間を過ぎて発動が重ならない")


# 移動経路が尽きた場合に無限に待たないよう、到達の期限を決める。
func _step_until_arrival(sim, count: int) -> void:
	for tick in 300:
		if sim.winner != -1 or _area_count(sim) >= count:
			return
		sim.step()
