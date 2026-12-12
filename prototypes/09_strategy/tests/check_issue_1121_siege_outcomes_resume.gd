# 移設した返し潮の灯台を通常登録し、東西の攻城決着と戦果画面からの再開を照合する。
# 野戦・道の選択・城の浮上は既存の手動撤退受入と同じ経路を通す。
extends "res://tests/check_issue_1121_siege_withdraw_resume.gd"

const KEEP := "tide_keep"
const VERDICTS := {"win": "勝利！", "loss": "敗北……", "timeout": "時間切れ"}
const LINES := {
	"w": {"win": "灯は岸に置こう。だれが舟を持っていても、夜には同じ光が見える。",
		"loss": "橋板は流された。船渠の灯だけは消すまい。", "timeout": "合図が三つだった。刻限だ。引き潮を待とう。"},
	"e": {"win": "三つ目の灯は城に残す。帰る人が、海からも山からも見つけられるように。",
		"loss": "城の門は閉じた。山道だけは麓まで守ろう。", "timeout": "退路の三灯が消える時刻だ。負傷者と一緒に帰る。"},
}


# 隔離プロフィールを作る親の試験から、保存なしとF5再開の決着を同じ構造で返す。
func _retreat(west: bool, save_result: bool) -> Dictionary:
	var outcomes := {}
	for outcome: String in ["win", "loss", "timeout"]:
		var result := await _siege_outcome(west, outcome, save_result)
		if result.is_empty():
			return {}
		outcomes[outcome] = result
	return outcomes


# 正規の出撃から戦果へ戻り、戦略状態と勢力別の結末を保存なしと再開で比べる。
func _siege_outcome(west: bool, outcome: String, save_result: bool) -> Dictionary:
	var prefix := "w" if west else "e"
	var direction := "west" if west else "east"
	var faction := "boat_union" if west else "beacon_watch"
	var field := "west_reed" if west else "east_flat"
	var slip := "west_slip" if west else "east_slip"
	var other_slip := "east_slip" if west else "west_slip"
	var main := ["saya", "w_line"] if west else ["toma", "e_line"]
	var chapter := prefix + "_siege"
	var label := "%s %s %s" % [direction, outcome, "F5" if save_result else "対照"]
	var bridge := root.get_node("Bridge")
	var game := await _open_registered_title()
	if game == null:
		return {}
	var save: String = bridge.save_path(0)
	if not _check(bridge.game_profile == _game_id and not bridge.trial_play
			and save.begins_with("user://game_saves/" + _game_id + "/") and not FileAccess.file_exists(save)
			and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_" + faction),
			label + "：移設先の通常タイトルで空の枠から開始"):
		return {}
	game = await _open_siege_route(game, prefix, faction, field, slip, other_slip, main)
	if game == null:
		return {}
	var prepared := _prepare_siege(game, field, slip, main)
	if prepared.is_empty():
		return {}
	var army := [prefix + "_reserve"] if outcome == "loss" else prepared
	var assault: Dictionary = game.core.make_attack(army, KEEP)
	assault.seed = 643
	var keep: Dictionary = game.core.bases[KEEP]
	if not _check(game.core.can_attack(army, KEEP).is_empty() and assault.from == slip
			and assault.defenders == ["razu", "muro"] and keep.owner == "sill_order"
			and keep.battle_time_limit_sec == 300, label + "：作品どおりの出撃元・守備隊・制限時間"):
		return {}
	var participants: Array = army + assault.defenders
	var initial := _campaign_state(game, participants, KEEP)
	game._open_battle_dialog(assault, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), label + "：攻城の出撃確認から戦闘へ進む"):
		return {}
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.native != null
			and bridge.battle_request.stage.map == keep.maps.default
			and bridge.battle_request.stage.sides["0"].dir == direction, label + "：登録先の地図と正しい攻め口"):
		return {}
	var verdict := _finish_siege_battle(battle, west, outcome, save if save_result else "", label)
	if verdict.is_empty():
		return {}
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and _story_result_matches(game.core.story, chapter, outcome)
			and game._story_view == null and game.dialog != null
			and _displays(game.dialog, "%s　%s の戦い" % [
				"時間切れ　攻め側は引き上げ" if outcome == "timeout" else VERDICTS[outcome], keep.name])
			and bridge.battle_request.is_empty() and bridge.battle_result.is_empty(),
			label + "：Enterから戦略の戦果画面へ戻り、決着を一度適用"):
		return {}
	var result := _campaign_state(game, participants, KEEP)
	if not _check_applied_siege(game, assault, verdict, initial, result, outcome, label):
		return {}
	if save_result:
		if not await _reopen_result(bridge, save, participants, result, prefix, outcome, label):
			return {}
		if not _check(DirAccess.remove_absolute(save) == OK, label + "：試験専用の戦果枠を片づける"):
			return {}
	else:
		if not _check(_press(game.dialog, "閉じる [Esc]"), label + "：保存せずに戦果を閉じる"):
			return {}
		var deadline := Time.get_ticks_msec() + 10000
		while game._story_view == null and Time.get_ticks_msec() < deadline:
			await process_frame
		if not _finish_siege_story(game, prefix, outcome, participants, result, label):
			return {}
	print("REGISTERED_SIEGE_OUTCOME %s ticks=%d owner=%s" % [label, int(verdict.ticks), result.owner])
	return {"battle": verdict, "strategy": result}


