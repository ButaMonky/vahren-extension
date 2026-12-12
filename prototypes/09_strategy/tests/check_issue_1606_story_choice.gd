# 戦闘中の回答を、決定前後の保存枠を経由して後続の会話に引き継ぐ。
extends "res://tests/editor_active_battle_save.gd"

const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const STORY_RESULTS := {"route": "south", "earlier": "lamp"}
const BATTLE_RESULTS := {"route": "south"}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path(BUNDLE).trim_suffix("/")
	if _check(not FileAccess.file_exists(_bridge.save_path(0)) and not FileAccess.file_exists(FIXTURE)
			and not DirAccess.dir_exists_absolute(_folder), "専用プロフィールの空き枠と作品フォルダー"):
		await _play_choice()
	print("戦闘から次の会話へ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0 or _passed != 28))


func _install_fixture(game: Node) -> bool:
	var map_doc := Map.blank_dict(16, 12)
	for y in 12:
		map_doc.height[y] = "40".repeat(16)
	map_doc.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "dir": "east", "rect": [[7, 5], [8, 7]]}]
	var shot := {"duration": 1.0, "tracks": [{"id": "gate", "kind": "choice", "start": 0.0, "end": 0.5,
		"properties": {"result_name": "route"}, "keys": {}, "items": [
			Choice.default_item(0, 2, "north", "北へ"), Choice.default_item(1, 2, "south", "南へ")]}]}
	map_doc.gimmicks = ["gate"]
	map_doc.gimmick_scripts = {"gate": {"name": "進路", "start": {"type": "time", "t": 0},
		"tracks": [{"type": "cutscene", "at": 0.1, "pause_battle": true, "shot": shot}]}}
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map_doc))
	file.close()
	var scenario: Dictionary = game._workshop_scenario
	for base: Dictionary in scenario.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(FIXTURE)}
			base.battle_gimmicks = []
			base.battle_time_limit_sec = 3
	var opening := shot.duplicate(true)
	opening.duration = 2.0
	opening.tracks.append({"id": "signal", "kind": "choice", "start": 1.0, "end": 1.5,
		"properties": {"result_name": "earlier"}, "keys": {}, "items": [
			Choice.default_item(0, 2, "lamp", "灯り"), Choice.default_item(1, 2, "bell", "鐘")]})
	scenario.events[0].start = "opening"
	scenario.events[0].nodes = [
		{"id": "opening", "kind": "shot", "shot": opening, "next": "siege"},
		{"id": "siege", "kind": "battle", "base": "workshop_city", "win": "route", "lose": "route", "timeout": "route"},
		{"id": "route", "kind": "branch", "lua": 'return choice_result("route") == "south" and choice_result("earlier") == "lamp"',
			"yes": "south", "no": "other"},
		{"id": "south", "kind": "dialogue", "speaker": "案内役", "text": "南門で灯りを掲げます。", "next": "done"},
		{"id": "other", "kind": "end", "text": "別の道へ。"},
		{"id": "done", "kind": "end", "text": "到着した。"}]
	scenario.events.append({"id": "after_gate", "name": "門番", "start": "report",
		"trigger_lua": 'return choice_result("route") == "south" and choice_result("earlier") == nil',
		"nodes": [{"id": "report", "kind": "end", "text": "南門を開けました。"}]})
	var writer := Authoring.new()
	writer.begin_trial_edit(scenario, {})
	var folder := ProjectSettings.globalize_path(BUNDLE)
	if writer.export_portable(folder) != OK:
		print(writer.problem)
		return false
	var receiver := Authoring.new()
	var path := folder.path_join(SCENARIO_FILE)
	if receiver.open(path) != OK:
		print(receiver.problem)
		return false
	game._workshop_scenario = receiver.data
	game._workshop_portable_work = BundleAssets.portable_identity(path)
	return true


