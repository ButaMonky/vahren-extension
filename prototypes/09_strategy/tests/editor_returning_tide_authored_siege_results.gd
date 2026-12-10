# 移した作者作品で城の浮上まで進み、攻城直前の保存から四つの結末へ分かれる。
extends "res://tests/editor_returning_tide_authored_endings.gd"

const BattleTime := preload("res://scripts/battle_time.gd")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
		_check(root.size == Vector2i(1920, 1080), "実画面が1920×1080")
	await super._run()


func _battle(game: Node, army: Array, target: String, direction: String, siege: bool) -> Node:
	if not siege:
		return await super._battle(game, army, target, direction, false)
	var slot := -1
	for i in range(1, 7):
		if not FileAccess.file_exists(_bridge.save_path(i)):
			slot = i
			break
	if not _check(slot > 0 and _bridge.save_game(slot), direction + "：浮上した城への攻城直前を保存"):
		return null
	var saved_path: String = _bridge.save_path(slot)
	for ending in ["loss", "retreat", "timeout"]:
		if not _reload_siege(game, slot, direction):
			DirAccess.remove_absolute(saved_path)
			return null
		game = await _play_siege_result(game, army, target, direction, ending)
		if game == null:
			DirAccess.remove_absolute(saved_path)
			return null
	var loaded := _reload_siege(game, slot, direction)
	DirAccess.remove_absolute(saved_path)
	if not loaded:
		return null
	# 三つの非勝利を確かめた後、同じセーブから元の勝利経路も通す。
	return await super._battle(game, army, target, direction, true)


func _reload_siege(game: Node, slot: int, direction: String) -> bool:
	if not _check(_bridge.load_game(slot), direction + "：攻城直前の保存から再開"):
		return false
	game._after_load()
	return true


func _play_siege_result(game: Node, full_army: Array, target: String, direction: String, ending: String) -> Node:
	var west := direction == "west"
	var prefix := "w" if west else "e"
	var chapter := prefix + "_siege"
	var label := chapter + "_" + ending
	var source: String = _made_bases.west_slip if west else _made_bases.east_slip
	var owner: String = _made_factions.sill_order
	var keep: Dictionary = game.core.bases[target]
	if not _check(keep.owner == owner and keep.revealed_from == source and keep.battle_time_limit_sec == 300
			and game.core.story.get("waiting") and game.core.story.get("base") == target
			and game.core.story.event == _chapter_ids[chapter], label + "：作者の城と台本を復元"):
		return null

	var timeout := ending == "timeout"
	var retreat := ending == "retreat"
	# 再開した試遊だけを短くし、配布ファイルと元のセーブには書かない。
	if timeout:
		keep.battle_time_limit_sec = 2
	var army: Array = [prefix + "_reserve"] if ending == "loss" else full_army
	if not _check(game.core.can_attack(army, target).is_empty(), label + "：開通した攻め口から出撃できる"):
		return null
	var attack: Dictionary = game.core.make_attack(army, target)
	attack.seed = 643
	var stage := Battle.build_stage(game.core, attack, "attack")
	if not _check(attack.from == source and attack.defenders == ["razu", "muro"]
			and stage.sides["0"].dir == direction, label + "：出撃元・守備隊・攻城方向が合う"):
		return null
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), label + "：通常の攻城戦を開く"):
		return null
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	var sim = battle.sim
	var limit := 60 if timeout else 9000
	if not _check(sim.native != null and int(sim.time_limit_ticks()) == limit
			and _bridge.battle_request.stage.map == keep.maps.default, label + "：同梱の城と制限時間を使う"):
		return null
	if ending == "loss":
		sim.set_auto(0, true)
	var last_tick := 6 if retreat else limit
	while sim.winner == -1 and sim.tick < last_tick:
		sim.step()
	battle._process(0.0)
	print("%s　勝者%d、%d刻み" % [label, sim.winner, sim.tick])
	var expected := BattleTime.TIMEOUT_WINNER if timeout else (-1 if retreat else 1)
	var text: String = {"loss": "敗北", "retreat": "退却して戦略画面へ", "timeout": "守り側の勝ち"}[ending]
	if not _check(sim.winner == expected and (not timeout or sim.tick == 60)
			and text in (battle.hud.text if retreat else battle.end_label.text),
			label + "：実戦の結果が画面に出る"):
		return null
	var troops := {}
	for commander: String in army:
		var slot: int = _bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, label + "：戦場の隊を照合　" + commander):
			return null
		var members: Array = sim.squad_members[sim.stage_squad_ids[slot]]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(sim.alive[soldier])
		troops[commander] = count
	for pressed in [true, false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.pressed = pressed
		root.push_input(enter)
	for frame in 60:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/strategy.tscn":
			break
	if not _check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/strategy.tscn",
			label + "：Enterで戦略画面へ戻る"):
		return null
	game = current_scene
	game.set_process(false)
	_check(game.core.bases[target].owner == owner and game.core.story.get("battle_won") == false
		and bool(game.core.story.get("battle_timed_out", false)) == timeout
		and bool(game.core.story.get("battle_withdrew", false)) == retreat, label + "：領有を維持し決着を区別する")
	for commander: String in army:
		var person: Dictionary = game.core.persons[commander]
		_check(person.base == source and person.acted and person.troops == troops[commander]
			and (ending == "loss" or person.troops > 0), label + "：実戦の生存兵が出撃元へ戻る　" + commander)
	if not _check(_press(game.dialog, "閉じる [Esc]"), label + "：戦闘の報告を閉じる"):
		return null
	game._process(0.0)
	var story: Control = game._story_view
	var reference := _entry(_reference.events, chapter)
	var dialogue := _entry(reference.nodes, label)
	if not _check(story != null and story.flow.current_id == _node_ids[chapter][label]
			and _shows(story, dialogue.text), label + "：作者が接続した専用会話が出る"):
		return null
	var ending_id := label + "_end"
	if not _check(_press(story, "次へ") and story.flow.current_id == _node_ids[chapter][ending_id]
			and _shows(story, _entry(reference.nodes, ending_id).text), label + "：専用結末の文が出る"):
		return null
	_check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null,
		label + "：結末を閉じると戦略地図へ戻る")
	return game


func _shows(node: Node, expected: String) -> bool:
	if node is Label and node.is_visible_in_tree() and node.text == expected:
		return true
	for child in node.get_children():
		if _shows(child, expected):
			return true
	return false
