# 通常の戦闘画面で、混在選択・直接命令・途中再開を確認する。
extends "res://tests/editor_active_battle_save.gd"

const CONTROL_WORK := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠で試す"):
		await _play_control()
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("通常戦闘の操作権 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _play_control() -> void:
	var doc := Authoring.new()
	if not _check(doc.open(CONTROL_WORK) == OK, "操作権の見本を開く " + doc.problem):
		return
	var game := await _title()
	game.set_process(false)
	game._workshop_scenario = doc.data
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
			"通常の章から出撃する"):
		return
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) in ["mio", "ren"]:
			game.person_list.select(index, false)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃"), "同じ陣営の2部隊を選ぶ"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦闘画面を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	if not _check(sim != null and sim.stage_squad_ids.size() == 3, "友軍2部隊と敵軍1部隊が配置される"):
		return
	battle._select_all()
	var first: int = sim._battle_person_slots.mio[0]
	var second: int = sim._battle_person_slots.ren[0]
	var foe: int = sim._battle_person_slots.suzu[0]
	while sim.tick < 10 and sim.winner == -1:
		sim.step()
	battle._update_hud()
	_check(sim.player_locked_squads.has(first) and not sim.player_locked_squads.has(second)
		and battle.hud.text.contains("台本が操作中 1 部隊（選択中 1）"),
		"選択後に操作を預け、その部隊数を戦闘画面に出す")
	var target := Vector2(25.0, 10.0)
	var world: Vector2 = battle.view.world(target.x, target.y, battle.view.renderer.ground_at(target.x, target.y))
	var expected: Vector2 = battle.view.screen_to_map(world)
	battle._command(world)
	_check(sim.order_log.size() == 1 and sim.order_log[-1][1] == second and sim.order_log[-1][2] == "move"
		and sim.order_log[-1][3].is_equal_approx(expected), "右クリックの移動は操作できる1部隊だけに届き、隊列にずれが出ない")
	var enemy: int = sim.squad_leader[foe]
	var enemy_pixel: Vector2 = battle.view.foot_of(enemy) - Vector2(0, 3)
	battle._command(enemy_pixel)
	_check(sim.order_log.size() == 2 and sim.order_log[-1][1] == second and sim.order_log[-1][2] == "attack",
		"敵への右クリックも操作できる部隊だけに届く")
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)) and _bridge.save_info(0).contains("戦闘中"),
			"操作を預けたままクイックセーブする"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルから途中保存を開く"):
		return
	await process_frame
	await process_frame
	battle = current_scene
	if not _check(battle != game and battle.sim.player_locked_squads.has(first) and battle.sim.tick == 10,
			"操作権を預けた刻みと部隊を復元する"):
		return
	sim = battle.sim
	battle._select_all()
	var before: int = sim.order_log.size()
	battle._command(world)
	_check(sim.order_log.size() == before + 1 and sim.order_log[-1][1] == second,
		"再開直後も操作できる部隊にだけ命令が届く")
	while sim.tick < 44 and sim.winner == -1:
		sim.step()
	before = sim.order_log.size()
	battle._command(world)
	_check(sim.player_locked_squads.is_empty() and sim.order_log.size() == before + 2,
		"合図の後は再選択せずに2部隊を操作できる")
