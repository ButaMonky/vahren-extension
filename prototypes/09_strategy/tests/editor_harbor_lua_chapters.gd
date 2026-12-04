# 同梱の港の作品を通常タイトルから遊び、野戦の結果をLuaで次章に渡して結末まで進める。
extends "res://tests/editor_harbor_field_and_siege.gd"

const FLOW := preload("res://scripts/strategy/scenario_event.gd")
const ENTRY := "「潮を越えて、石の砦へ」を遊ぶ"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("case="):
			_route = arg.trim_prefix("case=")
	_small = _route == "east"
	if _check(ROUTES.has(_route), "西の勝利か東の敗北を選ぶ") and _check(
		not FileAccess.file_exists(_bridge.save_path(0)), "独立した空のプロフィールで始める"
	):
		if _check_authored_routes():
			await _play_shipped_campaign()
	var expected_minimum := 20 if _small else 36
	_check(_passed >= expected_minimum, "予定の実戦と結末の確認まで到達する")
	print("港の戦闘後のLua分岐　成功 %d、失敗 %d" % [_passed, _failed])
	print("戦闘記録 ", JSON.stringify(_battle_results))
	quit(int(_failed != 0))


func _check_authored_routes() -> bool:
	var doc: Dictionary = Loader.load_json(CAMPAIGN)
	var valid := true
	for side: String in ROUTES:
		var chapters: Array = doc.events.filter(func(chapter): return chapter.id == side + "_field_chapter")
		var fights: Array = chapters[0].nodes.filter(func(node): return node.kind == "battle")
		var fight: Dictionary = fights[0]
		var conditions: Array = chapters[0].nodes.filter(func(node): return node.id == fight.win and node.kind == "branch")
		if not _check(fight.win == fight.lose and conditions.size() == 1,
			"両方の勝敗を作者が編集できる一つのLua場面に渡す " + side
		):
			valid = false
			continue
		var condition: Dictionary = conditions[0]
		var faction: String = ROUTES[side][0]
		var facts := {"faction": faction, "battle": "win", "world": {"base_owners": {fight.base: faction}}}
		var capture = FLOW.evaluate_condition(condition.lua, facts)
		facts.world.base_owners[fight.base] = "wild"
		var wrong_owner = FLOW.evaluate_condition(condition.lua, facts)
		facts.world.base_owners[fight.base] = faction
		facts.battle = "lose"
		var defeat = FLOW.evaluate_condition(condition.lua, facts)
		valid = _check(condition.yes == "won" and condition.no == "lost" and capture is bool and capture
			and wrong_owner is bool and not wrong_owner and defeat is bool and not defeat, "勝敗と領有の両方を読む " + side) and valid
	return valid


func _play_shipped_campaign() -> void:
	var game := await _title()
	var faction: String = ROUTES[_route][0]
	var label: String = ROUTES[_route][1]
	if not _check(_press(game.dialog, ENTRY) and _press(game.dialog, label + "　（", true)
		and game.core.player_faction() == faction and game.core.scenario.name == CAMPAIGN_TITLE
		and game.core.story.get("event") == _route + "_field_chapter", "同梱作品の勢力を通常タイトルから選ぶ"):
		return
	var field := _route + "_field"
	if not await _accept_mission(game, field, true):
		return
	var field_party: Array = [_route + "_scout"] if _small else [_route + "_vanguard", _route + "_guard"]
	game = await _battle_round(game, field, field_party, false, not _small)
	if game == null:
		return
	var field_ending := _route + ("_harbor_return" if _small else "_siege_chapter")
	game = await _result_chapter(game, field, field_ending)
	if not _check(game != null and game.core.story.get("context", {}).get("battle") == ("lose" if _small else "win"),
		"決着後の通常ロードでLuaの行き先と戦闘結果を次章に渡す"):
		return
	if _small:
		_check(game.core.persons[field_party[0]].base == _route + "_port", "敗れた先触れは港に戻る")
		await _close_and_resume_ending(game, field, field_party)
		return
	var castle := _route + "_castle"
	if not await _accept_mission(game, castle, false):
		return
	var reserve: Array = []
	for i in range(1, 14):
		reserve.append("%s_siege_%02d" % [_route, i])
	game = await _battle_round(game, castle, reserve, true, true)
	if game == null:
		return
	game = await _result_chapter(game, castle, _route + "_castle_ending")
	if _check(game != null, "Luaで選んだ攻城章を経て勝利の結末に着く"):
		await _close_and_resume_ending(game, castle, field_party + reserve)


func _close_and_resume_ending(game: Node, target: String, party: Array) -> void:
	var state := _progress(game, target, party)
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "閉じる")
		and game.core.story.is_empty() and _progress(game, target, party) == state,
		"結末を閉じ、領地と経験値を再適用しない"):
		return
	_key(KEY_F5)
	game = await _title()
	_check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and game.core.story.is_empty() and _progress(game, target, party) == state,
		"結末後から通常ロードしても同じ領地・経験値を保つ")
