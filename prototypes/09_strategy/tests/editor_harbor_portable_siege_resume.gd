# 野戦から攻城戦へ進み、傷んだ門の途中保存と作品だけを独立した実行先へ渡して結末まで進める。
extends "res://tests/editor_harbor_field_and_siege.gd"

const RECEIPT := "引き渡し.json"
const SAVE_COPY := "戦闘中.json"
const TERMINAL := "結末の記録.json"
const PACKAGE := "移設した作品"
const CASTLE := "west_castle"

var _transfer := ""
# 親の試験（editor_blank_project_campaign.gd）の _sent と名前がぶつからないよう別名にする。
var _siege_sent := false
var _completed := false
var _before: Dictionary
var _reserve: Array = []


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_route = "west"
	for i in range(1, 14):
		_reserve.append("west_siege_%02d" % i)
	var mode := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("send=") or arg.begins_with("receive=") or arg.begins_with("verify="):
			mode = arg.get_slice("=", 0)
			_transfer = arg.trim_prefix(mode + "=").simplify_path()
	var slot := ProjectSettings.globalize_path(_bridge.save_path(0))
	if _check(not _transfer.is_empty() and mode in ["send", "receive", "verify"], "引き渡し先と実行方法を明示する") and _check(
		FileAccess.file_exists(slot) == (mode == "verify"), "独立したプロフィールの想定した枠を使う"
	):
		if mode == "send":
			await _send()
		elif mode == "receive":
			await _receive(slot)
		else:
			await _verify_restarted_ending()
	_check(_siege_sent if mode == "send" else _completed, "予定した引き渡しまたは結末まで到達する")
	print("港の攻城戦を移す ", mode, "　成功 %d、失敗 %d" % [_passed, _failed])
	print("戦闘記録 ", JSON.stringify(_battle_results))
	quit(int(_failed != 0))


func _send() -> void:
	if not _check(not DirAccess.dir_exists_absolute(_transfer) and DirAccess.make_dir_recursive_absolute(_transfer) == OK,
		"空の引き渡し先を作る"):
		return
	_folder = _transfer.path_join("書き出しの準備")
	var work := Document.new()
	if not _check(work.open(CAMPAIGN) == OK and work.data.name == CAMPAIGN_TITLE, "同梱の港の作品を作者画面に渡す"):
		return
	var package := await _bundle_campaign(work.data)
	if package.is_empty():
		return
	var staged := _folder.path_join("元の場所から退避")
	for name: String in ["潮原.json", "石の城.json", "合図.png", "作品.json"]:
		if not _check(DirAccess.remove_absolute(staged.path_join(name)) == OK, "書き出し元を外す " + name):
			return
	if not _check(DirAccess.remove_absolute(staged) == OK, "同梱前の地図や立ち絵を参照できない"):
		return
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "通常タイトルから書き出した作品を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "持ち運べるシナリオJSONを指定する"):
		return
	_last_file(editor).file_selected.emit(package)
	await process_frame
	if not _check(_press(editor, "試遊") and _press(game.dialog, "汐杭の舟組　（", true)
		and game.core.player_faction() == "blue" and game.core.portable_work.get("path") == package,
		"通常の勢力選択を通り、作品の元の場所を持って開始する"):
		return
	if not await _accept_mission(game, "west_field", true):
		return
	game = await _battle_round(game, "west_field", ["west_vanguard", "west_guard"], false, true)
	if game == null:
		return
	game = await _result_chapter(game, "west_field", "west_siege_chapter")
	if not _check(game != null, "実戦の野戦の勝敗からLuaで攻城の章へ進む"):
		return
	if not await _accept_mission(game, CASTLE, false):
		return
	_before = _progress(game, CASTLE, _reserve)
	await _battle_round(game, CASTLE, _reserve, true, true)


func _save_resume(battle: Node, siege: bool) -> Node:
	if not siege:
		return await super._save_resume(battle, siege)
	var sim = battle.sim
	battle.paused = true
	_key(KEY_F5)
	var path := ProjectSettings.globalize_path(_bridge.save_path(0))
	var record: Dictionary = Loader.load_json(path)
	var active: Dictionary = record.get("active_battle", {})
	var source_path: String = _bridge.core.portable_work.get("path", "")
	if not _check(int(active.get("tick", -1)) == sim.tick and not String(active.get("checkpoint", "")).is_empty()
		and record.get("portable_work", {}).get("path") == source_path and not source_path.is_empty()
		and _gate_is_damaged(battle), "元の作品で門が傷んだ刻みをF5へ保存する"):
		return null
	var gate_hp := _gate_hp(battle)
	var receipt := {"tick": sim.tick, "gate_hp": gate_hp, "progress": _before,
		"project": ProjectSettings.globalize_path("res://").trim_suffix("/"), "profile": OS.get_user_data_dir(),
		"work": source_path.get_base_dir(), "slot": path}
	if not _check(DirAccess.copy_absolute(path, _transfer.path_join(SAVE_COPY)) == OK,
		"F5のファイルをそのまま渡す"):
		return null
	if not _check(_press(battle, "保存してタイトルへ"), "通常操作で元の戦闘を中断する"):
		return null
	await scene_changed
	var moved := _transfer.path_join(PACKAGE)
	if not _check(DirAccess.rename_absolute(receipt.work, moved) == OK and not DirAccess.dir_exists_absolute(receipt.work),
		"ここで初めて作者の作品フォルダーを移す"):
		return null
	var file := FileAccess.open(_transfer.path_join(RECEIPT), FileAccess.WRITE)
	if not _check(file != null, "刻みと元の場所を検査用の記録に書く"):
		return null
	file.store_string(JSON.stringify(receipt))
	file.close()
	print("渡した刻み %d 門 %s" % [receipt.tick, str(gate_hp)])
	_siege_sent = true
	return null


