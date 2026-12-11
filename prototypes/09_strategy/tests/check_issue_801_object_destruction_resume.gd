# 登録した通常ゲームを通し、破壊直後のF5と対照から同じ章の結末へ進む。
extends "res://tests/check_issue_801_object_destruction.gd"

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const LAUNCHER_SCENE := "res://scenes/game_launcher.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const RECEIPT := "user://object-resume-receipt.json"
const PROFILE_PREFIX := "vahren-object-resume-"
const ENDING := "合図を受け、壊れた入口から戻った。"

var game_id := ""
var stored_tick := -1
var stored_hash := ""


# 同じ隔離プロフィールで二つの実行プロセスを順番に立ち上げる。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] in ["save", "resume"]:
		var expected := Marshalls.base64_to_utf8(args[1]).replace("\\", "/")
		var profile := OS.get_user_data_dir().replace("\\", "/")
		if not expected.get_file().begins_with(PROFILE_PREFIX) or not profile.to_lower().begins_with(expected.to_lower() + "/"):
			push_error("試験専用プロフィールではありません")
			quit(1)
			return
		root.size = Vector2i(1920, 1080)
		if args[0] == "save":
			await _save_phase()
		else:
			await _resume_phase()
		print("OBJECT_RESUME_COUNTS=%d,%d" % [passed, failed])
		quit(int(failed != 0))
		return

	var profile := OS.get_temp_dir().path_join(PROFILE_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("試験専用プロフィールを作れません")
		quit(1)
		return
	var original := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		original[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	for phase: String in ["save", "resume"]:
		if not _run_child(phase, profile):
			failed += 1
			break
	for key: String in original:
		if String(original[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, original[key])
	print("破壊条件の通常タイトル再開　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 子プロセスの終了と成功数を確認してから、同じプロフィールを開き直す。
func _run_child(phase: String, profile: String) -> bool:
	var output := []
	var result := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
		"--quit-after", "4500", "--", phase, Marshalls.utf8_to_base64(profile)], output, true)
	var log := "".join(output)
	var counts := RegEx.create_from_string("OBJECT_RESUME_COUNTS=([0-9]+),([0-9]+)").search(log)
	if counts == null or result != 0 or counts.get_string(2) != "0" or "\nERROR:" in log or "SCRIPT ERROR" in log:
		print(log.strip_edges())
		return false
	print("%s 成功 %s、失敗 0" % [phase, counts.get_string(1)])
	var ticks := RegEx.create_from_string("OBJECT_RESUME_TICKS=[0-9]+,[0-9]+,[0-9]+").search(log)
	if ticks != null:
		print(ticks.get_string())
	passed += counts.get_string(1).to_int()
	return true


# 制作・移設・対照の戦闘を済ませ、二度目の戦闘は破壊直後のF5で終了する。
func _save_phase() -> void:
	if not (await _author_condition() and await _register_game()):
		return
	var without := await _mission(false)
	if not _check(not without.is_empty(), "保存なしの章の結末を記録する"):
		return
	await _mission(true)
	if not _check(stored_tick >= 0 and not stored_hash.is_empty(), "破壊直後のF5枠を次の実行に渡す"):
		return
	_check(_write(RECEIPT, {"game_id": game_id, "tick": stored_tick, "hash": stored_hash, "without": without}),
		"対照とF5の照合値を子プロセスに渡す")


# 次の実行をゲーム選択から始め、通常タイトルを介して枠を読み直す。
func _resume_phase() -> void:
	var record: Dictionary = Data.load_json(RECEIPT)
	if not _check(not record.is_empty() and not Catalog.game(record.game_id).is_empty(),
		"プロセス再起動後に移設した通常ゲームの登録を読む"):
		return
	game_id = record.game_id
	var battle := await _resume_battle(int(record.tick), record.hash)
	if battle == null:
		return
	var restored := await _complete_mission(battle, int(record.tick), "再起動後")
	# 対照の値は JSON から読み直すため、刻みの数値も同じ表現に揃える。
	var comparable = JSON.parse_string(JSON.stringify(restored))
	if not _check(not restored.is_empty() and comparable == record.without,
		"保存なしの対照と別プロセスのF5再開で戦果・章の結末が一致する"):
		print("対照 ", record.without, " 再開 ", comparable)
	else:
		print("OBJECT_RESUME_TICKS=%d,%d,%d" % [restored.broke, restored.signal, restored.tick])


# 作者の地図を作品へ組み込み、元のファイルを外した登録ゲームを作る。
func _register_game() -> bool:
	var folder := ProjectSettings.globalize_path("user://object-resume-" + run_id)
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "試験作品のフォルダーを用意"):
		return false
	var map: Dictionary = Data.load_json(game_path)
	map.gimmicks.append("test_damage")
	# 別の物、選んだ物の順に台本の範囲被害を受ける。破壊や合図の記録へは直接触らない。
	var tracks: Array = []
	for placed: Dictionary in map.objects:
		var event_name: String = placed.get("event_name", "")
		if event_name in [OTHER, TARGET]:
			var start := 0.2 if event_name == OTHER else 1.0
			tracks.append({"type": "hazard", "dps": 180.0, "shape": "circle",
				"center": [float(placed.x) + 0.5, float(placed.y) + 0.5],
				"radius": 0.2, "t0": start, "t1": start + 0.4})
	if not _check(tracks.size() == 2, "名前付きの二つの配置に被害範囲を付ける"):
		return false
	map.gimmick_scripts.test_damage = {"name": "二つの落石", "tracks": tracks}
	var prepared_map := folder.path_join("戦場.json")
	if not _check(_write(prepared_map, map), "範囲被害のある試験地図を用意"):
		return false
	var doc: Dictionary = Data.load_json("res://data/strategy/city_workshop.json")
	for base: Dictionary in doc.bases:
		if base.id == "workshop_city":
			base.maps.default = prepared_map
			base.battle_time_limit_sec = 4
			base.battle_gimmicks = []
	doc.name = "雪だるまのある戦場"
	doc.events = [{"id": "river_story", "name": "雪の戦場", "start": "siege", "nodes": [
		{"id": "siege", "kind": "battle", "base": "workshop_city",
			"win": "signal", "lose": "signal", "timeout": "signal"},
		{"id": "signal", "kind": "branch", "lua": 'return battle_signal("OBJECT_SIGNAL")',
			"yes": "broken", "no": "intact"},
		{"id": "broken", "kind": "end", "text": ENDING},
		{"id": "intact", "kind": "end", "text": "入口はまだ残っている。"},
	]}]
	var authored := folder.path_join("作品.json")
	if not _check(_write(authored, doc), "地図と章の合図を同じ試験作品に保存"):
		return false
	var pack := Catalog.Portable.export_game(folder, {"name": doc.name,
		"factions": [{"id": "blue", "name": "西の渡し場", "kind": "faction"}],
		"scenarios": [{"id": "snow", "name": doc.name, "source": authored, "factions": {"blue": "blue"}}]})
	if not _check(pack.problem.is_empty(), "通常ゲーム用に書き出す " + String(pack.problem)):
		return false
	var moved := folder.path_join("移設先")
	if not _check(DirAccess.rename_absolute(String(pack.path).get_base_dir(), moved) == OK
		and DirAccess.rename_absolute(authored, authored + ".offline") == OK
		and DirAccess.rename_absolute(prepared_map, prepared_map + ".offline") == OK,
		"書き出し先を移し、元の作品と地図を参照できなくする"):
		return false
	var manifest := moved.path_join("game.json")
	var prepared: Dictionary = Data.load_json(manifest)
	game_id = String(prepared.id)
	var launch := await _open_launcher()
	if not _check(launch != null and _press_named(launch, "RegisterExistingGame"), "ゲーム選択から登録する"):
		return false
	var dialogs := launch.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1 and dialogs[0].visible, "登録用のファイル選択窓を開く"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	return _check(Catalog.game(game_id).get("manifest_path") == manifest,
		"移設した game.json が登録元になる")


# 戦場に出入りする通常の画面と入力を通す。
func _mission(resume: bool) -> Dictionary:
	var label := "再開" if resume else "対照"
	var bridge := root.get_node("Bridge")
	var game := await _registered_title()
	if not _check(game != null and bridge.game_profile == game_id and not bridge.trial_play
		and _press_named(game, "GameMenuNew") and _press_named(game, "GameFaction_blue")
		and _press(game._story_view, "戦略地図へ"), label + "で登録ゲームの通常タイトルから始める"):
		return {}
	await process_frame
	game.core.weather["center"] = "clear"
	game.core.rng.seed = 711
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == "pilot":
			game.person_list.select(i)
			break
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃"), label + "で拠点と部隊を選んで出撃"):
		return {}
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), label + "で通常戦闘を選ぶ"):
		return {}
	var battle := await _wait_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.sim.structures.list.size() == 2,
		label + "で書き出した二つの耐久物を実戦に配置する"):
		return {}
	battle.set_process(false)
	battle.paused = false
	var sim = battle.sim
	var target := _structure(battle, TARGET)
	var other := _structure(battle, OTHER)
	if not _check(not target.is_empty() and not other.is_empty(), label + "で配置を名前で照合する"):
		return {}
	while other.state != "broken" and sim.tick < 29 and sim.winner == -1:
		battle._process(sim.dt)
	if not _check(other.state == "broken" and target.state != "broken" and sim.battle_signals().is_empty(),
		label + "で別の物だけが壊れても合図は出ない"):
		return {}
	while target.state != "broken" and sim.tick < 90 and sim.winner == -1:
		battle._process(sim.dt)
	var broke: int = sim.tick
	if not _check(target.state == "broken" and sim.winner == -1 and sim.battle_signals().is_empty(),
		label + "で対象の破壊直後、条件判定より前の刻みを確認する"):
		return {}
	if resume:
		_save_at_break(broke)
		return {}
	return await _complete_mission(battle, broke, label)


