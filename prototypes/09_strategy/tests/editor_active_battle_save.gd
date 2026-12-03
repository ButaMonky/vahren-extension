# 通常戦略から戦い、F5で保存してタイトルから別の戦闘に読み戻す。
extends "res://tests/editor_blank_project_campaign.gd"

const Map := preload("res://scripts/battle_map.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const BundleAssets := preload("res://scripts/strategy/scenario_assets.gd")
const BUNDLE := "user://active-battle-442-work/"
const BRIDGE_CELL := Vector2i(13, 10)
const FIXTURE := "user://active-battle-442-map.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path(BUNDLE).trim_suffix("/")
	var args := OS.get_cmdline_user_args()
	var path: String = _bridge.save_path(0)
	if "442-resume" in args:
		await _resume()
	else:
		if _check(not FileAccess.file_exists(path), "空の試験用保存枠"):
			await _begin()
		if _failed == 0 and not "442-capture" in args:
			await _resume()
	if not "442-capture" in args:
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(FIXTURE)
		_remove_tree(_folder)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("戦闘画面の保存と再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 台本の足場・地形・未発火の条件と、別の兵種を扱う小さな自作戦場を作る。
func _install_fixture(game: Node) -> bool:
	var map_doc := Map.blank_dict(16, 12)
	for y in 12:
		map_doc.height[y] = "40".repeat(16)
	map_doc.objects = [{"id": "bridge_wood", "x": 13, "y": 10, "event_name": "試験の橋"}]
	map_doc.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	map_doc.gimmicks = ["bridge_442", "reserve_442"]
	map_doc.gimmick_scripts = {
		"bridge_442": {"name": "橋が崩れる", "start": {"type": "time", "t": 0}, "tracks": [
			{"type": "object_change", "at": 0.5, "object": "試験の橋", "to": "bridge_debris"},
			{"type": "terrain", "t0": 0.2, "duration": 1.6, "cells": [[13, 10, 8, ""]]},
		]},
		"reserve_442": {"name": "次の合図", "start": {"type": "time", "t": 0},
			"trigger": {"lua": "return battle_tick() >= 60"}, "tracks": []},
	}
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map_doc))
	file.close()
	var scenario: Dictionary = game._workshop_scenario
	for base: Dictionary in scenario.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(FIXTURE)}
	var units: Dictionary = Loader.load_json("res://data/units.json")
	scenario.unit_defs = {
		"checkpoint_archer": units.archer.merged({"speed": 0.0, "range": 10.0, "atk": 32,
			"cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 10.0}}, true),
		"checkpoint_guard": units.soldier.merged({"speed": 0.0, "hp": 60, "atk": 0, "def": 0}, true),
	}
	for person: Dictionary in scenario.persons:
		if person.id == "pilot":
			person.leader = "checkpoint_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "checkpoint_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(scenario, {})
	var folder := ProjectSettings.globalize_path(BUNDLE)
	if writer.export_portable(folder) != OK:
		print(writer.problem)
		return false
	var receiver := Authoring.new()
	var scenario_path := folder.path_join(SCENARIO_FILE)
	if receiver.open(scenario_path) != OK:
		print(receiver.problem)
		return false
	game._workshop_scenario = receiver.data
	game._workshop_portable_work = BundleAssets.portable_identity(scenario_path)
	return true


# 実際のタイトルから出撃し、完了した刻みの直後にF5を送る。
func _begin() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "水路の街の見本を遊ぶ") and _install_fixture(game)
			and _press(game.dialog, "渡し場の評議会　（", true), "通常タイトルで作品を選び、評議会を開始"):
		return
	var story: Control = game._story_view
	if not _check(story != null, "通常の冒頭演出が再生される"):
		return
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"),
			"会話の選択から出撃待ちへ進む"):
		return
	_click(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			_click(game.person_list, game.person_list.get_item_rect(row).get_center())
			break
	if not _check(_press(game, "出撃"), "実際の出撃操作で部隊を選ぶ"):
		return
	_click(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦うを選び通常戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.sim.set_auto(0, true)
	while battle.sim.tick < 24 and battle.sim.winner == -1:
		battle.sim.step()
	if not _check(_in_progress(battle.sim), "進行中の弾、崩落した橋、高さと未発火条件が同じ刻みにある"):
		return
	_key(KEY_F5)
	var path: String = _bridge.save_path(0)
	if not _check(FileAccess.file_exists(path), "通常戦闘のF5で保存枠が作られる"):
		return
	var saved: Dictionary = Loader.load_json(path)
	_check(int(saved.get("active_battle", {}).get("tick", -1)) == battle.sim.tick
		and _bridge.save_info(0).contains("戦闘中"), "完了した刻みと戦闘中の表示を保存する")
	print("戦闘初期化時の保存準備 %.2f ms" % battle._save_prepare_ms)
	if not _check(_press(battle, "保存してタイトルへ"), "通常の操作で保存してタイトルへ中断する"):
		return
	await scene_changed
	_check(_bridge.core == null and _bridge.battle_request.is_empty() and _bridge.battle_result.is_empty(),
		"中断は戦略の勝敗や領地に反映しない")


# 別プロファイルでも、通常の枠から作品を選び直せる。
func _resume() -> void:
	var path: String = _bridge.save_path(0)
	var saved: Dictionary = Loader.load_json(path)
	var earlier: PackedByteArray = Marshalls.base64_to_raw(String(saved.active_battle.checkpoint))
	var game := await _title()
	_bridge.battle_request.clear()
	var invalid := saved.duplicate(true)
	invalid.active_battle.checkpoint = "AQID"
	_write(path, invalid)
	if not _check(_choose_saved_work(game)
			and _bridge.core == null and _bridge.battle_request.is_empty() and current_scene == game,
			"壊れた記録を選んでもタイトルから移動せず状態を維持"):
		return
	_write(path, saved)
	game = await _title()
	if not _check(_choose_saved_work(game), "通常タイトルのロード一覧で戦闘中の枠を選べる"):
		return
	await process_frame
	if not _check(current_scene != game, "タイトルから戦闘へ移動する"):
		return
	var battle := current_scene
	if not _check(battle.paused and _in_progress(battle.sim) and battle.sim.capture_checkpoint() == earlier,
			"新しい戦闘に同じ刻み・弾・地形と予約を復元して一時停止"):
		return
	var capture_path := OS.get_environment("VAHREN_BATTLE_SAVE_CAPTURE")
	if not capture_path.is_empty():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		print("再開直後の画面 ", image.get_size())
		_check(image.save_png(capture_path) == OK, "再開直後の画面を撮影")
	_key(KEY_3)
	_key(KEY_SPACE)
	var limit := Time.get_ticks_msec() + 30000
	while battle.sim.winner == -1 and Time.get_ticks_msec() < limit:
		await process_frame
	if not _check(battle.sim.winner == 0 and battle.sim.gimmicks._pending.is_empty(),
			"再開した戦闘は未発火条件を処理し、通常プレイで勝利"):
		return
	var anchored: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_key(KEY_F5)
	_check(FileAccess.get_file_as_bytes(path) == anchored, "決着後のF5では戦闘途中の枠を上書きしない")
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var finished: Dictionary = Loader.load_json(path)
	if not _check(game.core.bases.workshop_city.owner == "blue" and game.core.story.get("battle_won") == true
			and not finished.has("active_battle"), "勝敗と経験値を一度反映し、同じ枠を戦略セーブにする"):
		return
	var experience: int = game.core.persons.pilot.exp
	for attempt in 2:
		game = await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
				and current_scene == game and game.core.bases.workshop_city.owner == "blue"
				and game.core.persons.pilot.exp == experience and game._story_view != null,
				"同じ枠を読み直しても再戦せず、領地と経験値を二重加算しない"):
			return


# 元の作品が移動していたら、通常ロードの案内から受取先を指定する。
func _choose_saved_work(game: Node) -> bool:
	if not _press(game.dialog, "続きから（ロード）") or not _press(game.dialog, "すばやく 0", true):
		return false
	if _press(game.dialog, "作品ファイルを選ぶ…"):
		var picker := _last_file(game)
		if picker == null:
			return false
		picker.file_selected.emit(ProjectSettings.globalize_path(BUNDLE.path_join(SCENARIO_FILE)))
	return true


# 保存前と復元直後に、戦闘の同じ状態を個別に確かめる。
func _in_progress(sim) -> bool:
	return sim.tick == 24 and sim.map.h_at(BRIDGE_CELL) > 64 \
		and sim.map.object_by_event_name("試験の橋").id == "bridge_debris" \
		and sim.map.obj_walk[sim.map.idx(BRIDGE_CELL)] == 0 \
		and not sim.native.get_homing_shots().is_empty() and sim.gimmicks._pending.size() == 1


func _write(path: String, saved: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved, " ", false, true))
	file.close()
