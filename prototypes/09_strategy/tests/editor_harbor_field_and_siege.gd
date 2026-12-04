# 同じ作品を別の場所・プロフィールから開き、通常の入力で野戦、攻城、途中保存と結末を通す。
extends "res://tests/editor_harbor_lantern_intro.gd"

const CAMPAIGN := "res://data/strategy/harbor_field_and_siege.json"
const CAMPAIGN_TITLE := "潮を越えて、石の砦へ"
const CASTLE_MAP := "res://data/maps/st_castle.json"
const FIELD_MAP := "res://data/maps/st_field.json"
const SCRIPT_PATH := "res://tests/editor_harbor_field_and_siege.gd"
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const COURT := Rect2(40, 14, 23, 25)
const ROUTES := {"west": ["blue", "汐杭の舟組"], "east": ["red", "岬守の烽火隊"]}

var _route := ""
var _small := false
var _battle_results: Array[Dictionary] = []


func _run() -> void:
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("receiver="):
			var spec: Dictionary = JSON.parse_string(Marshalls.base64_to_utf8(arg.trim_prefix("receiver=")))
			await _receive_campaign(spec)
			return
	if not _check(FileAccess.file_exists(CAMPAIGN), "港編とは別の通常の作品ファイルがある"):
		quit(1)
		return
	var candidate := Document.new()
	if not _check(candidate.open(CAMPAIGN) == OK and candidate.data.name == CAMPAIGN_TITLE, "新しい作品を開ける"):
		quit(1)
		return
	_folder = OS.get_temp_dir().path_join("vahren-harbor-465-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var moved := await _bundle_campaign(candidate.data)
	if not moved.is_empty():
		for spec in [["west", false], ["east", false], ["east", true]]:
			await _launch_receiver(moved, spec[0], spec[1])
	if _failed == 0:
		_remove_tree(_folder)
	print("野戦から攻城へ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _bundle_campaign(scenario: Dictionary) -> String:
	var source := _folder.path_join("source")
	var out := _folder.path_join("out")
	for directory in [source, out]:
		DirAccess.make_dir_recursive_absolute(directory)
	var field := source.path_join("潮原.json")
	var castle := source.path_join("石の城.json")
	var portrait := source.path_join("合図.png")
	if not _check(_copy(FIELD_MAP, field) and _copy(CASTLE_MAP, castle)
		and _copy("res://data/strategy/assets/harbor_lantern_keeper.png", portrait), "二つの既存戦場と自作の港の絵を試験用の別フォルダーへ写す"):
		return ""
	for site: Dictionary in scenario.bases:
		site.maps.default = castle if String(site.maps.default).ends_with("/st_castle.json") else field
	for event: Dictionary in scenario.events:
		if event.start == "opening":
			event.nodes[0].shot.tracks[0].source = portrait
	var draft := source.path_join("作品.json")
	var file := FileAccess.open(draft, FileAccess.WRITE)
	file.store_string(JSON.stringify(scenario, " ", false, true))
	file.close()
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "通常のタイトルから作者画面を開く"):
		return ""
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(draft)
	await process_frame
	if not _check(editor.doc.data.name == CAMPAIGN_TITLE and _press(editor, "作品を書き出す…"),
		"作者画面で作品と外部素材を同梱する"):
		return ""
	_last_file(editor).dir_selected.emit(out)
	await process_frame
	var exported := out.path_join("作品-" + CAMPAIGN_TITLE.validate_filename())
	var received := _folder.path_join("受け取り先")
	if not _check(DirAccess.rename_absolute(exported, received) == OK
		and DirAccess.rename_absolute(source, _folder.path_join("元の場所から退避")) == OK
		and not FileAccess.file_exists(field) and not FileAccess.file_exists(castle) and not FileAccess.file_exists(portrait),
		"作品を移し、初期の野戦・攻城・絵の元ファイルを外す"):
		print(editor._status.text)
		return ""
	return received.path_join(SCENARIO_FILE)


func _launch_receiver(path: String, route: String, small: bool) -> void:
	var label := route + ("-small" if small else "-full")
	var profile := _folder.path_join("profiles").path_join(label)
	DirAccess.make_dir_recursive_absolute(profile)
	var previous_app := OS.get_environment("APPDATA")
	var previous_local := OS.get_environment("LOCALAPPDATA")
	OS.set_environment("APPDATA", profile)
	OS.set_environment("LOCALAPPDATA", profile)
	var spec := {"path": path, "route": route, "small": small, "profile": profile}
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH, "--quit-after", "9500", "--",
		"receiver=" + Marshalls.utf8_to_base64(JSON.stringify(spec))])
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("screens"):
		args.insert(0, "--headless")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous_app)
	OS.set_environment("LOCALAPPDATA", previous_local)
	var log := "".join(output)
	for line in log.split("\n", false):
		if code != 0 or line.begins_with("route_") or line.begins_with("ERROR:"):
			print(line)
	_check(code == 0 and log.contains("route_ok " + label), "別プロフィールで通った　" + label)