# 戦闘の残りを進め、戦果と実際に表示された結末を採取する。
func _complete_mission(battle: Node, broke: int, label: String) -> Dictionary:
	var sim = battle.sim
	var signalled := -1
	while sim.tick < 120 and sim.winner == -1:
		battle._process(sim.dt)
		if signalled < 0 and not sim.battle_signals().is_empty():
			signalled = sim.tick
	var matching: Array = sim.gimmicks.gimmicks.filter(
		func(entry: Dictionary) -> bool: return entry.data.get("result_signal") == "OBJECT_SIGNAL")
	if not _check(matching.size() == 1 and signalled == broke + 7 and sim.winner == BattleTime.TIMEOUT_WINNER
		and sim.battle_signals() == ["OBJECT_SIGNAL"], label + "で6刻み待ち、一度の合図を戦果まで保持する"):
		return {}
	var outcome := {"broke": broke, "signal": signalled, "tick": sim.tick}
	_key(KEY_ENTER)
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.last_battle_facts.get("battle_signals") == ["OBJECT_SIGNAL"]
		and game.core.story.get("battle_timed_out"), label + "でEnterから時間切れと合図を戦略へ返す"):
		return {}
	outcome.facts = game.core.last_battle_facts.duplicate(true)
	var commander: Dictionary = game.core.persons.pilot
	outcome.pilot = [commander.base, int(commander.troops), commander.acted]
	outcome.owner = game.core.bases.workshop_city.owner
	outcome.money = [game.core.faction("blue").money, game.core.faction("wild").money]
	if label == "再起動後":
		var bridge := root.get_node("Bridge")
		var saved: Dictionary = Data.load_json(bridge.save_path(0))
		if not _check(not saved.has("active_battle") and saved.get("story", {}).get("battle_signals") == ["OBJECT_SIGNAL"],
			"戦略へ戻ると同じF5枠が合図付きの適用済み戦果に更新される"):
			return {}
	if not _check(_press(game.dialog, "閉じる [Esc]"), label + "で戦果画面を閉じる"):
		return {}
	var deadline := Time.get_ticks_msec() + 5000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == "broken" and _displays(story, ENDING),
		label + "で破壊の合図がある章の結末を表示する"):
		return {}
	outcome.ending = story.flow.current_id
	return outcome


