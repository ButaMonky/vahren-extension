# 移設登録した返し潮の灯台で選択の前後をF5で復帰し、攻城撤退の結末まで進む。
extends "res://tests/check_issue_1121_siege_withdraw_resume.gd"

var _save_choices := false


# 先行の攻城撤退試験の対照と再開を使い、後者だけに選択途中の保存を加える。
func _retreat(west: bool, save_result: bool) -> Dictionary:
	_save_choices = save_result
	return await super._retreat(west, save_result)


# 野戦後の分岐に実F5を挟む。道や所属は作品の台本に変更させる。
func _open_siege_route(game: Node, prefix: String, faction: String, field: String, slip: String, other_slip: String, main: Array) -> Node:
	if not _check(not game.core.is_base_visible("tide_keep") and not game.core.roads[field].has(slip)
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == field, prefix + "：野戦の出撃待ちに入る"):
		return null
	game.core.rng.seed = 643
	game.core.weather["center"] = "clear"
	var attack: Dictionary = game.core.make_attack(main, field)
	attack.seed = 643
	var stage := Battle.build_stage(game.core, attack, "attack")
	game = await _fight_and_return(game, attack, stage)
	if not _check(game != null and game.core.bases[field].owner == faction
			and _press(game._story_view, "閉じる") and _press(game._story_view, "次へ"),
			prefix + "：野戦勝利から山道の選択へ進む"):
		return null
	var choice_id := prefix + "_pass_choice"
	game = await _choice_checkpoint(game, choice_id, "")
	if game == null or not _check(_option_visible(game, "地図を見直す") and _option_visible(game, "道を開く")
			and not game.core.roads[field].has(slip) and _press(game._story_view, "地図を見直す"),
			prefix + "：開通前の選択を表示し、地図を見直す"):
		return null
	game = await _choice_checkpoint(game, prefix + "_review_pass", "wait")
	if game == null or not _check(_displays(game._story_view, "山道にはまだ杭がない。海辺を巻く道は大潮で使えない。")
			and not game.core.roads[field].has(slip) and _press(game._story_view, "次へ")
			and game._story_view.flow.current_id == choice_id and _option_visible(game, "道を開く")
			and _option_visible(game, "地図を見直す") and _press(game._story_view, "道を開く"),
			prefix + "：見直しの台詞から選択をし直して開通する"):
		return null
	game = await _choice_checkpoint(game, prefix + "_pass_open", "open")
	var other_field := "east_flat" if prefix == "w" else "west_reed"
	if game == null or not _check(game.core.roads[field].count(slip) == 1 and game.core.roads[slip].count(field) == 1
			and not game.core.roads[other_field].has(other_slip) and not game.core.roads[other_slip].has(other_field)
			and not game.core.is_base_visible("tide_keep") and _option_visible(game, "次へ")
			and game.core.faction("shore_watch").leader_person == "osagi"
			and game.core.bases.signal_post.owner == "shore_watch" and game.core.persons.ren.faction == "shore_watch",
			prefix + "：開通後は道を両方向で一つずつ開き、移管前の所属を保つ"):
		return null
	var before_transfer := _transfer_state(game)
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "閉じる"),
			prefix + "：開通の結末から移管後の会話に入る"):
		return null
	var after_transfer := _transfer_state(game)
	var transfer_choice: String = game._story_view.flow.context.get("choice", "")
	game = await _choice_checkpoint(game, "watch_takeover_scene", transfer_choice, 2)
	if game == null or not _check(_transfer_state(game) == after_transfer
			and after_transfer.leader == "haku" and after_transfer.tower == "sill_order"
			and after_transfer.ren == ["sill_order", before_transfer.ren[1], before_transfer.ren[2]]
			and after_transfer.salt == before_transfer.salt and after_transfer.osagi == before_transfer.osagi
			and after_transfer.changes == before_transfer.changes + Vector3i.ONE,
			prefix + "：指揮・合図塔・レンの移管が一件ずつで、他の所属は保たれる"):
		return null
	if not _check(_press(game._story_view, "次へ") and game._story_view.flow.current_id == prefix + "_fortress_rise"
			and _press(game._story_view, "次へ") and game._story_view.flow.current_id == prefix + "_landing_notice"
			and game.core.is_base_visible("tide_keep") and game.core.bases.tide_keep.revealed_from == slip
			and game.core.roads[slip].has("tide_keep") and not game.core.roads[other_slip].has("tide_keep"),
			prefix + "：再開後に城と自陣の攻城口だけ公開される"):
		return null
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("waiting") and game.core.story.get("base") == "tide_keep",
			prefix + "：攻城の出撃待ちまで進める"):
		return null
	return game


