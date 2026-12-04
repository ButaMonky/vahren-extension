# 「返し潮の灯台城」の両勢力で、野戦が時間切れになると台本の結末まで戻れるか調べる。
extends "res://tests/check_returning_tide_campaign.gd"

const BattleTime := preload("res://scripts/battle_time.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"


func _run() -> void:
	for west: bool in [true, false]:
		await _field_timeout(west)
	print("返し潮の野戦時間切れ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _field_timeout(west: bool) -> void:
	var faction := "boat_union" if west else "beacon_watch"
	var title := "汐杭の舟組" if west else "岬守の烽火隊"
	var chapter := "w_field" if west else "e_field"
	var origin := "west_quay" if west else "east_lodge"
	var target := "west_reed" if west else "east_flat"
	var army := ["saya", "w_line"] if west else ["toma", "e_line"]
	var speaker := "櫂のサヤ" if west else "灯守のトウマ"
	var dialogue := "満ち潮だ。これ以上は浅瀬に残れない。" if west else "霧が降りる前の刻限だ。火打ち原を離れよう。"
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file(STRATEGY_SCENE)
	await scene_changed
	var game := current_scene
	if not _check(_press(game.dialog, "戦略地図を作る"), title + "：戦略タイトルから作品を開く"):
		return
	var workshop := game.get_child(-1) as Editor
	if not _check(workshop != null, title + "：作者画面が開く"):
		return
	workshop._load(CAMPAIGN)
	if not _check(_press(workshop, "試遊") and _press(game.dialog, title, true)
			and game.core.player_faction() == faction and game.core.story.event == chapter,
			title + "：選んだ勢力の野戦章が始まる"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("waiting") and game.core.story.base == target, title + "：野戦の出撃待ち"):
		return

	# 作品の戦場と部隊をそのまま使い、試遊中の拠点だけを短い制限にする。
	var base: Dictionary = game.core.bases[target]
	if not _check(base.battle_time_limit_sec == 180 and base.owner == "shore_watch",
			title + "：台本の戦場は180秒、守りは番衆"):
		return
	base.battle_time_limit_sec = 2
	var attack: Dictionary = game.core.make_attack(army, target)
	attack.seed = 643
	if not _check(attack.from == origin and attack.defender == base.owner and not attack.defenders.is_empty(),
			title + "：自陣から番衆の守備隊へ出撃"):
		return
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), title + "：通常戦闘を選ぶ"):
		return
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.native != null and bridge.battle_request.stage.map == base.maps.default,
			title + "：作品の戦場で戦闘エンジンを起動"):
		return
	var deadline := Time.get_ticks_msec() + 15000
	while battle.sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(battle.sim.winner == BattleTime.TIMEOUT_WINNER and battle.sim.tick == 60
			and battle.end_label.visible and "守り側の勝ち" in battle.end_label.text, title + "：60刻みで防衛勝利"):
		return
	# 帰還後に表示される兵数は、戦場で実際に生きていた兵から独立して数える。
	var survivors := {}
	for commander: String in army:
		var slot: int = bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, title + "：出撃した隊長を戦場で照合　" + commander):
			return
		var squad: int = battle.sim.stage_squad_ids[slot]
		var members: Array = battle.sim.squad_members[squad]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(battle.sim.alive[soldier])
		survivors[commander] = count
	_enter()
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.bases[target].owner == "shore_watch"
			and game.core.story.get("battle_timed_out") and game.core.story.get("battle_won") == false,
			title + "：Enterで戦略に戻り、番衆が野戦拠点を保つ"):
		return
	for commander: String in army:
		var person: Dictionary = game.core.persons[commander]
		_check(survivors[commander] > 0 and person.troops == survivors[commander] and person.base == origin
				and person.acted, title + "：戦場の生存兵が出撃元に帰還　" + commander)
	if not _check(_press(game.dialog, "閉じる [Esc]"), title + "：戦略の結果を閉じる"):
		return
	deadline = Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == chapter + "_timeout"
			and _displays(story, speaker) and _displays(story, dialogue), title + "：時間切れ専用の話者と台詞"):
		return
	if not _check(_press(story, "次へ") and story.flow.current_id == chapter + "_timeout_end"
			and _displays(story, "時間切れ。生存者は出撃元へ帰還した。"), title + "：作者が設定した結末の文章"):
		return
	_check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null,
			title + "：結末を閉じて戦略に戻る")


func _wait_for_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene


func _enter() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)


func _displays(story: Control, value: String) -> bool:
	for label: Label in story.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == value:
			return true
	return false
