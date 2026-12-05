# 戦場の配下を直接数え、戦果・章・補充・次の実戦へ同じ部隊が引き継がれるか調べる。
extends "res://tests/editor_chapter_battlefield.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブから開始"):
		await _expedition()
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("戦果の生存兵・経験値・補充・次章の実戦　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _supply_chapter() -> Dictionary:
	var doc: Dictionary = Loader.load_json(WORK).duplicate(true)
	var units: Dictionary = Loader.load_json("res://data/units.json")
	var lookout: Dictionary = units.archer.duplicate(true)
	lookout.merge({"name": "渡し場の弓番", "hp": 300, "atk": 120, "range": 18.0}, true)
	var scout: Dictionary = units.soldier.duplicate(true)
	scout.merge({"name": "浅瀬の斥候", "hp": 8, "atk": 2}, true)
	doc.unit_defs = {"river_lookout": lookout, "shoal_scout": scout}
	doc.name = "渡し場の兵站日誌"
	doc.roads.append(["pass", "tower"])
	for base: Dictionary in doc.bases:
		if base.id == "pass":
			base.erase("battle_gimmicks")
			base.battle_time_limit_sec = 240
	for p: Dictionary in doc.persons:
		if p.id == "mio":
			p.leader = "river_lookout"
			p.troops = 3
		if p.id == "suzu":
			p.leader = "shoal_scout"
			p.troops = 0
	doc.intro_events = {"ferrymen": "rally"}
	doc.events = [
		{"id": "rally", "name": "渡し場の確保", "start": "truce", "nodes": [
			{"id": "truce", "kind": "lua_effect", "lua": "set_timed_truce('coast','ferrymen',6,true)", "next": "cross"},
			{"id": "cross", "kind": "battle", "base": "pass", "text": "見張り台を確保する。", "win": "won", "lose": "lost"},
			{"id": "won", "kind": "end", "text": "渡し場に仲間を集めよう。", "next_event": "road"},
			{"id": "lost", "kind": "end", "text": "遠征隊は港へ戻った。"}]},
		{"id": "road", "name": "峠から灯台へ", "start": "to_tower", "nodes": [
			{"id": "to_tower", "kind": "battle", "base": "tower", "text": "残った兵を補充して北の灯台へ。", "win": "end", "lose": "end"},
			{"id": "end", "kind": "end", "text": "灯台への行軍が終わった。"}]}]
	return doc


func _expedition() -> void:
	var game := await _title()
	game._workshop_scenario = _supply_chapter()
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
			"最初の章から港の遠征を開始"): return
	await process_frame
	var battle := await _sortie(game, "mio")
	if battle == null: return
	var squad := _lookout_squad(battle)
	if not _check(squad >= 0 and _living_troops(battle.sim, squad) == 3, "一戦目にミオと歩兵3人が登場"): return
	var original_captain: int = battle.sim.squad_leader[squad]
	battle.paused = false
	battle.set_process(false)
	if not battle.sim.auto_teams[0]: _key(KEY_C)
	# GUI の通常の更新で戦闘を進め、勝敗・兵数の代入や戦果の注入をしない。
	for tick in 6000:
		if battle.sim.winner != -1: break
		battle._process(battle.sim.dt)
		if tick % 120 == 0: await process_frame
	if not _check(battle.sim.winner == int(_bridge.battle_request.stage._attack_team) and battle.end_label.visible,
			"通常戦闘で遠征隊が実際に勝利"): return
	var victory_tick: int = battle.sim.tick
	var remaining := _living_troops(battle.sim, squad)
	if not _check(battle.sim.squad_leader[squad] == original_captain and battle.sim.alive[original_captain] != 0 and remaining >= 0 and remaining <= 3,
			"戦場の隊長の生存と個々の配下の生存人数を確定"): return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	if not _check(_visible_line(game.dialog, "ミオ（渡し守）　兵 3 → %d" % remaining)
			and game.core.persons.mio.troops == remaining and game.core.persons.mio.exp == 1
			and game.core.persons.mio.base == "pass" and game.core.bases["pass"].owner == "ferrymen"
			and game.core.persons.ren.exp == 0 and game.core.persons.suzu.exp == 0,
			"戦果の生存兵が表示と配属に一致し、勝った参加者だけに経験値1が入る"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "戦果画面からF5で保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルの保存枠から戦果を再開"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "won" and game.core.persons.mio.troops == remaining
			and game.core.persons.mio.exp == 1 and _press(story, "閉じる"),
			"再開時に兵数・経験値を重ねず勝利の結末から次章を開く"): return
	story = game._story_view
	if not _check(story != null and game.core.story.event == "road" and story.flow.current_id == "to_tower"
			and _press(story, "戦略地図へ") and game.core.story.base == "tower", "作者のnext_eventを通って灯台への出撃指示に進む"): return
	await process_frame
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_click_item(game.person_list, "mio") and _formation(game, remaining), "占領した峠に生存人数分の歩兵チップが残る"): return
	var money: int = game.core.faction("ferrymen").money
	var due := (8 - remaining) * 10
	print("遠征の勝利 %d 刻み、歩兵 3 → %d、経験値 0 → 1、増員 %d 人・%d 金" % [victory_tick, remaining, 8 - remaining, due])
	if not _check(_press(game, "兵を補充") and _visible_line(game.dialog, "歩兵 %d / 8" % remaining)
			and money >= due, "現在の生存人数とレベル1の定員8人を補充画面で確認"): return
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png("user://campaign-survivors-growth.png") == OK, "兵数と補充費の画面を記録")
	var button := "歩兵　1人 10 金　（満員まで %d 人・%d 金）" % [8 - remaining, due]
	if not _check(_press(game.dialog, button) and game.core.persons.mio.troops == 8
			and game.core.faction("ferrymen").money == money - due and _formation(game, 8),
			"通常の有料補充で生存者を含めて8人になり、不足人数分だけ代金を払う"): return
	var paid: int = game.core.faction("ferrymen").money
	if not _check(_press(game, "兵を補充") and _press(game.dialog, "歩兵　1人 10 金　（満員まで 0 人・0 金）")
			and game.core.persons.mio.troops == 8 and game.core.faction("ferrymen").money == paid,
			"満員でもう一度補充しても人数と資金は変わらない"): return
	game.set_process(false)
	if not _check(_press(game, "ターン終了 [Enter]"), "一戦目を終え、通常の手番を進める"): return
	for i in 100:
		if game.core.is_player_turn(): break
		game._process(1.0)
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_click_item(game.person_list, "mio") and _press(game, "出撃"), "次章で補充したミオを選んで出撃"): return
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "灯台の通常戦闘を開始"): return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	squad = _lookout_squad(battle)
	if not _check(squad >= 0 and _living_troops(battle.sim, squad) == 8, "次の実戦に隊長と満員の歩兵8人が出現"): return
	var sim = battle.sim
	var type: int = sim.utype[sim.squad_leader[squad]]
	_check(sim.type_ids[type] == "river_lookout" and sim.types[type].chip == battle.data.units.river_lookout.chip
			and _bridge.core.persons.mio.exp == 1, "次の戦場にも同じ隊長の姿と最初の勝利経験値を引き継ぐ")


func _lookout_squad(battle: Node) -> int:
	var slot: int = _bridge.battle_request.stage._owners.find("mio")
	return int(battle.sim.stage_squad_ids[slot]) if slot >= 0 else -1


func _living_troops(sim: RefCounted, squad: int) -> int:
	var number := 0
	for unit: int in sim.squad_members[squad]:
		if unit != sim.squad_leader[squad] and sim.alive[unit] and sim.type_ids[sim.utype[unit]] == "soldier":
			number += 1
	return number


func _formation(game: Node, troops: int) -> bool:
	var strip = game._selected_formation_rows.find_child("FormationStrip", true, false)
	return strip != null and strip.is_visible_in_tree() and strip.slot_count() == troops + 1 \
			and strip._get_tooltip(Vector2(12, 12)) == "ミオ　隊長 Lv1（渡し場の弓番）"


func _visible_line(node: Node, text: String) -> bool:
	for label: Label in node.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and text in label.text: return true
	return false
