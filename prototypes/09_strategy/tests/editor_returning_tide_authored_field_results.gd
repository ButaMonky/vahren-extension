# 作者が空の作品から作り、移した台本で敗北・撤退・時間切れの実戦を通す。
extends "res://tests/editor_returning_tide_author_events.gd"

const BattleTime := preload("res://scripts/battle_time.gd")
const ROUTES := [
	{"side": "boat_union", "town": "west_quay", "field": "west_reed", "prefix": "w", "loss_unit": "fumi", "army": ["saya", "w_line"]},
	{"side": "beacon_watch", "town": "east_lodge", "field": "east_flat", "prefix": "e", "loss_unit": "sui", "army": ["toma", "e_line"]},
]


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
		_check(root.size == Vector2i(1920, 1080), "実画面が1920×1080")
	var received := OS.get_environment("VAHREN_CAMPAIGN_RECEIVED")
	if received.is_empty():
		await super._run()
		return
	await _play_received_package(received)
	print("別ホストでの野戦の分岐　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _verify_exported_play(path: String) -> void:
	for route: Dictionary in ROUTES:
		for result in ["loss", "retreat"]:
			await _play_field_result(path, route, result)
	var timed_path := await _make_timed_copy(path)
	if not timed_path.is_empty():
		for route: Dictionary in ROUTES:
			await _play_field_result(timed_path, route, "timeout")
	_bridge.core = null


# 時間切れを待てる短い版を、移した作品と同じ素材フォルダに別名で保存する。
func _make_timed_copy(path: String) -> String:
	var game := await _title()
	game.set_process(false)
	if not _check(_press(game.dialog, "戦略地図を作る"), "時間切れ用の作者画面を開く"):
		return ""
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), "時間切れ用に配布作品を選ぶ"):
		return ""
	_last_file(editor).file_selected.emit(path)
	await process_frame
	for route: Dictionary in ROUTES:
		var id: String = _made_bases[route.field]
		var base: Dictionary = editor.doc.get_base(id)
		_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(base.x, base.y)))
		var timer := editor.find_child("StrategyBattleTimeLimit", true, false) as SpinBox
		if not _check(editor.selected == id and timer != null and timer.value == 180.0,
				route.field + "：野戦を選び作者の制限180秒を確認する"):
			return ""
		timer.value = 2.0
		_check(base.battle_time_limit_sec == 2, route.field + "：作者画面で制限を2秒にする")
	if not _check(_press(editor, "名前を付けて保存…"), "点検用に別名で保存を開く"):
		return ""
	var timed_path := path.get_base_dir().path_join("時間切れ点検.json")
	_last_file(editor).file_selected.emit(timed_path)
	await process_frame
	return timed_path if _check(FileAccess.file_exists(timed_path), "点検用の別ファイルを同じ配布フォルダに保存する") else ""


func _play_field_result(path: String, route: Dictionary, result: String) -> void:
	var heading: String = route.side + " " + result
	var game := await _title()
	game.set_process(false)
	if not _check(_press(game.dialog, "戦略地図を作る"), heading + "：タイトルから作者画面を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), heading + "：配布作品を選択する"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	var faction: String = _made_factions[route.side]
	var faction_name: String = _entry(_reference.factions, route.side).name
	var origin: String = _made_bases[route.town]
	var target: String = _made_bases[route.field]
	var owner: String = _made_factions.shore_watch
	var chapter: String = route.prefix + "_field"
	var nodes: Dictionary = _node_ids[chapter]
	if not _check(editor.doc.data.get("portable_assets", 0) == 1 and _press(editor, "試遊")
			and _press(game.dialog, faction_name + "　（", true) and game.core.player_faction() == faction,
			heading + "：移した作品で勢力を選ぶ"):
		return
	if not _check(game.core.story.event == _chapter_ids[chapter]
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("waiting") and game.core.story.base == target,
			heading + "：作者が接続した野戦の出撃待ちへ"):
		return
	var army: Array = [route.loss_unit] if result == "loss" else route.army
	if not _check(game.core.can_attack(army, target).is_empty() and game.core.bases[target].owner == owner,
			heading + "：作者の道と編成で出撃できる"):
		return
	var attack: Dictionary = game.core.make_attack(army, target)
	attack.seed = 643
	if not _check(attack.from == origin and attack.defender == owner and not attack.defenders.is_empty(),
			heading + "：出撃元と守備側を照合する"):
		return
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), heading + "：通常野戦へ"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	var sim = battle.sim
	var limit := 60 if result == "timeout" else 5400
	if not _check(sim.native != null and int(sim.time_limit_ticks()) == limit, heading + "：保存した制限時間でネイティブ戦闘"):
		return
	if result == "loss":
		sim.set_auto(0, true)
	if result != "retreat":
		while sim.winner == -1 and sim.tick < sim.time_limit_ticks():
			sim.step()
	battle._process(0.0)
	var expected: int = {"loss": 1, "retreat": -1, "timeout": BattleTime.TIMEOUT_WINNER}[result]
	print("%s　勝者%d、%d刻み" % [heading, sim.winner, sim.tick])
	if not _check(sim.winner == expected and (result != "timeout" or sim.tick == limit),
			heading + "：戦闘エンジンが該当する結果を返す"):
		return
	var text: String = {"loss": "敗北", "retreat": "退却して戦略画面へ", "timeout": "守り側の勝ち"}[result]
	_check(text in (battle.hud.text if result == "retreat" else battle.end_label.text),
		heading + "：戦闘画面で結果を確認できる")
	var survivors := {}
	for commander: String in army:
		var slot: int = _bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, heading + "：編成と戦場の隊を照合　" + commander):
			return
		var squad: int = sim.stage_squad_ids[slot]
		var members: Array = sim.squad_members[squad]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(sim.alive[soldier])
		survivors[commander] = count
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter)
	for frame in 60:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/strategy.tscn":
			break
	if not _check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/strategy.tscn",
			heading + "：Enterで戦略へ戻る"):
		return
	game = current_scene
	game.set_process(false)
	_check(game.core.bases[target].owner == owner and game.core.story.get("battle_won") == false
		and bool(game.core.story.get("battle_timed_out", false)) == (result == "timeout")
		and bool(game.core.story.get("battle_withdrew", false)) == (result == "retreat"),
		heading + "：拠点の領有と結果の区別を引き継ぐ")
	for commander: String in army:
		var person: Dictionary = game.core.persons[commander]
		_check(person.base == origin and person.acted and person.troops == survivors[commander],
			heading + "：生存した兵数を出撃元へ戻す　" + commander)
	if not _check(_press(game.dialog, "閉じる [Esc]"), heading + "：結果の窓を閉じる"):
		return
	game._process(0.0)
	var story: Control = game._story_view
	var dialogue_id := chapter + "_" + result
	var end_id := dialogue_id + "_end"
	var reference := _entry(_reference.events, chapter)
	if not _check(story != null and story.flow.current_id == nodes[dialogue_id]
			and _shows(story, _entry(reference.nodes, dialogue_id).text),
			heading + "：新しく作ったIDの会話へ分岐する"):
		return
	if not _check(_press(story, "次へ") and story.flow.current_id == nodes[end_id]
			and _shows(story, _entry(reference.nodes, end_id).text),
			heading + "：その結果専用の結末を画面に表示する"):
		return
	_check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null,
		heading + "：結末を閉じて戦略地図へ戻る")


func _shows(node: Node, expected: String) -> bool:
	if node is Label and node.is_visible_in_tree() and node.text == expected:
		return true
	for child in node.get_children():
		if _shows(child, expected):
			return true
	return false
