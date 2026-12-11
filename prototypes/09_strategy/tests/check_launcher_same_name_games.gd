# ランチャーで同名のゲームが見分けられ、各行が対応する登録IDで選ばれることを確かめる。
extends SceneTree

const SELECTOR := "res://scenes/game_launcher.tscn"
const Package := preload("res://scripts/strategy/portable_game.gd")
const SAMPLE := "res://data/strategy/wanderer_snow_trial.json"
const IMAGE := "res://data/strategy/world.png"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://same-name-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_absolute(folder)
	var ids: Array[String] = []
	for title: String in ["同じ名前", "同じ名前", "ひとり名"]:
		var draft := {"name": title, "description": "説明", "background": IMAGE, "icon": IMAGE, "music_path": "",
				"factions": [{"id": "knights", "kind": "faction", "name": "王国"}],
				"scenarios": [{"id": "snow", "name": "峠", "source": SAMPLE, "factions": {"knights": "blue"}, "persons": {}}]}
		var made := Package.export_game(folder, draft)
		var linked := Package.register(String(made.get("path", "")))
		if linked.problem.is_empty():
			ids.append(String(linked.game.id))
	_check(ids.size() == 3 and ids[0] != ids[1], "三件を別IDで登録")
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	var launcher: Control = current_scene
	var rows := {}
	for id in ids:
		var row := launcher.find_child("GameSelect_" + id, true, false) as Button
		if _check(row != null, "行がある " + id):
			rows[id] = row
	if rows.size() == 3:
		_check(rows[ids[0]].text != rows[ids[1]].text and rows[ids[0]].text.begins_with("同じ名前（") and rows[ids[1]].text.begins_with("同じ名前（"), "同名は括弧つきで区別")
		_check(rows[ids[2]].text == "ひとり名", "単独の名前は不変")
		for id in ids:
			var path: String = Package.registered_games().filter(func(g: Dictionary) -> bool: return g.id == id)[0].manifest_path
			_check(rows[id].tooltip_text == path, "tooltip に保存先のパス")
			rows[id].pressed.emit()
			_check(launcher._selected == id and launcher._location.text.contains(path.get_base_dir()), "行が対応する登録IDを選び保存先を詳細に出す")
	for id in ids:
		DirAccess.remove_absolute(Package.REGISTRY_DIR.path_join(id + ".json"))
	_remove(folder)
	print("同名ゲーム表示　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _remove(path: String) -> void:
	for dir in DirAccess.get_directories_at(path):
		_remove(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
	return ok
