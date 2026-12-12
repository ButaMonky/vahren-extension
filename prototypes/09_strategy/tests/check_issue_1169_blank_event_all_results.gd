# 同じ白紙制作作品で、勝敗だけでなく撤退と時間切れを作者の結末まで通す。
extends "res://tests/check_issue_1169_blank_event_release.gd"

const BattleTime := preload("res://scripts/battle_time.gd")
const LIMIT_SECONDS := 18
const WITHDRAW_TEXT := "号令で引き返し、全員で西の草原に戻った。"
const TIMEOUT_TEXT := "刻限の鐘で戦いを終え、西の草原に戻った。"


# 既存の勝敗と選択に、二つの専用結末を実際の作者操作で足す。
func _author_events(editor: Control) -> bool:
	if not await super._author_events(editor):
		return false
	for point: Vector2 in BASE_POINTS:
		_click(editor.map_canvas, editor.map_canvas.map_to_local(point))
		await process_frame
		var field := editor.find_child("StrategyBattleTimeLimit", true, false) as SpinBox
		if not _check(field != null, "拠点の制限時間欄を開く"):
			return false
		field.value = LIMIT_SECONDS
	if not _check(editor.doc.data.bases.all(func(base: Dictionary) -> bool:
		return int(base.get("battle_time_limit_sec", 0)) == LIMIT_SECONDS), "作者画面で両拠点の制限時間を保存する"):
		return false
	if not _check(_press(editor, "イベントを作る"), "二つの決着を編集する"):
		return false
	var events := editor.get_child(-1)
	if not _check(_pick_text(events._events, "%sの道" % FACTIONS[0]), "西側の開始イベントを選ぶ"):
		return false
	_selected_row(events._nodes, "戦闘", "草原への出撃")
	if not _check(events._node().get("kind") == "battle" and _add_outcome(events, "撤退の結末", WITHDRAW_TEXT)
		and _add_outcome(events, "時間切れの結末", TIMEOUT_TEXT), "同じ戦闘に二つの専用結末を作る"):
		return false
	_selected_row(events._nodes, "戦闘", "草原への出撃")
	if not _check(_pick_text(events._fields.find_child("BattleRetreatLink", true, false), "結末　撤退の結末")
		and _pick_text(events._fields.find_child("BattleTimeoutLink", true, false), "結末　時間切れの結末"),
		"出撃から撤退と時間切れへ別々につなぐ"):
		return false
	for outcome: String in ["撤退した場合", "時間切れ（攻め側）"]:
		if not await _preview_outcome(events, outcome, WITHDRAW_TEXT if outcome == "撤退した場合" else TIMEOUT_TEXT):
			return false
	_press(events, "地図に戻る")
	await process_frame
	return true


# 場面の追加と本文入力をエディターの欄から行う。
func _add_outcome(events: Node, title: String, body: String) -> bool:
	if not (_pick_id(events._new_kind, "end") and _press(events, "場面を足す")
		and _edit_line(events._fields, "場面名", title)):
		return false
	_edit_area(events._fields, "結末", body)
	return events._node().get("text") == body


# 実戦と照合するため、冒頭の会話と選択から下見で同じ結末を開く。
func _preview_outcome(events: Node, option: String, ending: String) -> bool:
	if not _check(_press(events, "冒頭から下見") and is_instance_valid(events._preview), "追加した分岐を冒頭から下見する"):
		return false
	var view: Control = events._preview
	var matched := _check(_show_choice(view) and _press(view, "出撃する") and _press(view, option)
		and _shows(view, ending) and _press(view, "閉じる"), "下見で専用の結末を表示する " + option)
	await process_frame
	return matched


# 基底試験が勝敗を確認した登録作品のまま、撤退と時間切れにも進む。
func _play(path: String, side: int) -> void:
	await super._play(path, side)
	if side != 0 or _played != 1:
		return
	for timed_out: bool in [false, true]:
		if not await _play_other_result(timed_out):
			return