# 戦闘画面へのF5入力で、破壊済み・合図前の記録を作る。
func _save_at_break(tick: int) -> void:
	var bridge := root.get_node("Bridge")
	var slot: String = bridge.save_path(0)
	if not _check(slot.begins_with("user://game_saves/" + game_id + "/") and not FileAccess.file_exists(slot),
		"通常ゲーム固有の空の枠を使う"):
		return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(slot), "実F5で通常ゲームの枠を作る " + bridge.save_problem):
		return
	var saved: Dictionary = Data.load_json(slot)
	var active: Dictionary = saved.get("active_battle", {})
	if _check(int(active.get("tick", -1)) == tick and not String(active.get("checkpoint", "")).is_empty(),
		"破壊直後の刻みと戦闘中の記録を保存する"):
		stored_tick = tick
		stored_hash = FileAccess.get_sha256(slot)


# 登録ゲームの続きからF5の枠を開き、保存時の状態を照合する。
func _resume_battle(tick: int, hash_before: String) -> Node:
	var bridge := root.get_node("Bridge")
	var game := await _registered_title()
	if not _check(game != null and _press_named(game, "GameMenuContinue")
		and _press(game.dialog, "すばやく 0", true), "普通の続きから同じF5枠を選ぶ " + bridge.load_problem):
		return null
	var battle := await _wait_scene(BATTLE_SCENE)
	if not _check(battle != null and battle.paused and battle.sim.tick == tick
		and _structure(battle, TARGET).get("state") == "broken" and battle.sim.battle_signals().is_empty()
		and FileAccess.get_sha256(bridge.save_path(0)) == hash_before,
		"同じ破壊状態へ戻り、合図はまだ出ていない " + bridge.load_problem):
		return null
	battle.set_process(false)
	battle.paused = false
	return battle


