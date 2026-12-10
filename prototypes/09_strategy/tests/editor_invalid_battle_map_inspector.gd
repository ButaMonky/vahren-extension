# ファイルはあるが開始できない戦場を、作品検査から該当の季節へ移って直す。
extends "res://tests/check_strategy_project_inspector.gd"

const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const MAP := "res://data/maps/st_field.json"
const BROKEN := {
	"spring": ["構文", "{ broken"],
	"summer": ["地形", {"format": "vahren-map", "version": 1, "size": [2, 1],
		"terrain_palette": {".": "grass"}, "terrain": [".."]}],
	"autumn": ["記号", {"format": "vahren-map", "version": 2, "size": [2, 1],
		"terrain_palette": {".": "grass"}, "terrain": [".?"], "height": ["0000"]}],
	"winter": ["書き出した", {"format": "vahren-map", "version": 1, "editor_layers": []}],
}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json(WORKSHOP)
	var draft_base := _from(editor.initial_data.bases, TARGET_BASE)
	var original: String = draft_base.maps.default
	var paths := {}
	for slot: String in BROKEN:
		var path := "user://map-inspector-%d-%d-%s.json" % [OS.get_process_id(), Time.get_ticks_usec(), slot]
		var value: Variant = BROKEN[slot][1]
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not _check(file != null, slot + "の壊れた試験用戦場を作る"):
			_clean(paths)
			editor.free()
			_finish()
			return
		file.store_string(value if value is String else JSON.stringify(value))
		file.close()
		paths[slot] = path
		draft_base.maps[slot] = path
	root.add_child(editor)
	await process_frame
	_press(editor, "作品の検査…")
	var dialog := _inspection(editor)
	var list := _list(dialog)
	var count := 0
	for i in list.item_count:
		var row: Dictionary = list.get_item_metadata(i)
		if row.route == "base" and row.id == TARGET_BASE and row.has("map_slot"):
			count += 1
	_check(count == BROKEN.size(), "既存ファイルの四つの問題を、季節ごとに一件ずつ案内する")
	for slot: String in BROKEN:
		var index := _map_issue(list, slot)
		_check(index >= 0 and BROKEN[slot][0] in String(list.get_item_metadata(index).message), slot + "の壊れた理由が分かる")
	_close(dialog)
	await process_frame
	if _failed > 0:
		_clean(paths)
		editor.queue_free()
		await process_frame
		_finish()
		return
	var capture_path := OS.get_environment("VAHREN_INVALID_MAP_INSPECTOR_CAPTURE")
	var capture := not capture_path.is_empty() and DisplayServer.get_name() != "headless"
	for slot: String in BROKEN:
		_press(editor, "作品の検査…")
		dialog = _inspection(editor)
		list = _list(dialog)
		if not _jump(dialog, _map_issue(list, slot)):
			break
		for frame: int in range(3):
			await process_frame
		var picker := editor.find_child("StrategyBaseMapPicker", true, false) as Button
		if not _check(editor.selected == TARGET_BASE and editor._repair_map_slot == slot
				and picker != null and picker.has_focus(), slot + "の戦場の欄を開いて強調する"):
			break
		if capture and slot == "spring":
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			_check(shot.get_size() == Vector2i(1920, 1080) and shot.save_png(capture_path) == OK, "該当の戦場欄を実描画で保存する")
		picker.pressed.emit()
		var choose := picker.get_tree().root.find_children("*", "FileDialog", true, false).back() as FileDialog
		choose.file_selected.emit(paths[slot])
		await process_frame
		var base := editor.doc.get_base(TARGET_BASE)
		_check(base.maps[slot] == paths[slot] and BROKEN[slot][0] in editor._status.text,
			slot + "の壊れた候補は上書きせず、理由を示す")
		editor._battle_map_picker.pressed.emit()
		choose = root.find_children("*", "FileDialog", true, false).back() as FileDialog
		choose.file_selected.emit(ProjectSettings.globalize_path(MAP))
		await process_frame
		_check(base.maps[slot] == MAP and base.maps.default == original, slot + "だけを入れ替える")
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	for slot: String in BROKEN:
		_check(_map_issue(list, slot) < 0, slot + "の修正後は検査から消える")
	_close(dialog)
	await process_frame
	var play: Array[Dictionary] = []
	editor.play_requested.connect(func(work: Dictionary): play.append(work))
	var ready := _check(_press(editor, "試遊") and play.size() == 1, "直した作品で通常の試遊を始められる")
	_clean(paths)
	editor.queue_free()
	await process_frame
	if ready:
		await _start_repaired_battle(play[0])
	_check(_passed + _failed == 36 + int(capture), "すべての確認を通った")
	_finish()


# 修正した冬の戦場を実際の出撃ダイアログから読み込む。
func _start_repaired_battle(work: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_builtin_story(work)
	game._start_new("blue")
	game._close_story()
	for season: Dictionary in game.core.rules.seasons:
		if season.id == "winter":
			game.core.month = int(season.months[0])
			break
	var attack: Dictionary = game.core.make_attack(["pilot", "escort"], TARGET_BASE)
	if not _check(not attack.has("error") and game.core.season().id == "winter"
			and StrategyBattle.build_stage(game.core, attack, "attack").map == MAP, "冬の出撃で入れ替えた戦場を選ぶ"):
		bridge.core = null
		return
	game._open_battle_dialog(attack, "attack")
	if not _press(game.dialog, "戦う（戦闘画面へ）"):
		_check(false, "通常戦闘を開く")
		bridge.core = null
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	_check(battle.sim != null and battle.sim.map.name == Loader.load_json(MAP).name, "通常戦闘で修正後の地図を開く")
	bridge.core = null
	unload_current_scene()
	await process_frame


func _map_issue(list: ItemList, slot: String) -> int:
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.route == "base" and issue.id == TARGET_BASE and issue.get("map_slot") == slot:
			return i
	return -1


func _clean(paths: Dictionary) -> void:
	for path: String in paths.values():
		DirAccess.remove_absolute(path)


func _finish() -> void:
	print("戦場ファイルの検査　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