func _receive_campaign(spec: Dictionary) -> void:
	_route = spec.route
	_small = spec.small
	var path: String = spec.path
	var profile: String = String(spec.profile).replace("\\", "/").to_lower()
	if _check(OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and not FileAccess.file_exists(_bridge.save_path(0)), "移設した作品を空の独立プロフィールで始める"):
		print("移設先を開く ", _route, " 少数=", _small)
		await _play_route(path)
	print("route_battles ", _route, " ", JSON.stringify(_battle_results))
	print("route_summary ", _route, " ", _passed, "/", _failed)
	if _failed == 0:
		print("route_ok ", _route + ("-small" if _small else "-full"))
	quit(int(_failed != 0))


func _play_route(path: String) -> void:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(path)
	await process_frame
	var faction: String = ROUTES[_route][0]
	var title: String = ROUTES[_route][1]
	if not _check(editor.doc.data.name == CAMPAIGN_TITLE and _press(editor, "試遊")
		and _press(game.dialog, title + "　（", true) and game.core.player_faction() == faction,
		"通常の試遊から " + title + " を選ぶ"):
		return
	var intro: Control = game._story_view
	if not _check(intro != null and game.core.story.get("event") == _route + "_field_chapter"
		and intro._canvas._pose.portraits.size() == 1
		and String(intro._canvas._pose.portraits[0].source).begins_with(path.get_base_dir() + "/assets/"),
		"勢力別の台詞と同梱の絵が出る"):
		return
	var field := _route + "_field"
	var castle := _route + "_castle"
	if not await _accept_mission(game, field, true):
		return
	var field_party: Array = [_route + "_scout"] if _small else [_route + "_vanguard", _route + "_guard"]
	game = await _battle_round(game, field, field_party, false, not _small)
	if game == null:
		return
	var field_ending := _route + ("_harbor_return" if _small else "_siege_chapter")
	game = await _result_chapter(game, field, field_ending)
	if not _check(game != null, "野戦の決着から勢力別の章へ進む"):
		return
	if _small:
		_check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "閉じる")
			and game.core.bases[field].owner == "wild" and game.core.persons[field_party[0]].base == _route + "_port",
			"少数の敗北では潮原を取らず、先触れを港へ戻して結末を閉じる")
		return
	if not await _accept_mission(game, castle, false):
		return
	var reserve: Array = []
	for i in range(1, 14):
		reserve.append("%s_siege_%02d" % [_route, i])
	game = await _battle_round(game, castle, reserve, true, true)
	if game == null:
		return
	game = await _result_chapter(game, castle, _route + "_castle_ending")
	if not _check(game != null, "城を取った後の勢力別の結末へ進む"):
		return
	var state := _progress(game, castle, reserve)
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "閉じる")
		and game.core.story.is_empty() and _progress(game, castle, reserve) == state, "結末を閉じても勝敗と経験値を重ねない"):
		return
	_key(KEY_F5)
	game = await _title()
	_check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and game.core.story.is_empty() and _progress(game, castle, reserve) == state,
		"結末後の保存を通常タイトルから開いても再戦しない")


func _accept_mission(game: Node, target: String, opening: bool) -> bool:
	var story: Control = game._story_view
	if opening and not _press(story._footer, "次へ"):
		return _check(false, "冒頭の演出から会話へ")
	if not _check(_press(story._footer, "次へ") and _press(story._footer, "戦略地図へ")
		and game.core.story.get("base") == target, "会話から指定された戦場へ出撃できる"):
		return false
	var limit := Time.get_ticks_msec() + 25000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < limit:
		await process_frame
	return _check(game.core.is_player_turn() and game.core.bases[target].owner == "wild",
		"通常の手番を待ってもこの勢力の目標を保つ")


