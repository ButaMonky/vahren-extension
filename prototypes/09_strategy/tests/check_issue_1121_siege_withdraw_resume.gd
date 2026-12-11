# 移設した返し潮の灯台で東西の城を公開し、攻城撤退後の通常再開を照合する。
extends "res://tests/check_issue_1121_withdraw_resume.gd"


# 通常タイトルから同じ勢力を選び、野戦勝利と選択肢を経て城へ出撃する。
func _retreat(west: bool, save_result: bool) -> Dictionary:
	var prefix := "w" if west else "e"
	var direction := "west" if west else "east"
	var faction := "boat_union" if west else "beacon_watch"
	var field := "west_reed" if west else "east_flat"
	var slip := "west_slip" if west else "east_slip"
	var other_slip := "east_slip" if west else "west_slip"
	var main := ["saya", "w_line"] if west else ["toma", "e_line"]
	var target := "tide_keep"
	var bridge := root.get_node("Bridge")
	var game := await _open_registered_title()
	if game == null:
		return {}
	var save: String = bridge.save_path(0)
	if not _check(bridge.game_profile == _game_id and not bridge.trial_play
			and save.begins_with("user://game_saves/" + _game_id + "/") and not FileAccess.file_exists(save)
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_" + faction),
			direction + "：移設した作品で空の枠から開始"):
		return {}
	game = await _open_siege_route(game, prefix, faction, field, slip, other_slip, main)
	if game == null:
		return {}
	var army := _prepare_siege(game, field, slip, main)
	if army.is_empty():
		return {}
	var assault: Dictionary = game.core.make_attack(army, target)
	assault.seed = 643
	var initial := _campaign_state(game, army, target)
	var keep: Dictionary = game.core.bases[target]
	if not _check(assault.from == slip and assault.defenders == ["razu", "muro"]
			and keep.owner == "sill_order" and keep.battle_time_limit_sec == 300,
			direction + "：公開した城の守備隊と攻城口を引き継ぐ"):
		return {}
	game._open_battle_dialog(assault, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), direction + "：攻城の出撃確認から戦闘へ進む"):
		return {}
	var battle := await _wait_for_scene(BATTLE_SCENE)
	# 同梱地図のパスは登録先で変わり得るため、拠点で解決した地図と照合する。
	if not _check(battle != null and battle.sim.native != null
			and bridge.battle_request.stage.map == keep.maps.default
			and bridge.battle_request.stage.sides["0"].dir == direction,
			direction + "：登録作品の地図と正しい攻め口で攻城する"):
		return {}
	battle.paused = true
	var sim = battle.sim
	var deployment: Rect2i = sim.map.deploy[0 if west else 1].rect
	var vanguard: int = sim.squad_leader[sim.stage_squad_ids[0]]
	if not _check(deployment.has_point(Vector2i(sim.pos[vanguard])),
			direction + "：戦場で先頭の隊長がその側の出撃区域にいる"):
		return {}
	while sim.winner == -1 and sim.tick < 6:
		sim.step()
	battle._process(0.0)
	if not _check(sim.tick >= 6 and sim.winner == -1 and "退却して戦略画面へ" in battle.hud.text,
			direction + "：攻城が続いている間に手動撤退できる"):
		return {}
	var survivors := {}
	for commander: String in army:
		var slot: int = bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, commander + "：出撃した隊を戦場で照合"):
			return {}
		var members: Array = sim.squad_members[sim.stage_squad_ids[slot]]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(sim.alive[soldier])
		survivors[commander] = count
	_enter()
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.event == prefix + "_siege"
			and game.core.story.get("battle_withdrew") == true and game.core.story.get("battle_won") == false
			and not game.core.story.get("battle_timed_out", false), direction + "：攻城の手動撤退として戦果へ戻る"):
		return {}
	var result := _campaign_state(game, army, target)
	_check(result.owner == "sill_order" and result.withdraw_logs == initial.withdraw_logs + 1,
		direction + "：城の領有を維持し、撤退の戦果を一件だけ記録")
	for commander: String in army:
		_check(survivors[commander] > 0 and result[commander] == [slip, survivors[commander], true, initial[commander][3]],
			commander + "：生存兵と経験値を保って自陣の桟橋に帰る")
	var branch := prefix + "_siege_retreat"
	if save_result:
		game = await _resume_retreat(game, bridge, save, army, target, result, branch)
		if game == null:
			return {}
	elif not _check(_press(game.dialog, "閉じる [Esc]"), direction + "：対照では戦果を直接閉じる"):
		return {}
	var deadline := Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	var speaker := "櫂のサヤ" if west else "灯守のトウマ"
	var line := "水が上がる。足場が残るうちに舟を引け。" if west else "この先は足が届かない。合図を返しながら尾根へ戻れ。"
	if not _check(story != null and story.flow.current_id == branch and _displays(story, speaker) and _displays(story, line),
			direction + "：野戦と異なる攻城撤退の話者と台詞"):
		return {}
	if not _check(_press(story, "次へ") and story.flow.current_id == branch + "_end"
			and _displays(story, "撤退。生存者は出撃元へ帰還した。"), direction + "：攻城撤退専用の結末へ進む"):
		return {}
	_check(_press(story, "閉じる") and game.core.story.is_empty() and _campaign_state(game, army, target) == result,
		direction + "：戦略へ戻っても戦果履歴と道は変わらない")
	if save_result:
		_check(DirAccess.remove_absolute(save) == OK, "試験専用の枠を片づける")
	print("REGISTERED_SIEGE_WITHDRAW ", faction, " ", save_result, " ", JSON.stringify(result))
	return {"result": result, "branch": branch, "line": line}