# 実時間を待たずにネイティブ戦闘の刻みを進める。待機では攻め手の自動前進を切る。
func _finish_siege_battle(battle: Node, west: bool, outcome: String, save: String, label: String) -> Dictionary:
	battle.paused = true
	var sim = battle.sim
	var bridge := root.get_node("Bridge")
	var deployment: Rect2i = sim.map.deploy[0 if west else 1].rect
	var vanguard: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var limit: int = sim.time_limit_ticks()
	if not _check(deployment.has_point(Vector2i(sim.pos[vanguard])) and limit == 300 * sim.rate(),
			label + "：先頭の隊長は自陣から出撃し、300秒の期限をエンジンが使う"):
		return {}
	sim.set_auto(0, outcome != "timeout")
	for _step in 6:
		if sim.winner != -1 or sim.native_tick >= 6:
			break
		sim.step()
	if not _check(sim.native_tick == 6 and sim.winner == -1, label + "：出撃後に戦闘が進行中"):
		return {}
	var active_hash := ""
	if not save.is_empty():
		_send_key(KEY_F5)
		var active: Variant = Loader.load_json(save)
		if not _check(active is Dictionary and active.get("game_profile") == _game_id
				and active.get("active_battle", {}).get("tick") == sim.tick and sim.winner == -1,
				label + "：進行中のF5で実戦の途中状態を保存"):
			return {}
		active_hash = FileAccess.get_sha256(save)
	for _step in range(sim.native_tick, limit):
		if sim.winner != -1:
			break
		sim.step()
	battle._process(0.0)
	var winner: int = {"win": 0, "loss": 1, "timeout": BattleTime.TIMEOUT_WINNER}[outcome]
	if not _check(sim.winner == winner and battle.end_label.visible and VERDICTS[outcome] in battle.end_label.text
			and (sim.native_tick == limit if outcome == "timeout" else sim.native_tick < limit),
			"%s：ネイティブ判定と画面表示（%d/%d刻み 判定%d）" % [label, sim.native_tick, limit, sim.winner]):
		return {}
	if not save.is_empty():
		_send_key(KEY_F5)
		if not _check(FileAccess.get_sha256(save) == active_hash
				and battle._save_status.text == "進行中の戦略戦闘を保存できます。",
				label + "：決着直後のF5は途中枠を上書きしない"):
			return {}
	var troops := {}
	var owners: Array = bridge.battle_request.stage._owners
	for slot in owners.size():
		var squad: int = sim.stage_squad_ids[slot]
		var withdrawn: PackedInt32Array = sim.squad_withdrawal(squad)
		if sim.squad_alive[squad] == 0 and not withdrawn.is_empty():
			troops[owners[slot]] = int(withdrawn[1])
		else:
			var count := 0
			for soldier: int in sim.squad_members[squad].slice(1):
				count += int(sim.alive[soldier])
			troops[owners[slot]] = count
	var ticks: int = sim.tick
	_enter()
	var verdict: Dictionary = bridge.battle_result.duplicate(true)
	if not _check(verdict.get("winner") == ("attack" if outcome == "win" else "defend")
			and verdict.get("ticks") == ticks and verdict.get("timeout", false) == (outcome == "timeout")
			and not verdict.get("retreat", false) and verdict.get("survivors", {}).size() == troops.size(),
			label + "：Enterが実戦の勝者・刻み・結果種別を引き渡す"):
		return {}
	for id: String in troops:
		if not _check(verdict.survivors.get(id, {}).get("troops") == troops[id],
				label + "：戦果の兵数が戦場の生存兵と一致　" + id):
			return {}
	return verdict


