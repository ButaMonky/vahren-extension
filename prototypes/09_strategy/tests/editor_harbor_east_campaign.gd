# 同じ港の作品から潮道の見張り隊を選び、通常戦闘と再開を経て両方の結末を確かめる。
extends "res://tests/editor_harbor_lantern_intro.gd"

const WATCH := "harbor_watch"
const NORTH := "workshop_east"
const RIDGE := "workshop_ridge"
const ACTORS := ["marshal", "scout", "ridge_keeper"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	var save: String = _bridge.save_path(0)
	if not _check(not FileAccess.file_exists(save), "空の試験用クイックセーブ枠"):
		quit(1)
		return
	var previous_auto: Variant = _bridge.settings.get("auto_battle_default", false)
	_bridge.settings["auto_battle_default"] = false
	_folder = OS.get_temp_dir().path_join("v417-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for part in ["source/assets", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	var portrait := _folder.path_join("source/" + ART)
	var path := _folder.path_join("source/intro.json")
	if _check(_copy(SOURCE, path) and _copy(SOURCE.get_base_dir().path_join(ART), portrait),
			"作者用の作品と相対参照素材を試験用フォルダーへ写す"):
		var received := await _make_portable(path, portrait)
		if not received.is_empty():
			await _play_watch(received, ["marshal", "scout"], true)
			if _failed == 0:
				await _play_watch(received, ["scout"], false)
	_bridge.settings["auto_battle_default"] = previous_auto
	if FileAccess.file_exists(save):
		_check(DirAccess.remove_absolute(save) == OK, "クイックセーブの後片付け")
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	await process_frame
	if _failed == 0:
		_remove_tree(_folder)
	print("潮道の通常戦闘の観測結果 %s" % str(_results))
	print("潮道の見張り隊　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 同じ作品の二勢力を通常のタイトルで確認し、CPUの初手を通って赤の番を待つ。
func _play_watch(path: String, party: Array, expected_win: bool) -> void:
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから作者画面を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "移設先の作品を選ぶ"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == HARBOR_TITLE and _press(editor, "試遊"), "移設先の作品を試遊"):
		return
	var choices := PackedStringArray()
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		choices.append(button.text)
	var captions := "\n".join(choices)
	if not _check(captions.contains("港の灯守隊") and captions.contains("潮道の見張り隊")
			and _press(game.dialog, "潮道の見張り隊　（", true)
			and game.core.player_faction() == "red" and game.core.story.get("event") == WATCH,
			"同じ作品で二勢力を選べ、赤は見張り隊の会話から始まる"):
		return
	var story: Control = game._story_view
	if not _check(story.flow.current_id == "signal" and _press(story._footer, "次へ")
			and story.flow.current_id == "warning" and _press(story._footer, "次へ")
			and story.flow.current_id == "battle" and _press(story._footer, "戦略地図へ"),
			"セラとトワの会話から外砦への出撃目標を受け取る"):
		return
	var turn_limit := Time.get_ticks_msec() + 15000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < turn_limit:
		await process_frame
	if not _check(game.core.is_player_turn() and game.core.story.get("base") == RIDGE
			and game.core.current_faction() == "red" and game.core.bases[RIDGE].owner == "wild"
			and game.core.turn_order.has("blue"), "CPUにも通常の手番があり、赤の番から外砦に出撃できる"):
		return
	game = await _harbor_reload(game, "見張り隊の出撃待ち")
	if not _check(game != null and game.core.is_player_turn()
			and game.core.story.get("base") == RIDGE and _bridge.battle_request.is_empty(),
			"再開しても赤の番と出撃目標を保つ"):
		return
	_click(game.overlay, game.base_pos(NORTH))
	await process_frame
	if not _check(_select_party(game.person_list, party) and _press(game, "出撃"),
			"北の潮道で見張り隊を選んで出撃"):
		return
	_click(game.overlay, game.base_pos(RIDGE))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "外砦で通常の野戦を選ぶ"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	var request: Dictionary = _bridge.battle_request.duplicate(true)
	if not _check(String(request.stage.map).ends_with("/st_field.json")
			and sim.alive_count(0) > 0 and sim.alive_count(1) > 0, "野戦の攻守が実際に配置される"):
		return
	var attackers: int = request.stage._attack_team
	if not sim.auto_teams[attackers]:
		_key(KEY_C)
	_key(KEY_3)
	if not _check(sim.auto_teams[attackers] and battle.speed_i == 2, "戦闘の入力で味方AIと4倍速を選ぶ"):
		return
	var limit := Time.get_ticks_msec() + 50000
	while sim.winner == -1 and Time.get_ticks_msec() < limit:
		await process_frame
	var won: bool = sim.winner == attackers
	_results.append("%s %s %d刻み（勝者番号%d）" % [str(party), "win" if won else "lose", sim.tick, sim.winner])
	if not _check(sim.winner in [0, 1] and battle.end_label.visible and won == expected_win,
			"選んだ部隊で通常戦闘が予定の勝敗に決着する"):
		return
	if won:
		await _capture("見張り隊の野戦")
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	if not _check(game.dialog != null and game.core.story.get("battle_won") == won
			and game.core.bases[RIDGE].owner == ("red" if won else "wild"),
			"通常戦闘の勝敗と領地を戦略へ反映する"):
		return
	var result := _harbor_state(game)
	game = await _harbor_reload(game, "見張り隊の戦闘結果")
	if game == null:
		return
	story = game._story_view
	if not _check(story != null and story.flow.current_id == ("won" if won else "lost")
			and story.flow.context.battle == ("win" if won else "lose") and _press(story._footer, "閉じる"),
			"戦闘結果から勝敗に応じた場面を一度だけ読み込む"):
		return
	story = game._story_view
	if not _check(story != null and game.core.story.event == ("harbor_watch_beacon" if won else "harbor_watch_shelter")
			and story.flow.current_id == "words" and _press(story._footer, "次へ")
			and story.flow.current_id == "ending" and _press(story._footer, "閉じる")
			and game._story_view == null and game.core.story.is_empty(),
			"対応する次章から見張り隊の結末を閉じる"):
		return
	_check(_harbor_state(game) == result, "章を終えても戦闘結果と経験値を重複して加えない")
	game = await _harbor_reload(game, "見張り隊の結末後")
	_check(game != null and game._story_view == null and game.core.story.is_empty(),
		"結末後に再開しても章は繰り返さない")


# 保存前後で比較する進行は、見張り隊の拠点と人材に限る。
func _harbor_state(game: Node) -> Dictionary:
	var core = game.core
	var snapshot := {"owner": core.bases[RIDGE].owner, "player": core.player_faction(), "turn": core.current_faction()}
	for id: String in ACTORS:
		var person: Dictionary = core.persons.get(id, {})
		if not person.is_empty():
			snapshot[id] = [person.base, person.faction, int(person.level), int(person.exp), int(person.troops)]
	return snapshot


# 見張り隊の作業では別の場面の画像を繰り返し残さない。
func _capture(label: String) -> void:
	if label == "見張り隊の野戦":
		await super._capture(label)
