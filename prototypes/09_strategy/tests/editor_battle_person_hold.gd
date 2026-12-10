# 作者の見本を通常戦略から出撃し、味方の直接操作と敵の待機が両立することを見る。
extends "res://tests/editor_chapter_road_access.gd"

const SAMPLE := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(SAMPLE) == OK, "伏兵の作品を読み込む " + doc.problem):
		await _play_ambush(doc.data)
	print("通常戦闘の伏兵 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _play_ambush(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
		"勢力を選び章の戦闘へ進む"):
		return
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == "mio":
			game.person_list.select(index)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃"), "味方を選んで通常出撃"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "番所に入り戦闘を始める"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	var sim = battle.sim
	if not _check(sim != null and sim.stage_squad_ids.size() == 2, "攻守の2部隊が戦場にいる"):
		return
	var squad: int = sim.stage_squad_ids[1]
	var guard: int = sim.squad_members[squad][0]
	var start: Vector2 = sim.pos[guard]
	var team_modes: Array = sim.auto_teams.duplicate()
	while sim.tick < 14 and sim.winner == -1:
		sim.step()
	_check(sim.scripted_squad_holds.has(squad) and sim.pos[guard].is_equal_approx(start)
		and sim.auto_teams == team_modes, "敵の伏兵だけが待機し、陣営の操作設定は維持する")
	while sim.tick < 76 and sim.winner == -1:
		sim.step()
	_check(not sim.scripted_squad_holds.has(squad) and sim.pos[guard].distance_to(start) > 0.5,
		"合図で待機を解除すると番所の部隊が前進する")
	while sim.tick < 83 and sim.winner == -1:
		sim.step()
	_check(sim.scripted_squad_holds.has(squad) and sim.squad_order[squad] == 0,
		"二度目の合図で伏兵を再び待機させる")
