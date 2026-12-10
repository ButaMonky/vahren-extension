# 実戦で元の隊長が倒れた後、指揮を継いだ歩兵を含む二人が通常勝利して帰還する。
extends "res://tests/editor_campaign_survivors_growth.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "未使用のクイックセーブ枠で開始"):
		await _return_to_port()
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("元の隊長が倒れた部隊の通常勝利・戦果と再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _return_to_port() -> void:
	var doc := _supply_chapter()
	doc.name = "歩兵二人の帰還"
	doc.intro_events = {}
	doc.events = []
	for person: Dictionary in doc.persons:
		if person.id == "mio":
			person.troops = 2
	var game := await _title()
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "タイトルから渡し守で開始"): return
	await process_frame
	var battle := await _sortie(game, "mio")
	if battle == null: return
	var squad := _lookout_squad(battle)
	var sim = battle.sim
	if not _check(squad >= 0 and sim.squad_members[squad].size() == 3, "実戦に隊長ミオと歩兵二人が配置"): return
	var original: int = sim.squad_leader[squad]
	var footmen: Array[int] = []
	for id: int in sim.squad_members[squad]:
		if id != original:
			footmen.append(id)
	# 狭い地形ダメージを元の隊長にだけ当てる。その後は通常の戦闘処理で決着する。
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[original], "radius": 0.1,
			"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 100000})
	battle.set_process(false)
	battle.paused = false
	if not sim.auto_teams[0]: _key(KEY_C)
	for tick in 6000:
		if sim.winner != -1: break
		battle._process(sim.dt)
		if tick % 120 == 0: await process_frame
	if not _check(sim.winner == int(_bridge.battle_request.stage._attack_team) and battle.end_label.visible,
			"退却・時間切れを使わず配下の歩兵が峠の戦いに勝つ"): return
	if not _check(sim.battle_person_state("mio") == "defeated" and not sim.alive[original]
			and sim.squad_leader[squad] in footmen and sim.alive[footmen[0]] and sim.alive[footmen[1]],
			"元のミオは戦闘不能、指揮を継いだ歩兵ともう一人は両方生存"): return
	print("戦闘の決着 %d 刻み、元の隊長 %d、代理 %d、生存歩兵 2" % [sim.tick, original, sim.squad_leader[squad]])
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	if not _check(game.dialog != null and game.core.bases["pass"].owner == "ferrymen", "戦略では勝った勢力が峠を占領"): return
	print("戦略の帰還先 %s、配下 %d、経験値 %d" % [game.core.persons.mio.base, game.core.persons.mio.troops, game.core.persons.mio.exp])
	_check(_visible_line(game.dialog, "ミオ（渡し守）　兵 2 → 2　隊長が倒れ、生き残った兵は帰還"),
			"戦果に元の隊長の戦闘不能と帰還する配下二人を併記")
	_check(_returned(game), "通常勝利後もミオは出撃元の港に留まり、配下二人、勝利経験値0")
	if DisplayServer.get_name() != "headless" and _failed == 0:
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png("user://battle-return-original-captain.png") == OK, "帰還を示す戦果画面を記録")
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "戦果画面からF5で保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルのクイックセーブから再開"): return
	await process_frame
	_check(_returned(game) and game.core.bases["pass"].owner == "ferrymen",
			"再開後も峠の領有、港の帰還兵二人、ミオの経験値0を維持")
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	await process_frame
	_check(_click_item(game.person_list, "mio") and _formation(game, 2),
			"港の人材一覧で元のミオを選ぶと二人の配下が表示される")


func _returned(game: Node) -> bool:
	var person: Dictionary = game.core.persons.mio
	return person.base == "port" and person.troops == 2 and person.exp == 0 and person.level == 1