# 元の野戦・開通・浮上の処理を通し、試験から城や道を公開しない。
func _open_siege_route(game: Node, prefix: String, faction: String, field: String, slip: String, other_slip: String, main: Array) -> Node:
	if not _check(not game.core.is_base_visible("tide_keep") and not game.core.roads[field].has(slip)
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == field, prefix + "：城が伏せられたまま野戦の出撃待ちへ進む"):
		return null
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	var attack: Dictionary = game.core.make_attack(main, field)
	attack.seed = 643
	var stage := Battle.build_stage(game.core, attack, "attack")
	game = await _fight_and_return(game, attack, stage)
	if not _check(game != null and game.core.bases[field].owner == faction
			and _press(game._story_view, "閉じる"), prefix + "：野戦勝利後に再開発章へ進む"):
		return null
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "地図を見直す")
			and _press(game._story_view, "次へ") and not game.core.roads[field].has(slip),
			prefix + "：「地図を見直す」では山道が閉じたまま"):
		return null
	if not _check(_press(game._story_view, "道を開く") and _press(game._story_view, "次へ")
			and _press(game._story_view, "閉じる") and game._story_view.flow.current_id == "watch_takeover_scene"
			and game.core.roads[field].has(slip) and not game.core.is_base_visible("tide_keep"),
			prefix + "：「道を開く」で自陣の山道を開通し、浮上前は城を隠す"):
		return null
	if not _check(_press(game._story_view, "次へ") and game._story_view.flow.current_id == prefix + "_fortress_rise"
			and _press(game._story_view, "次へ") and game._story_view.flow.current_id == prefix + "_landing_notice"
			and game.core.is_base_visible("tide_keep") and game.core.bases.tide_keep.revealed_from == slip
			and game.core.roads[slip].has("tide_keep") and not game.core.roads[other_slip].has("tide_keep"),
			prefix + "：浮上後に城と選んだ桟橋だけ公開する"):
		return null
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("waiting") and game.core.story.get("base") == "tide_keep",
			prefix + "：通常の攻城章から出撃待ちへ進む"):
		return null
	return game


# 攻城側の戦果に加えて、浮上によって開いた道と城の守備勢力の資金も保存比較に含める。
func _campaign_state(game: Node, army: Array, target: String) -> Dictionary:
	var result := super._campaign_state(game, army, target)
	result.keep_money = game.core.faction("sill_order").money
	result.keep_visible = game.core.is_base_visible(target)
	result.west_open = game.core.roads.west_slip.has(target)
	result.east_open = game.core.roads.east_slip.has(target)
	return result