# 選択位置と世界の状態を保存内容・実表示・復帰後の値の三点で照合する。
func _choice_checkpoint(game: Node, node: String, choice: String, attempts := 1) -> Node:
	if not _check(game._story_view != null and game._story_view.flow.current_id == node
			and game._story_view.flow.context.get("choice", "") == choice, node + "：現在表示中の場面と選択の値"):
		return null
	if not _save_choices:
		return game
	var bridge := root.get_node("Bridge")
	var path: String = bridge.save_path(0)
	var event: String = game.core.story.event
	var before := _choice_world(game)
	var shown_text: String = game._story_view.flow.current().text
	_send_key(KEY_F5)
	await process_frame
	var record: Variant = Loader.load_json(path)
	if not _check(record is Dictionary and record.get("game_profile") == _game_id and not record.has("active_battle")
			and record.story.event == event and record.story.node == node and record.story.context.get("choice", "") == choice,
			node + "：F5の保存にも同じ場面と選択の値がある"):
		return null
	var hash_value := FileAccess.get_sha256(path)
	for attempt in attempts:
		game = await _open_registered_title()
		if game == null or not _check(_press_named(game, "GameMenuContinue") and _press(game.dialog, "すばやく 0", true),
				node + "：通常タイトルから続きの枠を開く"):
			return null
		await process_frame
		var after := _choice_world(game)
		var resumed: Control = game._story_view
		var same_save: bool = FileAccess.get_sha256(path) == hash_value and bridge.save_path(0) == path
		var same_node: bool = game.core.story.event == event and resumed != null and resumed.flow.current_id == node
		var same_choice: bool = resumed != null and resumed.flow.context.get("choice", "") == choice
		var same_text: bool = resumed != null and _displays(resumed, shown_text)
		var no_battle: bool = bridge.battle_request.is_empty()
		if not _check(same_save and same_node and same_choice and same_text and after == before and no_battle,
				node + "：保存内容と世界を変えず同じ場面に復帰"):
			print("CHECKPOINT ", node, " ", [same_save, same_node, same_choice, same_text, after == before, no_battle])
			print("BEFORE ", JSON.stringify(before))
			print("AFTER ", JSON.stringify(after))
			return null
	return game


# 選択肢のデータだけでなく、プレイヤーが押せるボタンを確認する。
func _option_visible(game: Node, caption: String) -> bool:
	for button: Button in game._story_view.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			return true
	return false


# F5の通知を除いた全履歴と、東西それぞれの道・移管状態を記録する。
func _choice_world(game: Node) -> Dictionary:
	return {"west": game.core.roads.west_reed.duplicate(), "east": game.core.roads.east_flat.duplicate(),
		"keep": game.core.is_base_visible("tide_keep"), "transfer": _transfer_state(game),
		"log": game.core.log_lines.filter(func(line: String) -> bool: return not line.contains("すばやくセーブしました"))}


# 移管の対象と対象外の両方を調べ、履歴を指揮・拠点・部隊ごとに数える。
func _transfer_state(game: Node) -> Dictionary:
	var ren: Dictionary = game.core.persons.ren
	var log_lines: Array[String] = game.core.log_lines
	var changes := Vector3i.ZERO
	for line: String in log_lines:
		changes.x += int(line.contains("の指揮を ") and line.ends_with("が引き継いだ"))
		changes.y += int(line.ends_with("へ移管された"))
		changes.z += int(line.contains("の部隊は ") and line.ends_with("へ移った"))
	return {"leader": game.core.faction("shore_watch").leader_person, "tower": game.core.bases.signal_post.owner,
		"ren": [ren.faction, ren.base, int(ren.troops)], "salt": game.core.bases.salt_store.owner,
		"osagi": game.core.persons.osagi.faction, "changes": changes}
