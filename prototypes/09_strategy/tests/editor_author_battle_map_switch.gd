# 拠点で戦場の切替を設定し、持ち運び先の通常出撃から保存と再開を通す。
extends "res://tests/editor_active_battle_save.gd"

const START_MAP := "最初.json"
const NEXT_MAP := "川向こう.json"
const EMBEDDED_IMAGE := "合図.png"
const MARK := Vector2i(11, 9)
const SWITCH_SECONDS := 0.25
const SAVE_TICK := 30
const CUE_AT := 0.1
const CUE_LENGTH := 2.0

var received := ""
var saved_tick := -1
var saved_token := PackedByteArray()


func _run() -> void:
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://battle-map-switch-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var source := _folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空の試験用セーブ枠"):
		var draft := _fixture(source)
		if not draft.is_empty():
			received = await _author_switch(draft, source)
			if not received.is_empty():
				await _fight_and_save()
				if saved_tick >= 0:
					await _resume_switch()
		if saved_tick >= 0:
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("作者の戦場切替：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _fixture(source: String) -> String:
	var picture := Image.create_empty(20, 28, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#23e3b1"))
	if picture.save_png(source.path_join(EMBEDDED_IMAGE)) != OK:
		_check(false, "切替先が使う元のPNGを用意")
		return ""
	var map := Map.blank_dict(32, 24)
	map.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[3, 8], [4, 10]]},
		{"name": "東", "role": "defend", "rect": [[9, 8], [10, 10]]},
	]
	_write(source.path_join(START_MAP), map)
	var destination := map.duplicate(true)
	for y in 24:
		destination.height[y] = "18".repeat(32)
	destination.terrain_palette.g = "dirt"
	destination.gimmicks = ["arrived"]
	destination.gimmick_scripts = {"arrived": {"name": "川向こうの合図", "start": {"type": "time", "t": 0}, "tracks": [
		{"type": "terrain", "t0": 0.1, "duration": 0.1, "cells": [[MARK.x, MARK.y, 14, ""]]},
		{"type": "cutscene", "at": CUE_AT, "shot_name": "合図", "shot": {"duration": CUE_LENGTH, "tracks": [
			{"id": "signal", "kind": "portrait", "start": 0.0, "end": CUE_LENGTH,
				"source": "./" + EMBEDDED_IMAGE, "properties": {"x": 1000.0, "y": 500.0, "scale": 3.0}}]}}
	]}}
	_write(source.path_join(NEXT_MAP), destination)
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var units: Dictionary = Loader.load_json("res://data/units.json")
	scenario.unit_defs = {
		"switch_archer": units.archer.merged({"speed": 0.0, "range": 10.0, "atk": 32,
			"cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 10.0}}, true),
		"switch_guard": units.soldier.merged({"speed": 0.0, "hp": 75, "atk": 0, "def": 0}, true),
	}
	for faction: Dictionary in scenario.factions:
		faction.initiative = 400 if faction.id == "blue" else 1
	for person: Dictionary in scenario.persons:
		if person.id == "pilot":
			person.leader = "switch_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "switch_guard"
			person.troops = 0
	var draft := source.path_join("draft.json")
	_write(draft, scenario)
	return draft


func _author_switch(draft: String, source: String) -> String:
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから戦略の制作を開く"):
		return ""
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(draft)
	await process_frame
	var base: Dictionary = editor.doc.get_base("workshop_city")
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(base.x, base.y)))
	await process_frame
	var toggle := editor.find_child("StrategyBattleSwitchEnabled", true, false) as CheckButton
	if not _check(toggle != null, "拠点の戦う地図のそばに戦闘中の切替設定がある"):
		return ""
	if not _check(_press(editor, "ゲーム用の地図を選ぶ…"), "戦う地図の選択窓を開く"):
		return ""
	_last_file(editor).file_selected.emit(source.path_join(START_MAP))
	await process_frame
	toggle = editor.find_child("StrategyBattleSwitchEnabled", true, false) as CheckButton
	toggle.button_pressed = true
	await process_frame
	var moment := editor.find_child("StrategyBattleSwitchAfter", true, false) as SpinBox
	moment.value = SWITCH_SECONDS
	if not _check(_press(editor, "試遊") and editor._status.text.contains("切替先") and editor.is_inside_tree(),
		"切替先が未指定なら欄を案内して試遊しない"):
		return ""
	if not _check(_press(editor, "切替先の地図を選ぶ…"), "切替先のゲーム用地図の選択窓を開く"):
		return ""
	_last_file(editor).file_selected.emit(draft)
	await process_frame
	_check(editor._status.text.contains("ゲーム用") and base.battle_map_switch.map == "",
		"切替先にゲーム用の地図以外は指定できない")
	_press(editor, "切替先の地図を選ぶ…")
	_last_file(editor).file_selected.emit(source.path_join(NEXT_MAP))
	await process_frame
	var config: Dictionary = base.battle_map_switch
	_check(config.after_sec == SWITCH_SECONDS and config.map == source.path_join(NEXT_MAP)
		and String(base.maps.default).get_file() == START_MAP, "最初の地図と切替先、秒数を別々に保存する")
	var next_source := source.path_join(NEXT_MAP)
	var unavailable := source.path_join("外した切替先.json")
	if not _check(DirAccess.rename_absolute(next_source, unavailable) == OK, "切替先の欠落を再現"):
		return ""
	_press(editor, "作品の検査…")
	var issues := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var routed := false
	if issues != null:
		for i in issues.item_count:
			if issues.get_item_metadata(i).get("route") == "repair_battle_switch":
				issues.item_activated.emit(i)
				routed = true
				break
	await process_frame
	var picker := editor.find_child("StrategyBattleSwitchMapPicker", true, false) as Button
	_check(routed and editor.selected == "workshop_city" and picker.has_focus(),
		"欠落の一覧から拠点の切替先の選択欄へ移動する")
	DirAccess.rename_absolute(unavailable, next_source)
	var saved := _folder.path_join("制作中.json")
	_press(editor, "名前を付けて保存…")
	_last_file(editor).file_selected.emit(saved)
	await process_frame
	var reopened := Authoring.new()
	if not _check(reopened.open(saved) == OK and reopened.get_base("workshop_city").battle_map_switch == config,
		"作者の保存を開き直し、秒数と切替先が一致する"):
		return ""
	_press(editor, "作品を書き出す…")
	_last_file(editor).dir_selected.emit(_folder)
	await process_frame
	var exported := _folder.path_join("作品-" + String(editor.doc.data.name).strip_edges().validate_filename())
	var moved := _folder.path_join("移設先")
	if not _check(DirAccess.rename_absolute(exported, moved) == OK, "外部素材を同梱した作品を別の場所へ移す"):
		print(editor._status.text)
		return ""
	for file in [START_MAP, NEXT_MAP, EMBEDDED_IMAGE]:
		if not _check(DirAccess.remove_absolute(source.path_join(file)) == OK, "元の素材を外す　" + file):
			return ""
	var path := moved.path_join(SCENARIO_FILE)
	var loaded := Authoring.new()
	if not _check(loaded.open(path) == OK, "元の地図・PNGが無くても作品を開く"):
		print(loaded.problem)
		return ""
	var raw: Dictionary = Loader.load_json(path)
	var saved_base: Dictionary = raw.bases.filter(func(value): return value.id == "workshop_city")[0]
	var moved_base := loaded.get_base("workshop_city")
	_check(String(saved_base.maps.default).begins_with("./assets/")
		and String(saved_base.battle_map_switch.map).begins_with("./assets/")
		and String(moved_base.maps.default).begins_with(moved + "/assets/")
		and String(moved_base.battle_map_switch.map).begins_with(moved + "/assets/"),
		"初期地図と切替先を別々の同梱パスへ解決する")
	return path


