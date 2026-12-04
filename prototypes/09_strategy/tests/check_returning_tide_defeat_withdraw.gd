# 返し潮の灯台の野戦から、両勢力の敗北と手動撤退の結末までを確かめる。
extends "res://tests/check_returning_tide_campaign.gd"


func _run() -> void:
	if not ClassDB.class_exists("BattleNative"):
		_check(false, "戦闘のネイティブ拡張を読み込める")
		_finish()
		return
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	for side: String in ["w", "e"]:
		for withdraw: bool in [false, true]:
			bridge.core = null
			change_scene_to_file("res://scenes/strategy.tscn")
			await scene_changed
			await _play_ending(side, withdraw)
	_finish()


# 試遊画面から作者の台本を開き、本物の野戦を始める。
func _play_ending(side: String, withdraw: bool) -> void:
	var west := side == "w"
	var target := "west_reed" if west else "east_flat"
	var faction := "boat_union" if west else "beacon_watch"
	var faction_name := "汐杭の舟組" if west else "岬守の烽火隊"
	var unit := ("saya" if west else "toma") if withdraw else ("fumi" if west else "sui")
	var suffix := "retreat" if withdraw else "loss"
	var chapter := side + "_field_" + suffix
	var game := current_scene
	game.set_process(false)
	game._open_strategy_workshop()
	var workshop: Editor
	for child: Node in game.get_children():
		if child is Editor and not child.is_queued_for_deletion():
			workshop = child
	if not _check(workshop != null, chapter + "　作者画面を開く"):
		return
	workshop._load(CAMPAIGN)
	if not _check(_press(workshop, "試遊") and _press(game.dialog, faction_name, true)
			and game.core.player_faction() == faction, chapter + "　試遊で勢力を選ぶ"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == target, chapter + "　台本の出撃待ちへ進む"):
		return
	var owner: String = game.core.bases[target].owner
	var source: String = game.core.persons[unit].base
	var troops: int = game.core.persons[unit].troops
	var attack: Dictionary = game.core.make_attack([unit], target)
	if not _check(owner == "shore_watch" and source == ("west_quay" if west else "east_lodge")
			and attack.get("from") == source and attack.get("defender") == owner
			and (not withdraw or troops > 0), chapter + "　作品どおりの出撃元・守備側・兵数"):
		return
	attack.seed = 643
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), chapter + "　通常の野戦を始める"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	if not _check(sim != null, chapter + "　戦闘が初期化された"):
		return
	var battle_id := battle.get_instance_id()
	if not withdraw:
		sim.set_auto(0, true)
		while sim.winner == -1 and sim.tick < sim.time_limit_ticks():
			sim.step()
	await process_frame
	await process_frame
	var hud: String = battle.hud.text
	if not _check(sim.winner == (-1 if withdraw else 1) and
			("退却して戦略画面へ" in hud if withdraw else "敗北" in battle.end_label.text),
			"%s　%s（%d刻み）" % [chapter, "戦闘中に撤退できる" if withdraw else "ネイティブ戦闘で防衛勝利", sim.tick]):
		return
	# Enter は画面に表示された通常の入力経路に送る。
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter)
	for frame: int in range(20):
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get_instance_id() != battle_id:
			break
	if not _check(is_instance_valid(current_scene) and current_scene.get_instance_id() != battle_id, chapter + "　Enterで戦略へ戻る"):
		return
	game = current_scene
	game.set_process(false)
	_check(game.core.bases[target].owner == owner and game.core.persons[unit].base == source
		and game.core.persons[unit].acted and game.core.persons[unit].troops <= troops and (not withdraw or game.core.persons[unit].troops == troops),
		chapter + "　防衛側が領有を保持し、出撃元に帰還する")
	_check(game.core.story.get("battle_won") == false and not game.core.story.has("battle_timed_out")
		and bool(game.core.story.get("battle_withdrew", false)) == withdraw,
		chapter + "　敗北と手動撤退の区別を引き継ぐ")
	if not _check(_press(game.dialog, "閉じる [Esc]"), chapter + "　戦闘結果を閉じる"):
		return
	game._process(0.0)
	if not _check(game._story_view != null and game._story_view.flow.current_id == chapter
			and _shows(game._story_view, game._story_view.flow.current().text),
			chapter + "　専用の会話に進む"):
		return
	_check(_press(game._story_view, "次へ") and game._story_view.flow.current_id == chapter + "_end"
		and _shows(game._story_view, "撤退。生存者は出撃元へ帰還した。" if withdraw else "敗北。生存者は出撃元へ帰還した。"),
		chapter + "　専用の結末に到達する")


# 会話や結末がデータ内部だけでなく、実際の台本画面に出ているかを見る。
func _shows(node: Node, expected: String) -> bool:
	if node is Label and node.is_visible_in_tree() and node.text == expected:
		return true
	for child: Node in node.get_children():
		if _shows(child, expected):
			return true
	return false


func _finish() -> void:
	print("返し潮の灯台の敗北・撤退　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0 or _passed != 52))