# 通常の出撃を経て実戦で決着させ、同じF5枠を二度開いて戦果を照合する。
func _play_other_result(timed_out: bool) -> bool:
	var target := _bases[1]
	var source := _bases[0]
	var game := await _registered_title()
	if not _check(game != null and _named(game, "GameMenuNew") and _named(game, "GameFaction_" + _factions[0])
		and _show_choice(game._story_view) and _press(game._story_view, "出撃する")
		and _press(game._story_view, "戦略地図へ"), "同じ移設作品の通常タイトルから出撃章を開く"):
		return false
	var deadline := Time.get_ticks_msec() + 6000
	while not game.core.is_player_turn() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(game.core.is_player_turn() and game.core.bases[target].battle_time_limit_sec == LIMIT_SECONDS,
		"作者が保存した制限時間が移設先でも有効"):
		return false
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	_click(game.overlay, game.base_pos(source))
	await process_frame
	if not _check(_click_item(game.person_list, _people[0]) and _press(game, "出撃"), "部隊を選び相手拠点へ出撃する"):
		return false
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "出撃確認から実戦に入る"):
		return false
	var initial := _settled_state(game, target)
	var battle := await _wait_for_result_scene("res://scenes/main.tscn")
	if not _check(battle != null, "通常の戦闘画面へ移る"):
		return false
	battle.paused = true
	var sim = battle.sim
	if not _check(sim.native != null and sim.time_limit_ticks() == LIMIT_SECONDS * 30
		and String(_bridge.battle_request.stage.map).begins_with(_folder.path_join("登録の移設先") + "/"),
		"移設先の地図でネイティブ戦闘と制限時間を使う"):
		return false
	# 時間切れの対照では攻め込まず、移動命令で相手との距離を取る。
	var player_squad: int = sim.stage_squad_ids[0]
	var goal_tick: int = sim.time_limit_ticks() if timed_out else 6
	for step in goal_tick:
		if sim.winner != -1 or sim.tick >= goal_tick:
			break
		if timed_out and step % 150 == 0:
			sim.order_move(player_squad, Vector2(2.0, 2.0 if step % 300 == 0 else 21.0))
		sim.step()
	battle._process(0.0)
	if not _check(sim.tick == goal_tick and sim.winner == (BattleTime.TIMEOUT_WINNER if timed_out else -1),
		"操作した決着に対応する戦闘状態を確認する"):
		print("OTHER_RESULT ", timed_out, " tick=", sim.tick, " winner=", sim.winner)
		return false
	var survivors := 0
	var members: Array = sim.squad_members[player_squad]
	for soldier: int in members.slice(1):
		survivors += int(sim.alive[soldier])
	_key(KEY_ENTER)
	game = await _wait_for_result_scene("res://scenes/strategy.tscn")
	if not _check(game != null, "戦果画面へ移る"):
		return false
	var settled := _settled_state(game, target)
	if not _check(bool(game.core.story.get("battle_timed_out", false)) == timed_out
		and bool(game.core.story.get("battle_withdrew", false)) != timed_out
		and game.core.story.get("battle_won") == false, "撤退と時間切れを区別して戦果へ戻る"):
		return false
	var returned: Dictionary = game.core.persons[_people[0]]
	if not _check(survivors > 0 and returned.base == source and int(returned.troops) == survivors
		and returned.acted and settled.owner == initial.owner
		and settled[_people[0]][3] == initial[_people[0]][3]
		and settled.result_count == initial.result_count + 1, "生存兵・帰還先・領有・経験値と戦果一件を照合する"):
		return false
	var ending := TIMEOUT_TEXT if timed_out else WITHDRAW_TEXT
	return await _resume_other_result(game, target, settled, ending)


# 保存した戦果の同じ枠を二度開き、専用結末と戦略状態を変えずに戻る。
func _resume_other_result(game: Node, target: String, expected: Dictionary, ending: String) -> bool:
	game = await _f5_resume()
	if not _check(game != null and game._story_view != null and _shows(game._story_view, ending)
		and _bridge.battle_request.is_empty() and _settled_state(game, target) == expected,
		"通常の続きからで正しい決着の結末と戦果を開く"):
		return false
	var save: String = _bridge.save_path(0)
	var digest := FileAccess.get_sha256(save)
	game = await _registered_title()
	if not _check(game != null and _named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
		"同じ戦果の保存をもう一度開く"):
		return false
	await process_frame
	return _check(game._story_view != null and _shows(game._story_view, ending)
		and FileAccess.get_sha256(save) == digest and _settled_state(game, target) == expected
		and _press(game._story_view, "閉じる") and game.core.story.is_empty(),
		"再開を繰り返しても戦果を重複せず戦略画面へ戻る")


# 分岐で消費される旗を除き、領有・部隊・資金・戦果の履歴を記録する。
func _settled_state(game: Node, target: String) -> Dictionary:
	var state := _state(game, target)
	state.erase("story")
	state.money = [_factions[0], _factions[1]].map(func(id: String) -> int: return int(game.core.faction(id).money))
	state.acted = _people.map(func(id: String) -> bool: return bool(game.core.persons[id].acted))
	var attacker: String = game.core.faction_name(_factions[0])
	var target_name: String = game.core.bases[target].name
	var result_lines := ["%s は %s の守りを破れなかった" % [attacker, target_name],
		"%s は時間切れで %s から引き上げた" % [attacker, target_name]]
	state.result_count = game.core.log_lines.filter(func(line: String) -> bool: return line in result_lines).size()
	return state

# 自動保存済みでも、F5が既存の枠を読み返すだけで合格しないようにする。
func _f5_resume() -> Node:
	var save: String = _bridge.save_path(0)
	if FileAccess.file_exists(save):
		var parked := _folder.path_join("before-f5-%d.json" % Time.get_ticks_usec())
		if not _check(save.begins_with("user://game_saves/" + _registered + "/")
			and DirAccess.rename_absolute(ProjectSettings.globalize_path(save), parked) == OK,
			"登録作品の既存枠を退避して実F5を検査する"):
			return null
	return await super._f5_resume()


# 遷移しなかった場合も試験を終了できるようにする。
func _wait_for_result_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path:
			return current_scene
		await process_frame
	return null
