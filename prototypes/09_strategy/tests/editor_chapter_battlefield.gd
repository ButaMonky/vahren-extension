# 同じ拠点で二度出撃し、移設・戦略保存・戦闘中保存から新しい戦場を開く。
extends "res://tests/editor_active_battle_save.gd"

const WORK := "res://data/strategy/rebuilt_pass.json"
const ALTERNATE := "回廊のある新市街.json"
const ALT_WIDTH := 68
const ALT_HEIGHT := 48
var received := ""


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path("user://chapter-battlefield-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_folder)
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空の戦闘中保存枠を使う"):
		received = await _author()
		if not received.is_empty():
			await _play_rebuild()
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("章の戦場を作者画面と通常出撃で確認 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author() -> String:
	var map_path := _folder.path_join(ALTERNATE)
	var destination := Map.blank_dict(ALT_WIDTH, ALT_HEIGHT)
	destination.deploy = [
		{"name": "街道", "role": "attack", "dir": "west", "rect": [[4, 22], [8, 26]]},
		{"name": "市街", "role": "defend", "rect": [[52, 22], [58, 26]]},
	]
	_write(map_path, destination)
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(WORK)
	await process_frame
	var base: Dictionary = editor.doc.get_base("pass")
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(base.x, base.y)))
	await process_frame
	var id := editor.find_child("StrategyChapterBattlefieldId", true, false) as LineEdit
	if not _check(id != null and id.is_visible_in_tree(), "拠点の戦場登録欄を地図から開く"):
		return ""
	id.text = "rebuilt"
	if not _check(_press(editor, "戦場を登録…"), "戦場IDを指定してゲーム用地図を選ぶ"):
		return ""
	_last_file(editor).file_selected.emit(map_path)
	await process_frame
	if not _check(String(base.maps.get("chapter:rebuilt", "")).get_file() == ALTERNATE,
			"通常の地図と章用の地図を同じ拠点に登録する"):
		return ""
	var capture := OS.get_environment("VAHREN_CHAPTER_BATTLEFIELD_CAPTURE")
	if not capture.is_empty():
		var picker := editor.find_child("StrategyChapterBattlefieldId", true, false) as LineEdit
		var parent := picker.get_parent()
		while not parent is ScrollContainer and parent != editor:
			parent = parent.get_parent()
		if parent is ScrollContainer:
			parent.ensure_control_visible(picker)
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "作者画面を記録する")
	_press(editor, "作品を書き出す…")
	_last_file(editor).dir_selected.emit(_folder)
	await process_frame
	var exported := _folder.path_join("作品-" + String(editor.doc.data.name).strip_edges().validate_filename())
	var moved := _folder.path_join("移設先")
	if not _check(DirAccess.rename_absolute(exported, moved) == OK and DirAccess.remove_absolute(map_path) == OK,
			"作品を移して、元の追加地図を外す " + editor._status.text):
		return ""
	var path := moved.path_join(SCENARIO_FILE)
	var doc := Authoring.new()
	if not _check(doc.open(path) == OK and String(doc.get_base("pass").maps.get("chapter:rebuilt", "")).begins_with(moved + "/assets/"),
			"移設先だけで追加地図を開ける " + doc.problem):
		return ""
	return path


func _play_rebuild() -> void:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(received)
	await process_frame
	if not _check(_press(editor, "試遊") and _press(game.dialog, "渡し守　（", true), "移設した作品を通常タイトルから試遊する"):
		return
	if not _check(_press(game._story_view, "戦略地図へ"), "工事前の出撃へ進む"):
		return
	var battle := await _sortie(game, "mio")
	if battle == null:
		return
	_check(String(_bridge.battle_request.stage.map).ends_with("/st_field.json"), "最初の出撃は元の戦場")
	await _finish_sortie(battle)
	game = current_scene
	if not _check(_press(game.dialog, "閉じる [Esc]"), "最初の戦闘結果を閉じる"):
		return
	await process_frame
	await process_frame
	var story: Node = game._story_view
	if not _check(story != null and story.flow.current_id == "ready" and game.core.bases.pass.name == "北岬の新市街",
			"章の再開発で名前が変わり、指定した戦場を選ぶ"):
		return
	story._advance()
	if not _check(story.flow.current_id == "second" and _press(story, "戦略地図へ"), "戦場IDの分岐を通って同じ拠点へ出撃する"):
		return
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(_bridge.save_path(slot)):
		slot += 1
	var saved: bool = _bridge.save_game(slot)
	var loaded: bool = saved and _bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(_bridge.save_path(slot))
	if not _check(loaded, "再開発後の戦略を保存し開き直す"):
		return
	game._after_load()
	battle = await _sortie(game, "ren")
	if battle == null:
		return
	var active_map := String(_bridge.battle_request.stage.map)
	for tick in 12:
		battle.sim.step()
	var checkpoint_tick: int = battle.sim.tick
	_check(active_map.begins_with(received.get_base_dir() + "/assets/") and battle.sim.map.width == ALT_WIDTH,
		"同じ拠点の二度目の通常出撃で同梱した新しい戦場を開く")
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)) and _bridge.save_info(0).contains("戦闘中"), "新しい戦場で途中保存できる"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
		"タイトルから戦闘中の枠を選ぶ"):
		return
	await process_frame
	await process_frame
	battle = current_scene
	if not _check(battle != game and String(_bridge.battle_request.stage.map) == active_map
		and battle.sim.map.width == ALT_WIDTH and battle.sim.tick == checkpoint_tick,
		"途中保存から同じ戦場・刻みを復元する"):
		return
	await _finish_sortie(battle)
	game = current_scene
	if not _check(_press(game.dialog, "閉じる [Esc]"), "二度目の戦闘結果を閉じる"):
		return
	await process_frame
	await process_frame
	story = game._story_view
	_check(story != null and story.flow.current_id == "end" and _press(story, "閉じる"),
		"再開した戦闘を終え、章の結末まで進む")



func _sortie(game: Node, person: String) -> Node:
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == person:
			game.person_list.select(i)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃"), "部隊を選んで通常出撃 " + person):
		return null
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "同じ拠点の戦闘画面へ進む"):
		return null
	await scene_changed
	current_scene.paused = true
	return current_scene


func _finish_sortie(battle: Node) -> void:
	battle.set_process(false)
	battle.paused = false
	while battle.sim.winner == -1 and battle.sim.tick < 100:
		battle._process(battle.sim.dt)
	battle._back_to_strategy()
	await scene_changed
