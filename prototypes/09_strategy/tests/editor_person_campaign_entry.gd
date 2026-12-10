# 空の作品から在野・仕官・実戦・再開・章の分岐を通常画面で通す。
extends "res://tests/editor_blank_project_campaign.gd"

const PersonStartDoc := preload("res://scripts/strategy/scenario_authoring.gd")
const PERSON := "p01"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠を使う"):
		await _play_person()
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("人材開始の作品を通常画面で遊ぶ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _play_person() -> void:
	var source := PersonStartDoc.new()
	var opened := source.open("res://data/strategy/wanderer_snow_trial.json")
	if not _check(opened == OK, "空の作品から作った見本を開く: " + source.problem): return
	var game := await _title()
	game._workshop_scenario = source.data
	game._open_title()
	var start := game.dialog.find_child("PersonStart_" + PERSON, true, false) as Button
	if not _check(start != null and start.is_visible_in_tree(), "作者が登録した人材がタイトルに出る"): return
	start.pressed.emit()
	await process_frame
	if not _check(is_instance_valid(game) and game._story_view != null and game._story_view.flow.current_id == "arrive"
			and game.core.player_person().base == "b01", "本人の冒頭の章を作者が指定した拠点から開始"): return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ"), "冒頭の台詞から出撃目標を開く"): return
	await process_frame
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)) and "旅人セナ" in _bridge.save_info(0),
			"在野の本人を名前つきで通常保存できる"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"通常枠から在野本人を再開"): return
	await process_frame
	var join := game.find_child("PersonJoinFaction", true, false) as Button
	if not _check(join != null and not join.disabled and game.core.player_faction().is_empty()
			and game.selected_base == "b01", "自分の拠点と在野の手番が復元される"): return
	join.pressed.emit()
	await process_frame
	if not _check(game.core.player_faction() == "blue" and game.core.player_person().acted, "本人だけが現地の勢力に仕官する"): return
	_key(KEY_ENTER)
	for _turn in 8:
		if game.core.is_player_turn(): break
		game._cpu_step()
	game._refresh()
	if not _check(game.core.is_player_turn() and game._my_selected() == [PERSON], "次の本人の手番に、自分の部隊を選ぶ"): return
	if not _check(_press(game, "出撃"), "本人の部隊から出撃する"): return
	game.on_map_click(game.base_pos("b15"), MOUSE_BUTTON_LEFT)
	if not _check(game.dialog != null and _press(game.dialog, "戦う（戦闘画面へ）"), "出撃確認から通常戦闘を開く"): return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	for _step in 6:
		battle._process(battle.sim.dt)
	var tick: int = battle.sim.tick
	_key(KEY_F5)
	if not _check(tick > 0 and "戦闘中" in _bridge.save_info(0), "本人の戦闘を進め、通常枠へ途中保存"): return
	_bridge.battle_request.clear()
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true), "通常枠から戦闘を再開"): return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	if not _check(battle.sim.tick >= tick and _bridge.battle_request.attack.attackers == [PERSON]
			and battle.data.stage._player_person == PERSON, "本人のみの出撃と再開位置が一致する"): return
	battle.paused = false
	for _step in 180:
		if battle.sim.winner != -1: break
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner != -1, "通常戦闘の決着を計算する"): return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	for _frame in 10:
		if game._story_view != null: break
		await process_frame
		if game.dialog != null:
			_press(game.dialog, "閉じる", true)
	if not _check(game._story_view != null and game._story_view.flow.current_id == "returned"
		and game.core.player_person().money == 35 and game.core.player_person().merits == 6,
		"戦闘後の章で本人に報酬を加え、所持金・戦功を読む分岐を通る"): return

	if not _check(_press(game._story_view, "閉じる"), "報酬の章を終えて本人の戦略画面へ戻る"): return
	await process_frame
	var capture := OS.get_environment("VAHREN_PERSON_ENTRY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "章を終えた本人の所持金と戦功の画面を保存")
	_key(KEY_F5)
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"章を終えた本人を保存して開き直す"): return
	await process_frame
	_check(game.core.player_person().money == 35 and game.core.player_person().merits == 6
		and game.core.story.is_empty(), "再開しても報酬が二重にならず、完了した章を再生しない")