# 戦果の適用直後に領有、資金、生存兵、経験値、戦果行を元の状態と照合する。
func _check_applied_siege(game: Node, assault: Dictionary, verdict: Dictionary, initial: Dictionary,
		result: Dictionary, outcome: String, label: String) -> bool:
	var won := outcome == "win"
	var attacker: String = game.core.faction_name(assault.attacker)
	var castle: String = game.core.bases[KEEP].name
	var log_message: String = {
		"win": "%s が %s を攻め落とした",
		"loss": "%s は %s の守りを破れなかった",
		"timeout": "%s は時間切れで %s から引き上げた",
	}[outcome] % [attacker, castle]
	if not _check(result.owner == (assault.attacker if won else initial.owner)
			and result.money == initial.money and result.defender_money == initial.defender_money
			and result.keep_money == initial.keep_money and result.logs.count(log_message) == initial.logs.count(log_message) + 1,
			label + "：領有と各勢力の資金、今回の戦果行1件"):
		return false
	var ok := true
	for id: String in assault.attackers + assault.defenders:
		var survived: Dictionary = verdict.survivors[id]
		var attacks: bool = id in assault.attackers
		var returned: bool = survived.leader and not survived.get("withdrawn", false)
		var rewarded := (attacks == won) and returned
		var xp: int = initial[id][3]
		var level: int = initial.levels[id]
		if rewarded:
			xp += int(game.core.rules.get("exp_per_win", 1))
			if xp >= int(game.core.rules.get("exp_per_level", 3)):
				xp = 0
				level += 1
		var expected_base: String = KEEP
		var expected_troops: int = survived.troops
		if attacks:
			expected_base = KEEP if won and returned else assault.from
		elif won:
			# 潮門衆は中立勢力なので、失った城にいた隊は戦果から消える。
			expected_base = ""
			expected_troops = 0
		ok = _check(result[id][0] == expected_base and result[id][1] == expected_troops
				and result[id][2] == (attacks or initial[id][2])
				and result[id][3] == xp and result.levels[id] == level,
				label + "：戦果反映後の行き先・兵数・行動済み・経験値・レベル　" + id) and ok
	return ok