func _fight_and_save() -> void:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(received)
	await process_frame
	if not _check(_press(editor, "試遊") and _press(game.dialog, "渡し場の評議会　（", true),
		"移設先の作品を通常タイトルの試遊で開いて勢力を選ぶ"):
		return
	var story: Control = game._story_view
	if not _check(story != null, "勢力の初めの演出を開く"):
		return
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"),
		"既存のイベントから通常の出撃に進む"):
		return
	_click(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	if not _check(_click_item(game.person_list, "pilot") and _press(game, "出撃"), "人材を選んで出撃する"):
		return
	_click(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	if not battle.sim.auto_teams[0]:
		_key(KEY_C)
	var sim = battle.sim
	if not _check(sim.map.h_at(MARK) == 4 and sim.map_switches == 0 and sim.n == 2,
		"指定した初期戦場で両軍が始まる"):
		return
	var prepared: Array = _bridge.battle_request.stage.events
	var expected_tick := roundi(SWITCH_SECONDS * sim.rate())
	_check(prepared[0].when.t == SWITCH_SECONDS
		and String(prepared[0].do[0].map).begins_with(received.get_base_dir() + "/assets/"),
		"画面で保存した秒数と切替先がステージの台本に渡る")
	var first_switch := -1
	while sim.tick < SAVE_TICK and sim.winner == -1:
		sim.step()
		battle.view.on_step()
		battle._process(0.0)
		if sim.map_switches == 1 and first_switch < 0:
			first_switch = sim.tick
	if not _check(first_switch == expected_tick and sim.map_switches == 1 and sim.map.h_at(MARK) == 38
		and sim.n == 2 and sim.alive_count(0) == 1 and sim.alive_count(1) == 1,
		"指定時刻に一度だけ切り替わり、部隊と切替先独自の地形演出が残る"):
		print("切替=%d / %d 高さ=%d 両軍=%d,%d" % [first_switch, expected_tick, sim.map.h_at(MARK), sim.alive_count(0), sim.alive_count(1)])
		return
	var panel := battle.gimmick_view.get("_cutscene_layer") as CanvasLayer
	var image_source := ""
	if panel != null:
		for child: Node in panel.get_children():
			var pose: Variant = child.get("_pose")
			if child is Control and child.visible and pose is Dictionary and not pose.get("portraits", []).is_empty():
				image_source = String(pose.portraits[0].source)
	_check(image_source.begins_with(received.get_base_dir()) and FileAccess.file_exists(image_source),
		"切替先の演出が元のPNGを外した後も同梱画像を使う")
	_key(KEY_F5)
	var path: String = _bridge.save_path(0)
	if not _check(FileAccess.file_exists(path), "切替後のF5で戦闘中の保存枠を作る"):
		print(_bridge.save_problem)
		return
	var saved: Dictionary = Loader.load_json(path)
	saved_tick = sim.tick
	saved_token = Marshalls.base64_to_raw(String(saved.active_battle.checkpoint))
	_check(int(saved.active_battle.tick) == saved_tick and not saved_token.is_empty(), "完了刻みの記録を保存")
	var state := bytes_to_var(saved_token.slice(0, saved_token.size() - 32)) as Dictionary
	_check(state.route.size() == 1, "保存記録に切替一回が入る")
	var saved_base: Dictionary = saved.bases.filter(func(value): return value.id == "workshop_city")[0]
	var saved_doc_base: Dictionary = saved.scenario.bases.filter(func(value): return value.id == "workshop_city")[0]
	_check(String(saved_base.battle_map_switch.map).begins_with("./assets/")
		and saved_base.battle_map_switch.map == saved_doc_base.battle_map_switch.map,
		"戦略の進行と同梱した作品の双方で、切替先を相対参照として記録する")
	var suspend: Button
	for button: Button in battle.find_children("*", "Button", true, false):
		if button.text == "保存してタイトルへ":
			suspend = button
			break
	await process_frame
	if not _check(battle.gimmick_view.covers_battle_view() and not battle.view.visible
			and suspend != null and suspend.is_visible_in_tree(), "全面演出の間も保存してタイトルへ戻るボタンが見える"):
		return
	var capture := OS.get_environment("VAHREN_SWITCH_SUSPEND_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "全面演出中の保存ボタンを画面に記録する")
	_click(suspend, suspend.size * 0.5)
	if not _check(_bridge.core == null, "通常のマウス操作で戦闘を保存してタイトルへ戻る"):
		return
	await scene_changed


func _resume_switch() -> void:
	var game := await _title()
	if not _check(_choose_saved_work(game), "タイトルから戦闘中の枠を読み戻す"):
		return
	await process_frame
	var battle := current_scene
	if not _check(battle != game and battle.paused and battle.sim.tick == saved_tick
		and battle.sim.map_switches == 1 and battle.sim.capture_checkpoint() == saved_token
		and battle.sim.map.h_at(MARK) == 38, "同じ刻み・部隊・切替先・地形状態で再開する"):
		print(_bridge.save_problem)
		return
	var path: String = _bridge.save_path(0)
	var saved: Dictionary = Loader.load_json(path)
	var spot := Vector2(float(saved.active_battle.view.x), float(saved.active_battle.view.y))
	_check(battle.view.screen_to_map(battle.camera.position).distance_to(spot) < 0.05
		and battle.view.renderer.ground_at(MARK.x, MARK.y) == 38,
		"新しい戦場の表示と保存時のカメラが戻る")
	_key(KEY_3)
	_key(KEY_SPACE)
	var capture := OS.get_environment("VAHREN_MAP_SWITCH_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		var after_cue := ceili((SWITCH_SECONDS + CUE_AT + CUE_LENGTH) * battle.sim.rate()) + 3
		var image_deadline := Time.get_ticks_msec() + 4500
		while battle.sim.tick < after_cue and battle.sim.winner == -1 and Time.get_ticks_msec() < image_deadline:
			await process_frame
		await RenderingServer.frame_post_draw
		_check(battle.sim.tick >= after_cue and battle.gimmick_view._cutscene_item == -1 and battle.sim.map_switches == 1
			and root.get_texture().get_image().save_png(capture) == OK,
			"演出が閉じてから再開した戦場の画面を記録する")
	var deadline := Time.get_ticks_msec() + 16000
	while battle.sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(battle.sim.winner != -1 and battle.sim.map_switches == 1, "試遊で決着し、切替は繰り返さない"):
		return
	var won: bool = battle.sim.winner == 0
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var finished: Dictionary = Loader.load_json(path)
	var owner: String = game.core.bases.workshop_city.owner
	if not _check(not finished.has("active_battle") and game.core.story.get("battle_won") == won
		and owner == ("blue" if won else "wild"), "実際の勝敗を領地と会話に一度反映する"):
		return
	var experience: int = game.core.persons.pilot.exp
	game = await _title()
	_check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and current_scene == game and game.core.bases.workshop_city.owner == owner
		and game.core.persons.pilot.exp == experience, "同じ枠の再読込で再戦せず経験値も増えない")
