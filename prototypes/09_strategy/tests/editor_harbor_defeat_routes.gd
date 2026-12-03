# 移設した潮の作品で、残る三つの敗北を通常の部隊選択と戦闘から確認する。
extends "res://tests/editor_harbor_field_and_siege.gd"

const DEFEAT_SCRIPT := "res://tests/editor_harbor_defeat_routes.gd"
const CASES := ["west-field", "west-castle", "east-castle"]


func _run() -> void:
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var cases := CASES
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("receiver="):
			var spec: Dictionary = JSON.parse_string(Marshalls.base64_to_utf8(arg.trim_prefix("receiver=")))
			await _receive_defeat(spec)
			return
		if arg.begins_with("case="):
			cases = [arg.trim_prefix("case=")]
	if not _check(cases.all(func(label): return label in CASES), "指定した敗北経路を選べる"):
		quit(1)
		return
	var doc := Document.new()
	if not _check(doc.open(CAMPAIGN) == OK and doc.data.name == CAMPAIGN_TITLE, "通常の作品を開く"):
		quit(1)
		return
	_folder = OS.get_temp_dir().path_join("vahren-harbor-471-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var moved := await _bundle_campaign(doc.data)
	if not moved.is_empty():
		for label: String in cases:
			_launch_defeat(moved, label)
	if _failed == 0:
		_remove_tree(_folder)
	print("潮原と石砦の敗北　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _launch_defeat(path: String, label: String) -> void:
	var profile := _folder.path_join("profiles").path_join(label)
	DirAccess.make_dir_recursive_absolute(profile)
	var previous_app := OS.get_environment("APPDATA")
	var previous_local := OS.get_environment("LOCALAPPDATA")
	OS.set_environment("APPDATA", profile)
	OS.set_environment("LOCALAPPDATA", profile)
	var spec := {"path": path, "case": label, "profile": profile}
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", DEFEAT_SCRIPT,
		"--quit-after", "10500", "--", "receiver=" + Marshalls.utf8_to_base64(JSON.stringify(spec))])
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("screens"):
		args.insert(0, "--headless")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous_app)
	OS.set_environment("LOCALAPPDATA", previous_local)
	var log := "".join(output)
	for line in log.split("\n", false):
		if code != 0 or line.begins_with("defeat_") or line.begins_with("ERROR:"):
			print(line)
	_check(code == 0 and log.contains("defeat_ok " + label), label + " の独立プロフィールで通った")
	_check(not log.contains("ERROR:"), label + " のエンジンエラーは0件")


func _receive_defeat(spec: Dictionary) -> void:
	var label: String = spec["case"]
	_route = label.get_slice("-", 0)
	var profile := String(spec.profile).replace("\\", "/").to_lower()
	if _check(OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and not FileAccess.file_exists(_bridge.save_path(0)), "移設先で空の別プロフィールから始める"):
		await _play_defeat(spec.path, label.ends_with("-castle"))
	print("defeat_summary ", label, " ", _passed, "/", _failed)
	if _failed == 0:
		print("defeat_ok ", label)
	quit(int(_failed != 0))