# ゲーム選択を起動し直す。
func _open_launcher() -> Node:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	bridge.battle_save_id = ""
	if change_scene_to_file(LAUNCHER_SCENE) != OK:
		return null
	return await _wait_scene(LAUNCHER_SCENE)


# ゲーム選択から登録作品の通常タイトルを開く。
func _registered_title() -> Node:
	var launch := await _open_launcher()
	if launch == null or not _press_named(launch, "GameSelect_" + game_id) or not _press_named(launch, "LaunchSelectedGame"):
		return null
	return await _wait_scene(STRATEGY_SCENE)


# 遷移の失敗を待ち続けない。
func _wait_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 8000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene


# 戦闘中の配置をイベント用の名前から取り出す。
func _structure(battle: Node, event_name: String) -> Dictionary:
	for item: Dictionary in battle.sim.structures.list:
		if item.ob.get("event_name", "") == event_name:
			return item
	return {}


# 画面にキーの押下と解放を送る。
func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		root.push_input(key, true)


# 一意の名前を持つボタンを押す。
func _press_named(panel: Node, node_name: String) -> bool:
	var button := panel.find_child(node_name, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


# ラベルの一致で表示中のボタンを押す。
func _press(panel: Node, label: String, partial := false) -> bool:
	if panel != null:
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not button.disabled:
				if button.text == label or (partial and button.text.begins_with(label)):
					button.pressed.emit()
					return true
	return false


# 章画面の表示を実際の文字で照合する。
func _displays(story: Control, text: String) -> bool:
	for label: Label in story.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == text:
			return true
	return false


# 試験の入力データを書き込む。
func _write(path: String, value: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value))
	file.close()
	return true
