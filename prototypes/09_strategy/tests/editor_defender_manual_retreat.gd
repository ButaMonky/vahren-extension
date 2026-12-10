# 防衛側の手動退却を、戦略→実際の戦闘→帰還の経路で確かめる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCENARIO := "res://data/strategy/bridge_repair.json"
const TARGET := "tower"
const CHAPTER := "defender_retreat_test"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var path := "user://defender-retreat-battle-%d.json" % Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "退却だけを比較できる戦場を作る"):
		_finish()
		return
	file.store_string(JSON.stringify(Map.blank_dict(72, 56)))
	file.close()
	await _connected(path)
	await _isolated(path)
	DirAccess.remove_absolute(path)
	_finish()


func _connected(path: String) -> void:
	var battle := await _enter_defense(path, true)
	if battle == null:
		return
	_check("退却して戦略画面へ" in battle.hud.text and battle.sim.winner == -1,
		"行き先があれば守り側も決着前に退却できる")
	_key(KEY_ENTER)
	var game := await _scene("res://scenes/strategy.tscn")
	if not _check(game != null, "守り側がEnterで退却すると戦略画面に戻る"):
		return
	game.set_process(false)
	var story: Dictionary = game.core.story
	_check(game.core.bases.tower.owner == "ferrymen" and game.core.persons.toki.base == "depot"
		and game.core.persons.toki.faction == "coast" and game.core.persons.toki.troops == 7,
		"守り手の退却で攻め手が占領し、トキは兵と一緒に自領の倉へ戻る")
	var found_result := false
	for label: Label in game.dialog.find_children("*", "Label", true, false):
		found_result = found_result or ("トキ" in label.text and "退却先：港の倉" in label.text)
	_check(found_result, "戦闘結果にトキの退却先が出る")
	_check(story.get("battle_won") == false and story.get("battle_withdrew") == true,
		"手動退却を防衛勝利ではなく敗北として章へ返す")
	_finish_story(game, "withdrew")


func _isolated(path: String) -> void:
	var battle := await _enter_defense(path, false)
	if battle == null:
		return
	_check("退却先なし" in battle.hud.text, "自領が離れていれば戦闘中の帯に退却できない理由を出す")
	_key(KEY_ENTER)
	await process_frame
	if not _check(current_scene == battle and battle.sim.winner == -1,
			"つながる自領がないとEnterを押しても戦闘のまま"):
		return
	_check(battle._save_status.text.contains("つながる自領がないため退却できません"),
		"退却を試すと、つながる自領がないことを説明する")
	await _capture()
	var restored := await _save_and_reopen(battle)
	if restored == null:
		return
	battle = restored
	_key(KEY_KP_ENTER)
	await process_frame
	if not _check(current_scene == battle and battle.sim.winner == -1 and "退却先なし" in battle.hud.text,
			"途中保存から開き直してもテンキーEnterで退却できない"):
		return
	battle.paused = false
	for i in 31:
		if battle.sim.winner != -1:
			break
		battle._process(battle.sim.dt)
	_check(battle.sim.winner == 2 and battle.sim.tick == 30,
		"退却不能でも時間切れを迎え、防衛側の勝利になる")
	_key(KEY_ENTER)
	var game := await _scene("res://scenes/strategy.tscn")
	if not _check(game != null, "時間切れを迎えたあとはEnterで戦略に帰れる"):
		return
	game.set_process(false)
	var story: Dictionary = game.core.story
	_check(game.core.bases.tower.owner == "coast" and game.core.persons.toki.base == "tower"
		and story.get("battle_won") == true and story.get("battle_timed_out") == true
		and not story.has("battle_withdrew"), "防衛を維持し、手動退却とは別の結果になる")
	_finish_story(game, "timed_out")


func _enter_defense(path: String, connected: bool) -> Node:
	var bridge := root.get_node("Bridge")
	var scenario: Dictionary = Data.load_json(SCENARIO)
	scenario.retreat_routes = [[TARGET, "depot"]] if connected else [["depot", TARGET]]
	scenario.events = [_chapter()]
	scenario.intro_events = {"coast": CHAPTER}
	for site: Dictionary in scenario.bases:
		if site.id == "depot":
			site.owner = "coast"
		elif site.id == TARGET:
			site.maps = {"default": path}
			site.battle_time_limit_sec = 1
	for faction: Dictionary in scenario.factions:
		faction.player = faction.id == "coast"
	var core = Strategy.make_core(scenario)
	core.new_game(695)
	core.weather["center"] = "clear"
	bridge.core = core
	bridge.battle_request = {}
	bridge.battle_result = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_story(CHAPTER)
	game._story_view.battle_requested.emit(TARGET)
	var attack: Dictionary = core.make_attack(["mio"], TARGET)
	if not _check(not attack.has("error") and attack.defender == core.player_faction()
			and core.bases.depot.owner == "coast" and not core.is_road_active(TARGET, "depot"),
			"プレイヤーが守り側になり、別の自領への通常道はない"):
		return null
	attack.seed = 695
	game._fight(attack, Battle.build_stage(core, attack, "defend"))
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle._process(0.0)
	return battle


func _save_and_reopen(battle: Node) -> Node:
	var bridge := root.get_node("Bridge")
	var path: String = bridge.save_path(0)
	if not _check(not FileAccess.file_exists(path), "空いている試験用のクイックセーブ枠を使う"):
		return null
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(path), "孤立している防衛戦も途中保存できる"):
		return null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	current_scene._load_slot(0)
	if not _check(not bridge.restored_battle.is_empty(), "通常のロードで保存した防衛戦を開ける：" + bridge.load_problem):
		DirAccess.remove_absolute(path)
		return null
	await scene_changed
	var resumed := current_scene
	resumed.set_process(false)
	resumed._process(0.0)
	DirAccess.remove_absolute(path)
	return resumed


func _finish_story(game: Node, expected: String) -> void:
	game._close_dialog()
	if game.core.story.get("battle_won") is bool:
		game._resume_story_battle()
	_check(game._story_view != null and game._story_view.flow.current_id == expected,
		"実際の帰還結果から章の行き先「%s」を選ぶ" % expected)


func _chapter() -> Dictionary:
	return {"id": CHAPTER, "name": "灯台の守り", "start": "front", "nodes": [
		{"id": "front", "kind": "battle", "base": TARGET, "win": "won", "lose": "lost",
			"retreat": "withdrew", "timeout": "timed_out"},
		{"id": "won", "kind": "end", "text": "防衛した。"},
		{"id": "lost", "kind": "end", "text": "灯台を失った。"},
		{"id": "withdrew", "kind": "end", "text": "生存兵と港の倉に退却した。"},
		{"id": "timed_out", "kind": "end", "text": "時間切れまで灯台を守り抜いた。"},
	]}


func _scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path:
			return current_scene
		await process_frame
	return null


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _check(ok: bool, caption: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", caption)
	return ok


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(args[0]) == OK,
		"退却先がない戦闘の理由表示を1920×1080で保存する")


func _finish() -> void:
	root.get_node("Bridge").core = null
	print("防衛戦の手動退却：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