# 戦果後の保存と二度の再開で、戦闘や戦果を適用し直さず同じ結末へ進む。
func _reopen_result(bridge: Node, save: String, participants: Array, result: Dictionary,
		prefix: String, outcome: String, label: String) -> bool:
	var chapter := prefix + "_siege"
	if not _check(_saved_result_matches(Loader.load_json(save), chapter, outcome),
			label + "：Enterで途中枠を戦果反映済みの枠に更新"):
		return false
	if not _check(DirAccess.remove_absolute(save) == OK and not FileAccess.file_exists(save),
			label + "：途中枠から更新された試験枠を空けて、戦果画面のF5を独立に検証"):
		return false
	_send_key(KEY_F5)
	await process_frame
	if not _check(_saved_result_matches(Loader.load_json(save), chapter, outcome),
			label + "：戦略の戦果画面でF5し、同じ登録先へ決着を保存"):
		return false
	var digest := FileAccess.get_sha256(save)
	for attempt in range(1, 3):
		var game := await _open_registered_title()
		var attempt_label := "%s 再開%d" % [label, attempt]
		if game == null or not _check(_press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
				attempt_label + "：通常タイトルの続きから戦果枠を選ぶ"):
			return false
		await process_frame
		if not _check(bridge.save_path(0) == save and FileAccess.get_sha256(save) == digest
				and bridge.battle_request.is_empty() and bridge.battle_result.is_empty(),
				attempt_label + "：同じ枠を再開し、戦闘や保存の書き換えを起こさない"):
			return false
		if not _finish_siege_story(game, prefix, outcome, participants, result, attempt_label):
			return false
	return true


# 保存した枠の作品・シナリオ・結果を、起動経路と今回の攻城条件から照合する。
func _saved_result_matches(record: Variant, chapter: String, outcome: String) -> bool:
	return record is Dictionary and record.get("game_profile") == _game_id and record.get("game_scenario") == "returning" \
		and not record.has("active_battle") and _story_result_matches(record.get("story", {}), chapter, outcome)


# どの結果でも当該拠点の攻城章にだけ決着が記録される。
func _story_result_matches(story: Dictionary, chapter: String, outcome: String) -> bool:
	return story.get("event") == chapter and story.get("base") == KEEP and story.get("waiting") == true \
		and story.get("battle_won") == (outcome == "win") and not story.has("battle_withdrew") \
		and story.get("battle_timed_out", false) == (outcome == "timeout")


# 画面で攻城専用分岐と勢力別の台詞を読み、結末を閉じても戦果の値が同じことを調べる。
func _finish_siege_story(game: Node, prefix: String, outcome: String, participants: Array,
		result: Dictionary, label: String) -> bool:
	var branch := prefix + "_siege_" + outcome + ("_result" if outcome == "win" else "")
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == branch
			and not game.core.story.has("battle_won") and not game.core.story.has("battle_timed_out")
			and not game.core.story.has("battle_withdrew") and _campaign_state(game, participants, KEEP) == result,
			label + "：戦果を消費して攻城専用分岐へ進み、領有・資金・兵・経験値・履歴を保持"):
		return false
	var end_node := branch + "_end"
	var end_text := ("敗北。" if outcome == "loss" else "時間切れ。") + "生存者は出撃元へ帰還した。"
	if outcome == "win":
		if not _check(_displays(story, "灯台城を確保した。") and _press(story, "閉じる")
				and game.core.story.event == ("w_end_open" if prefix == "w" else "e_end_three"),
				label + "：領有に一致する勝利画面から勢力固有の最終章へ進む"):
			return false
		story = game._story_view
		end_node = "ending"
		end_text = "返し潮の灯台　終"
	var speaker := "櫂のサヤ" if prefix == "w" else "灯守のトウマ"
	if not _check(story != null and _displays(story, speaker) and _displays(story, LINES[prefix][outcome])
			and _press(story, "次へ") and story.flow.current_id == end_node and _displays(story, end_text),
			label + "：勢力別の話者と台詞から決着専用の結末へ進む"):
		return false
	return _check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null
			and _campaign_state(game, participants, KEEP) == result, label + "：結末を閉じても戦果は一度分のまま")


# 既存の比較項目に双方のレベル・戦果の履歴・戦闘の事実を含める。
func _campaign_state(game: Node, participants: Array, target: String) -> Dictionary:
	var result := super._campaign_state(game, participants, target)
	var levels := {}
	for id: String in participants:
		levels[id] = game.core.persons[id].level
	result.levels = levels
	result.logs = game.core.log_lines.duplicate()
	result.facts = game.core.last_battle_facts.duplicate(true)
	return result
