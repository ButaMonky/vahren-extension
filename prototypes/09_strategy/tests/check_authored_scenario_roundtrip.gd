extends SceneTree

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const CITY := "res://data/maps/town_workshop.json"
const TITLE := "水路の街・作者の試演"
const AUTHOR_RIG := "試演の見張り"

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://authored-roundtrip-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var work_path := folder.path_join("city.work.json")
	var map_path := folder.path_join("city.json")
	var rig_path := folder.path_join("guard.json")
	var scenario_path := folder.path_join("scenario.json")

	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var editor := current_scene
	editor.open_tab(CITY)
	editor.map.name = TITLE
	_check(editor._save(work_path), "地図の作業ファイルを保存")
	editor.close_tab(editor.doc_i, true)
	_check(editor.open_tab(work_path) >= 0 and editor.map.name == TITLE, "地図の作業ファイルを開き直す")
	_check(editor._export_map(map_path), "戦闘用の地図を書き出す")
	_check(Loader.load_json(map_path).name == TITLE, "書き出した地図は編集後の名前を含む")
	editor.set_mode("motion_maker")
	editor.motion_maker.draft.name = AUTHOR_RIG
	editor.motion_maker._save_to(rig_path)
	var rig := Rig.load_file(rig_path)
	_check(rig.get("name") == AUTHOR_RIG and not rig.get("parts", []).is_empty(), "自作の動きと画像を保存")

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._open_strategy_workshop()
	var workshop: Control = game.get_child(game.get_child_count() - 1)
	workshop.selected = "workshop_city"
	workshop._refresh()
	var chooser := _browse(workshop._inspector, workshop, "ゲーム用の地図を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	chooser.file_selected.emit(ProjectSettings.globalize_path(work_path))
	_check(workshop.doc.get_base("workshop_city").maps.default == "maps/town_workshop.json"
		and workshop._status.text.begins_with("ゲーム用の地図を選んで"), "作業ファイルには地図を差し替えず書き出しを案内")
	await process_frame
	chooser = _browse(workshop._inspector, workshop, "ゲーム用の地図を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	var external_map := ProjectSettings.globalize_path(map_path)
	chooser.file_selected.emit(external_map)
	_check(workshop.doc.get_base("workshop_city").maps.default == external_map
		and workshop._status.text.ends_with("city.json"), "拠点に編集した地図を割り当てる")
	await process_frame
	workshop._open_events()
	var events: Control = workshop.get_child(workshop.get_child_count() - 1)
	var shot = events._shot
	shot.select_track(1)
	for button in shot._fields.get_children():
		if button is Button and button.text.ends_with("素材と時間"):
			button.pressed.emit()
			break
	chooser = _browse(shot._fields, shot, "素材を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	var external_rig := ProjectSettings.globalize_path(rig_path)
	chooser.file_selected.emit(external_rig)
	_check(shot.shot.tracks[1].source == external_rig, "演出の立ち絵に保存した動きを割り当てる")
	workshop._save(scenario_path)
	workshop.queue_free()
	await process_frame

	workshop = MapEditor.new()
	workshop.play_requested.connect(func(data: Dictionary): game._workshop_scenario = data)
	game.add_child(workshop)
	workshop._load(scenario_path)
	_check(workshop.doc.get_base("workshop_city").maps.default == external_map
		and workshop.doc.data.events[0].nodes[0].shot.tracks[1].source == external_rig, "保存したシナリオを開き直す")
	workshop._play()
	workshop.queue_free()
	await process_frame
	game._start_new("blue")
	var intro: Control = game._story_view
	_check(intro != null and intro.flow.current().id == "opening", "作者のシナリオでゲームを始める")
	var track: Dictionary = intro.flow.current().shot.tracks[1]
	var loaded: Dictionary = intro._canvas._rig(track.source)
	_check(loaded.get("name") == AUTHOR_RIG
		and FileAccess.file_exists(Rig.image_path(track.source, String(loaded.parts[0].image))), "ゲーム中の演出が作者のJSONと隣のPNGを読む")
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.map == external_map, "出撃先が書き出した地図を指す")
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	_check(sim.map.name == TITLE, "通常の戦闘で書き出した地図が開く")
	var at := Vector2i(12, 10)
	var before: int = sim.map.h_at(at)
	var changed := false
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
		changed = changed or sim.map.h_at(at) != before
	_check(sim.winner == 0 and changed, "地図の仕掛けが動き戦闘に勝利する")
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	game._close_dialog()
	game._process(0.0)
	var after: Control = game._story_view
	_check(after != null and after.flow.current().id == "return_home", "戦闘から勝利後の演出に進む")
	if after != null:
		after._advance()
		_check(after.flow.current().kind == "end", "シナリオが結末に到達する")
	root.get_node("Bridge").core = null
	_finish(folder)


func _browse(fields: Control, parent: Node, label: String) -> FileDialog:
	for button in fields.get_children():
		if button is Button and button.text == label:
			button.pressed.emit()
			for node in parent.get_children():
				if node is FileDialog:
					_check(node.access == FileDialog.ACCESS_FILESYSTEM, "プロジェクト外のファイルを選べる")
					return node
	_check(false, "選ぶボタンからファイルの窓が開く: " + label)
	return null


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)


func _finish(folder: String) -> void:
	var parts := folder.path_join("guard_parts")
	for file in DirAccess.get_files_at(parts):
		DirAccess.remove_absolute(parts.path_join(file))
	DirAccess.remove_absolute(parts)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("制作から戦闘まで　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