func _battle_round(game: Node, target: String, party: Array, siege: bool, expect_win: bool) -> Node:
	var previous := _progress(game, target, party)
	_click(game.overlay, game.base_pos(_route + "_port"))
	await process_frame
	if not _check(_select_party(game.person_list, party) and _press(game, "出撃"), "港で部隊を選んで出撃"):
		return null
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を選ぶ"):
		return null
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	var gates := _gates(battle)
	var foot := _foot_leaders(battle)
	var requested_map: String = _bridge.battle_request.stage.map
	var package_path: String = _bridge.core.portable_work.get("path", "")
	var expected_map := CASTLE_MAP if siege else FIELD_MAP
	var uses_expected_map := Loader.battle_map_path(requested_map) == expected_map if package_path.is_empty() else requested_map.begins_with(package_path.get_base_dir() + "/assets/")
	if not _check(not foot.is_empty() and sim.alive_count(0) > 0 and sim.alive_count(1) > 0
		and uses_expected_map,
		"予定の戦場で、選んだ攻守の部隊が配置される"):
		return null
	if siege and not _check(gates.size() == 3 and floori(sim.pos[foot[0]].x) in range(3, 13)
		and sim.map.points.get("門") == Vector2(39.5, 26.5) and sim.map.points.get("天守") == Vector2(52.5, 26.5)
		and gates.all(func(row): return sim.max_hp[row.unit] == 700.0 and row.ob.def.get("siege_target", false)),
		"石の城の西の攻め口と三つの体力700の攻城目標・天守を使う"):
		return null
	if not sim.auto_teams[0]:
		_key(KEY_C)
	_key(KEY_3)
	var first_gate := -1
	var entry_order := false
	var entrance := -1
	print("戦闘開始 ", target, " 兵=", sim.alive_count(0), "/", sim.alive_count(1))
	var save_at := -1
	var deadline := Time.get_ticks_msec() + 50000
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await _advance_battle(battle)
		if siege:
			var targets: Array = gates.map(func(row): return row.squad)
			entry_order = entry_order or sim.siege.log.any(func(order): return order[2] == "break_gate" and order[3] in targets)
			if first_gate < 0 and gates.any(func(row): return row.state == "broken"):
				first_gate = sim.tick
			if entrance < 0 and foot.any(func(id): return sim.alive[id] == 1 and COURT.has_point(sim.pos[id])):
				entrance = sim.tick
		if save_at < 0 and sim.winner == -1 and ((_gate_is_damaged(battle) if siege else sim.tick >= 30)):
			print("途中保存 ", target, " 刻み=", sim.tick)
			battle = await _save_resume(battle, siege)
			if battle == null:
				return null
			sim = battle.sim
			gates = _gates(battle)
			foot = _foot_leaders(battle)
			save_at = sim.tick
			_key(KEY_3)
			_key(KEY_SPACE)
	_battle_results.append({"battle": target, "tick": sim.tick, "saved": save_at, "winner": sim.winner,
		"gate": first_gate, "entered": entrance})
	if not _check(sim.winner in [0, 1] and bool(sim.winner == 0) == expect_win and save_at > 0,
		"途中再開した通常の合戦の勝敗が分岐と一致する"):
		return null
	if siege:
		_check(entry_order and first_gate > 0 and entrance >= first_gate, "攻城目標の門を壊して地上部隊が入城した")
		var capture := OS.get_environment("VAHREN_HARBOR_465_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture.path_join(_route + "-siege.png")) == OK,
				"攻城の決着画面を撮影")
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var owner: String = ROUTES[_route][0] if expect_win else "wild"
	var save: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(game.core.story.get("battle_won") == expect_win and game.core.bases[target].owner == owner
		and not save.has("active_battle"), "勝敗を領地と章へ反映し、同じ保存枠を進行へ戻す"):
		return null
	var after := _progress(game, target, party)
	var gain := int(game.core.rules.get("exp_per_win", 1))
	var gained := 0
	for id in party:
		if after[id][0] == target and int(after[id][1]) == int(previous[id][1]) + gain:
			gained += 1
	if expect_win:
		_check(gained > 0, "生き残って領地へ移った部隊に勝利分の経験値が付く")
	else:
		_check(party.all(func(id): return after[id][0] == previous[id][0] and after[id][1] == previous[id][1]),
			"敗れた先触れは港へ戻り、勝利分の経験値が付かない")
	return game