func _play_defeat(path: String, siege: bool) -> void:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == CAMPAIGN_TITLE and _press(editor, "試遊")
		and _press(game.dialog, ROUTES[_route][1] + "　（", true)
		and game.core.player_faction() == ROUTES[_route][0], "移設した作品の通常試遊から勢力を選ぶ"):
		return
	var field := _route + "_field"
	var target := field
	if not await _accept_mission(game, field, true):
		return
	if siege:
		var field_party := [_route + "_vanguard", _route + "_guard"]
		game = await _battle_round(game, field, field_party, false, true)
		if game == null:
			return
		game = await _result_chapter(game, field, _route + "_siege_chapter")
		if not _check(game != null, "野戦の勝利から攻城章に着く"):
			return
		target = _route + "_castle"
		if not await _accept_mission(game, target, false):
			return
	var scout := _route + "_scout"
	var before := _territory_and_rewards(game)
	game = await _lose_battle(game, target, scout, siege)
	if game == null:
		return
	var result: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(_territory_and_rewards(game) == before and game.core.bases[target].owner == "wild"
		and game.core.persons[scout].base == _route + "_port"
		and result.get("story", {}).get("battle_won", true) == false and not result.has("active_battle"),
		"敗北後も領地と全員の経験値は同じで、先触れは港に戻る"):
		return
	game = await _result_chapter(game, target, _route + "_harbor_return")
	if not _check(game != null and game._story_view.flow.current_id == "words", "決着を読み戻すと帰還の章へ進む"):
		return
	if not _check(_press(game._story_view._footer, "次へ") and game._story_view.flow.current_id == "ending"
		and _press(game._story_view._footer, "閉じる") and game.core.story.is_empty(),
		"勢力別の会話と帰還の結末を閉じられる"):
		return
	_key(KEY_F5)
	game = await _title()
	if _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
		"帰還後の枠を通常タイトルから開く"):
		var save: Dictionary = Loader.load_json(_bridge.save_path(0))
		_check(not save.has("active_battle") and game.core.story.is_empty()
			and _territory_and_rewards(game) == before and game.core.persons[scout].base == _route + "_port",
			"帰還後の再開で再戦せず、旧領と経験値は重複しない")


func _lose_battle(game: Node, target: String, scout: String, siege: bool) -> Node:
	_click(game.overlay, game.base_pos(_route + "_port"))
	await process_frame
	if not _check(_select_party(game.person_list, [scout]) and _press(game, "出撃"), "港から先触れ1名を出撃させる"):
		return null
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開く"):
		return null
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	var defenders: int = sim.alive_count(1)
	var portable_root: String = String(_bridge.core.portable_work.path).get_base_dir()
	if not _check(_bridge.battle_request.attack.attackers == [scout] and sim.alive_count(0) == 1 and defenders > 1
		and String(_bridge.battle_request.stage.map).begins_with(portable_root + "/assets/"),
		"移設した戦場で従兵のいない先触れ1名と守備隊が向き合う"):
		return null
	if siege and not _check(_gates(battle).size() == 3 and sim.map.points.has("天守"),
		"敗北側も石の城の門と天守のある通常の攻城に入る"):
		return null
	if not sim.auto_teams[0]:
		_key(KEY_C)
	_key(KEY_3)
	var saved_at := -1
	var deadline := Time.get_ticks_msec() + 60000
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await _advance_battle(battle)
		if saved_at < 0 and sim.tick >= 30 and sim.winner == -1:
			battle = await _save_resume(battle, false)
			if battle == null:
				return null
			sim = battle.sim
			saved_at = sim.tick
			_key(KEY_3)
			_key(KEY_SPACE)
	print("defeat_battle ", JSON.stringify({"base": target, "party": scout, "defenders": defenders, "saved": saved_at,
		"tick": sim.tick, "winner": sim.winner, "attacker_alive": sim.alive_count(0), "defender_alive": sim.alive_count(1)}))
	if not _check(saved_at > 0 and sim.winner == 1 and sim.alive_count(0) == 0 and sim.alive_count(1) > 0,
		"再開後の戦闘で攻め手が実際に全滅して敗北する"):
		return null
	var capture := OS.get_environment("VAHREN_HARBOR_471_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture.path_join(target + ".png")) == OK, "戦場での敗北を撮影する")
	_key(KEY_ENTER)
	await scene_changed
	return current_scene


func _territory_and_rewards(game: Node) -> Dictionary:
	var owners := {}
	for site: Dictionary in game.core.scenario.bases:
		owners[site.id] = game.core.bases[site.id].owner
	var rewards := {}
	for person: Dictionary in game.core.faction_persons(ROUTES[_route][0]):
		# 新規の作品とセーブ読み戻しでJSON数値の型が違っても、同じ値として比べる。
		rewards[person.id] = [int(person.exp), int(person.level)]
	return {"owners": owners, "rewards": rewards}