func _play_choice() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "水路の街の見本を遊ぶ") and _install_fixture(game)
			and _press(game.dialog, "渡し場の評議会　（", true), "作品から冒頭の選択へ"):
		return
	var opening = game._story_view
	opening.set_process(false)
	for i in 2:
		opening._process(1.1)
		_key(KEY_ENTER)
		opening._process(0.3)
	opening._process(0.6)
	if not _check(_press(opening, "戦略地図へ") and game.core.story.context.get("choice_results") == {"route": "north", "earlier": "lamp"},
			"出撃前に北と灯りを選んで記録"):
		return
	game._record_story_battle("workshop_west", true, false, false, [], {}, BATTLE_RESULTS)
	_check(not game.core.story.has("battle_won") and game.core.story.context.choice_results.route == "north", "別の出撃先では物語を進めない")
	_click(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	if not _check(_click_item(game.person_list, "pilot") and _press(game, "出撃"), "部隊を選んで出撃"):
		return
	_click(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦闘画面を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	for i in 120:
		battle._process(battle.sim.dt)
		if battle.gimmick_view.dialogue_choice_active():
			break
	if not _check(battle.gimmick_view.dialogue_choice_active(), "戦闘中に選択肢で停止"):
		return
	var tick: int = battle.sim.tick
	for decided in [false, true]:
		if decided:
			_key(KEY_DOWN)
			_key(KEY_ENTER)
			battle._process(0.1)
		var expected := BATTLE_RESULTS if decided else {}
		_key(KEY_F5)
		var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
		var dialogue: Dictionary = saved.get("active_battle", {}).get("view", {}).get("dialogue", {})
		if not _check(dialogue.get("clock", {}).get("choices") == expected and dialogue.get("clock", {}).get("waiting") == true,
				"決定%sにF5で保存" % ("後" if decided else "前")):
			print(_bridge.save_problem)
			return
		# 「保存してタイトルへ」では枠が上書きされるので、F5の直後に戦闘を破棄する。
		_bridge.battle_request.clear()
		_bridge.battle_result.clear()
		_bridge.battle_save_id = ""
		game = await _title()
		if not _check(_choose_saved_work(game), "タイトルから同じ枠を開く"):
			return
		await scene_changed
		battle = current_scene
		battle.set_process(false)
		_check(_bridge.battle_save_id == saved.active_battle.id, "再保存を挟まずF5の記録から再開")
		if not _check(battle.sim.tick == tick and battle.gimmick_view.dialogue_choice_active()
				and battle.gimmick_view.dialogue_state().clock.choices == expected, "同じ時刻と決定状態で復元"):
			return
	_key(KEY_UP)
	_key(KEY_ENTER)
	for i in 360:
		battle._process(battle.sim.dt)
		if battle.sim.winner != -1:
			break
	if not _check(battle.sim.winner != -1 and battle.dialogue_choice_results == BATTLE_RESULTS, "再入力で答えを変えず戦闘終了"):
		return
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var result: Dictionary = Loader.load_json(_bridge.save_path(0))
	_check(not result.has("active_battle") and result.story.context.get("choice_results") == STORY_RESULTS, "戦果枠で同名だけ更新")
	_check(result.last_battle_facts.get("choice_results") == BATTLE_RESULTS, "直前戦には今回分だけ記録")
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦果を閉じる"):
		return
	await _check_story(game)
	game = await _title()
	if _check(_choose_saved_work(game), "戦果の保存枠を再度開く"):
		await _check_story(game)


func _check_story(game: Node) -> void:
	for i in 6:
		if is_instance_valid(game._story_view):
			break
		await process_frame
	var story = game._story_view
	_check(is_instance_valid(story) and story.flow.current_id == "south"
		and story.flow.current().text == "南門で灯りを掲げます。" and story.flow.context.choice_results == STORY_RESULTS,
		"戦闘前と戦闘中の両方の答えで台詞が分岐")
	_check(game.core.next_automatic_event(game.core.last_battle_facts) == "after_gate", "自動会話も今回の回答で開始対象になる")
	if not is_instance_valid(story) or story.flow.current_id != "south":
		return
	var capture := OS.get_environment("VAHREN_CHOICE_RETURN_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture) != OK:
			_failed += 1
	story._advance()
	if not _check(_press(story._footer, "閉じる"), "出撃元の会話を閉じる"):
		return
	for i in 6:
		await process_frame
		if is_instance_valid(game._story_view):
			break
	var follow = game._story_view
	_check(is_instance_valid(follow) and follow.flow.current_id == "report"
		and follow.flow.context.get("choice_results") == BATTLE_RESULTS, "自動会話を今回の回答だけで再生")