func _advance_battle(battle: Node) -> void:
	if DisplayServer.get_name() == "headless":
		for i in 12:
			if battle.sim.winner != -1:
				break
			battle.sim.step()
		battle.view.on_step()
		battle._process(0.0)
	await process_frame


func _foot_leaders(battle: Node) -> Array:
	var sim = battle.sim
	var out := []
	for slot in sim.stage_squad_ids:
		if slot >= 0 and sim.squad_team[slot] == 0:
			var id: int = sim.squad_leader[slot]
			if sim.fly[id] != 1:
				out.append(id)
	return out


func _gates(battle: Node) -> Array:
	return battle.sim.structures.list.filter(func(row): return row.ob.id == "gate_wood")


func _gate_is_damaged(battle: Node) -> bool:
	var sim = battle.sim
	return _gates(battle).any(func(row): return sim.hp[row.unit] > 0 and sim.hp[row.unit] < sim.max_hp[row.unit])


func _save_resume(battle: Node, siege: bool) -> Node:
	battle.paused = true
	_key(KEY_F5)
	var path: String = _bridge.save_path(0)
	var saved: Dictionary = Loader.load_json(path)
	if not _check(saved.get("active_battle", {}).get("tick") == battle.sim.tick,
		"通常のF5で戦闘中の刻みを保存"):
		print(_bridge.save_problem)
		return null
	if not _check(_press(battle, "保存してタイトルへ"), "保存して通常タイトルへ中断する"):
		return null
	await scene_changed
	var menu := current_scene
	saved = Loader.load_json(path)
	var checkpoint := Marshalls.base64_to_raw(saved.active_battle.checkpoint)
	if not _check(_press(menu.dialog, "続きから（ロード）") and _press(menu.dialog, "すばやく 0", true),
		"通常タイトルで戦闘中の枠を開く"):
		return null
	await scene_changed
	var resumed := current_scene
	if not _check(resumed.paused and resumed.sim.tick == int(saved.active_battle.tick)
		and resumed.sim.capture_checkpoint() == checkpoint and (not siege or _gate_is_damaged(resumed)),
		"同じ部隊、刻み、門のダメージから続く"):
		return null
	return resumed


func _result_chapter(game: Node, target: String, next: String) -> Node:
	print("決着を読み戻す ", target)
	var participants: Array = game.core.faction_persons(game.core.player_faction()).map(func(row): return row.id)
	var snapshot := _progress(game, target, participants)
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and _progress(game, target, participants) == snapshot, "決着した枠を開いても領地と経験値を重ねない"):
		return null
	var story: Control = game._story_view
	if story != null and story.flow.current_id in ["won", "lost"] and _press(story._footer, "閉じる") \
			and game.core.story.get("event") == next:
		return game
	return null


func _progress(game: Node, target: String, ids: Array) -> Dictionary:
	var out := {"owner": game.core.bases[target].owner}
	for id in ids:
		var person: Dictionary = game.core.persons[id]
		out[id] = [person.base, person.exp, person.level, person.troops]
	return out


# 部隊が一覧に収まらないときは、その行を表示してから通常の複数選択を送る。
func _select_party(list: ItemList, ids: Array) -> bool:
	var bar := list.get_v_scroll_bar()
	for id in ids:
		var row := -1
		for i in list.item_count:
			if list.get_item_metadata(i) == id:
				row = i
				break
		if row < 0:
			return false
		var position := list.get_item_rect(row).get_center()
		if position.y - bar.value > list.size.y - 10.0 or position.y - bar.value < 10.0:
			bar.value = position.y - list.size.y * 0.5
		position.y -= bar.value
		var spot := list.get_global_transform_with_canvas() * position
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = spot
			click.global_position = spot
			click.ctrl_pressed = id != ids[0]
			click.pressed = down
			root.push_input(click, true)
		if not list.is_selected(row):
			return false
	return list.get_selected_items().size() == ids.size()