func _receive(slot: String) -> void:
	var receipt: Dictionary = Loader.load_json(_transfer.path_join(RECEIPT))
	var work := _transfer.path_join(PACKAGE).path_join(SCENARIO_FILE)
	if not _check(not receipt.is_empty() and FileAccess.file_exists(work)
		and ProjectSettings.globalize_path("res://").trim_suffix("/") != receipt.project
		and OS.get_user_data_dir() != receipt.profile and not DirAccess.dir_exists_absolute(receipt.project)
		and not DirAccess.dir_exists_absolute(receipt.profile) and not DirAccess.dir_exists_absolute(receipt.work)
		and not FileAccess.file_exists(receipt.slot), "元のゲーム・プロフィール・作品が無い別の作業場所で読む"):
		return
	if not _check(DirAccess.make_dir_recursive_absolute(slot.get_base_dir()) == OK
		and DirAccess.copy_absolute(_transfer.path_join(SAVE_COPY), slot) == OK, "持ち運んだF5だけを空の枠へ置く"):
		return
	var saved: Dictionary = Loader.load_json(slot)
	var checkpoint := Marshalls.base64_to_raw(String(saved.active_battle.checkpoint))
	var game := await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and _press(game.dialog, "作品ファイルを選ぶ…") and _last_file(game) != null,
		"通常タイトルから無くなった作品の場所を選び直す"):
		return
	_last_file(game).file_selected.emit(work)
	await process_frame
	if current_scene == null or current_scene == game:
		if not _check(_bridge.load_problem.is_empty(), "移設した戦闘を開く " + _bridge.load_problem):
			return
		await scene_changed
	var battle := current_scene
	var sim = battle.sim
	if not _check(battle.paused and sim.tick == int(receipt.tick) and sim.capture_checkpoint() == checkpoint
		and PackedFloat32Array(_gate_hp(battle)) == PackedFloat32Array(receipt.gate_hp)
		and _bridge.core.portable_work.get("path") == work and _gate_is_damaged(battle)
		and String(_bridge.battle_request.stage.map).begins_with(work.get_base_dir() + "/assets/"),
		"移設先で同じ刻みと全戦闘記録、傷んだ門、同梱の戦場から再開する"):
		return
	var capture := OS.get_environment("VAHREN_PORTABLE_SIEGE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "移設先の戦場を撮影する")
	await _finish_siege(battle, receipt)


func _finish_siege(battle: Node, receipt: Dictionary) -> void:
	var sim = battle.sim
	var gates := _gates(battle)
	var foot := _foot_leaders(battle)
	var broken := -1
	var entered := -1
	_key(KEY_3)
	_key(KEY_SPACE)
	var deadline := Time.get_ticks_msec() + 60000
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await _advance_battle(battle)
		if broken < 0 and gates.any(func(row): return row.state == "broken"):
			broken = sim.tick
		if entered < 0 and foot.any(func(id): return sim.alive[id] == 1 and COURT.has_point(sim.pos[id])):
			entered = sim.tick
	print("再開した攻城　門 %d、入城 %d、決着 %d、勝者 %d" % [broken, entered, sim.tick, sim.winner])
	if not _check(sim.winner == 0 and broken > int(receipt.tick) and entered >= broken, "門を壊し入城し、通常戦闘で決着する"):
		return
	_key(KEY_ENTER)
	await scene_changed
	var game := current_scene
	var after := _progress(game, CASTLE, _reserve)
	var gain := int(game.core.rules.get("exp_per_win", 1))
	if not _check(after.owner == "blue" and _reserve.any(func(id):
		return after[id][0] == CASTLE and int(after[id][1]) == int(receipt.progress[id][1]) + gain
	), "所有者が変わり、生き残った攻城隊に勝利分の経験値が一度付く"):
		return
	game = await _result_chapter(game, CASTLE, "west_castle_ending")
	if not _check(game != null and _progress(game, CASTLE, _reserve) == after,
		"再起動で決着を読み戻しても勝利報酬を重ねず、結末へ進む"):
		return
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "閉じる")
		and game.core.story.is_empty() and _progress(game, CASTLE, _reserve) == after, "結末を閉じても領地と経験値を重ねない"):
		return
	_key(KEY_F5)
	game = await _title()
	_completed = _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and game.core.story.is_empty() and _progress(game, CASTLE, _reserve) == after,
		"結末の保存を再起動しても再戦せず、勝利報酬は同じ")

	if _completed:
		var terminal := FileAccess.open(_transfer.path_join(TERMINAL), FileAccess.WRITE)
		if _check(terminal != null, "別の起動で照合する結末の記録を渡す"):
			terminal.store_string(JSON.stringify(after, "", true, true))
			terminal.close()


func _verify_restarted_ending() -> void:
	var expected := FileAccess.get_file_as_string(_transfer.path_join(TERMINAL))
	if not _check(not expected.is_empty(), "終了前と比べる領地と経験値の記録がある"):
		return
	var game := await _title()
	_completed = _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and game.core.story.is_empty() and JSON.stringify(_progress(game, CASTLE, _reserve), "", true, true) == expected,
		"新しいゲームの起動から続けても領地と経験値が増えず、結末のまま")


func _gate_hp(battle: Node) -> Array[float]:
	var values: Array[float] = []
	for row in _gates(battle):
		values.append(battle.sim.hp[row.unit])
	return values
