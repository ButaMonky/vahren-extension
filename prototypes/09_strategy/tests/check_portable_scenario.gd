# シナリオの持ち運び用フォルダーを、元の素材が無くても開いて遊べるか確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const CITY := "res://data/strategy/city_workshop.json"
const MAP_TITLE := "持ち運び確認用の水路"
const RIG_TITLE := "持ち運び確認用の動き"
const SCENARIO := "シナリオ.json"
const TROOP_ID := "canal_guard"

var passed := 0
var failed := 0
var _folder := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--receive":
		call_deferred("_receive_only", args[1])
	else:
		call_deferred("_run")


# 引き渡しの確認では、別のアプリデータの保存先で移動先の作品だけを開く。
func _receive_only(received: String) -> void:
	var expected_builtin: String = Loader.load_json(CITY).map_image
	await _open_and_play(received.replace("\\", "/").simplify_path(), expected_builtin)
	_finish()


# プロジェクト外に元の地図・動き・部品を作り、戦略エディターで書き出す。
func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://portable-scenario-%d" % Time.get_ticks_usec())
	var source := _folder.path_join("source")
	var move_from := _folder.path_join("old-profile")
	var move_to := _folder.path_join("new-profile")
	for directory in [source.path_join("front"), source.path_join("back"), move_from, move_to]:
		DirAccess.make_dir_recursive_absolute(directory)
	var map_path := source.path_join("canal.json")
	var map_data: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map_data.name = MAP_TITLE
	var map_file := FileAccess.open(map_path, FileAccess.WRITE)
	map_file.store_string(JSON.stringify(map_data))
	map_file.close()

	var unit_defs: Dictionary = Loader.load_json("res://data/units.json")
	var rig_path := source.path_join("motion.json")
	var troop_path := source.path_join("troop.json")
	var rig := Rig.load_file(unit_defs.workshop_spearman.motion)
	rig.name = RIG_TITLE
	var parts: Array = rig.parts
	var builtin: String = unit_defs.workshop_spearman.motion
	for part: Dictionary in parts:
		for key: String in ["image", "image_far"]:
			if not String(part.get(key, "")).is_empty():
				part[key] = Rig.image_path(builtin, part[key])
	for replacements: Dictionary in rig.get("expressions", {}).values():
		for id: String in replacements:
			replacements[id] = Rig.image_path(builtin, replacements[id])
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(source.path_join("front/frame.png"))
	image.fill(Color.BLUE)
	image.save_png(source.path_join("back/frame.png"))
	parts[0].image = "front/frame.png"
	parts[0].image_far = "back/frame.png"
	_check(Rig.save_file(rig_path, rig) == OK, "別フォルダーに動きと同名の部品PNGを作る")
	_check(Rig.save_file(troop_path, rig) == OK, "配下専用の動きを作る")
	var audio_path := source.path_join("ambience.wav")
	var audio := AudioStreamWAV.new()
	audio.mix_rate = 8000
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(12000)
	audio.data = samples
	_check(audio.save_to_wav(audio_path) == OK, "外部の演出音声を用意する")

	var editor := Editor.new()
	editor.initial_data = Loader.load_json(CITY)
	root.add_child(editor)
	editor.doc.get_base("workshop_city").maps.default = map_path
	editor.doc.data.persons[0].leader_motion = rig_path
	var troop: Dictionary = unit_defs.soldier.duplicate(true)
	troop.merge({"name": "水路の番兵", "hp": 127, "atk": 42, "motion": troop_path}, true)
	editor.doc.data.unit_defs = {TROOP_ID: troop}
	editor.doc.data.persons[0].troop = TROOP_ID
	editor.doc.data.battle_skills = {"canal_spear": Skill.spear("水路の槍")}
	editor.doc.data.persons[0].battle_skill = "canal_spear"
	var tracks: Array = editor.doc.data.events[0].nodes[0].shot.tracks
	tracks[1].source = rig_path
	tracks[4].source = audio_path
	var expected_builtin: String = editor.doc.data.map_image
	if not _check(_press(editor, "作品を書き出す…"), "制作画面から作品の書き出しを選ぶ"):
		_finish()
		return
	var chooser := _last_dialog(editor)
	if not _check(chooser != null, "書き出し先を選ぶ窓が開く"):
		_finish()
		return
	chooser.dir_selected.emit(move_from)
	var exported := _only_folder(move_from)
	if not _check(not exported.is_empty() and FileAccess.file_exists(exported.path_join(SCENARIO)),
			"新しいフォルダーにシナリオと素材を書き出す"):
		_finish()
		return
	_check(editor.doc.data.persons[0].leader_motion == rig_path, "書き出しても元のシナリオの参照は変わらない")
	_check(editor.doc.export_portable(exported) != OK and FileAccess.file_exists(exported.path_join(SCENARIO)),
		"既存のフォルダーを上書きしない")

	var received := move_to.path_join("別の場所に移した作品")
	_check(DirAccess.rename_absolute(exported, received) == OK
		and DirAccess.rename_absolute(source, _folder.path_join("offline")) == OK
		and not FileAccess.file_exists(map_path) and not FileAccess.file_exists(rig_path)
		and not FileAccess.file_exists(troop_path),
		"書き出し先を移動し、元の地図と動きを読めなくする")
	editor.queue_free()
	await process_frame
	if "--keep" in OS.get_cmdline_user_args():
		print("作品の移動先：" + received)
	else:
		await _open_and_play(received, expected_builtin)
	_finish()


# 移したシナリオから素材を開き、通常の戦闘へ出撃する。
func _open_and_play(received: String, expected_builtin: String) -> void:
	if not _check(change_scene_to_file("res://scenes/strategy.tscn") == OK, "受け取り側で通常のタイトルを開く"):
		return
	await scene_changed
	var game := current_scene
	game.set_process(false)
	if not _check(_press(game, "戦略地図を作る"), "タイトルから受け取った作品を開く編集画面へ進む"):
		return
	var editor: Control = game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), "別の編集画面からシナリオを開く"):
		return
	var chooser := _last_dialog(editor)
	if chooser == null:
		_check(false, "シナリオを開く窓が表示される")
		return
	var path := received.path_join(SCENARIO)
	chooser.file_selected.emit(path)
	if not _check(editor._path == path, "移動先のシナリオを読める"):
		return
	var data: Dictionary = editor.doc.data
	var motion: String = data.persons[0].leader_motion
	var troop: Dictionary = data.unit_defs[TROOP_ID]
	var troop_rig := Rig.load_file(troop.motion)
	_check(troop.motion != motion and troop.motion.begins_with(received + "/assets/")
		and troop_rig.get("name") == RIG_TITLE
		and Rig.read_image(troop.motion, troop_rig.parts[0].image_far) != null,
		"配下専用の動きと画像も、別の素材として移動先から読める")
	var external_map: String = editor.doc.get_base("workshop_city").maps.default
	_check(motion.begins_with(received + "/assets/") and external_map.begins_with(received + "/assets/")
		and data.events[0].nodes[0].shot.tracks[1].source == motion, "地図・隊長・立ち絵が移動先の同じ素材を指す")
	_check(data.map_image == expected_builtin and data.battle_skills.canal_spear.name == "水路の槍",
		"同梱の背景と、内蔵された技の参照を保つ")
	var rig := Rig.load_file(motion)
	if not _check(rig.get("name") == RIG_TITLE, "移動先から動きのデータを読める"):
		return
	var missing := Rig.image_path(motion, rig.parts[0].image)
	var moved_aside := missing + ".offline"
	if DirAccess.rename_absolute(missing, moved_aside) == OK:
		var check_missing := Editor.Document.new()
		_check(check_missing.open(path) != OK and check_missing.problem.contains("部品が見つかりません"),
			"同梱した動きの画像が不足した場合は、開くときに案内する")
		DirAccess.rename_absolute(moved_aside, missing)
	else:
		_check(false, "不足した画像に対する確認の準備")
	var front := Rig.read_image(motion, rig.parts[0].image)
	var back := Rig.read_image(motion, rig.parts[0].image_far)
	_check(front != null and back != null and front.get_image().get_pixel(0, 0).is_equal_approx(Color.RED)
		and back.get_image().get_pixel(0, 0).is_equal_approx(Color.BLUE), "同名の手前と奥のPNGを区別して同梱する")
	_check(editor.doc.save(path) == OK and not FileAccess.get_file_as_string(path).contains(received),
		"移動先で保存し直しても移動可能な参照を保つ")

	if not _check(_press(editor, "試遊") and game._workshop_scenario.name == data.name,
			"試遊から通常の勢力選択へ戻る"):
		return
	var blue := ""
	for faction: Dictionary in data.factions:
		if faction.id == "blue":
			blue = String(faction.name)
			break
	if not _check(_press(game, blue + "　（", true), "タイトルで勢力を選び、新しい戦略ゲームを始める"):
		return
	var presentation: Control = game._story_view
	if presentation != null:
		presentation._process(0.6)
		var sound: AudioStreamPlayer = presentation._canvas._playing.get("rain")
		_check(sound != null and sound.playing and is_equal_approx(sound.stream.get_length(), 1.5),
			"実際の会話前の演出が、移動先の作品に含まれる外部音声を再生する")
		presentation._advance()
		presentation._advance()
		presentation._footer.get_child(1).pressed.emit()
		presentation._footer.get_child(1).pressed.emit()
	else:
		_check(false, "会話前の演出を開く")
	var bridge := root.get_node("Bridge")
	var slot := int(Time.get_ticks_usec())
	if not _check(bridge.save_game(slot) and bridge.load_game(slot),
			"受け取った作品のプレイを保存し、セーブから読み直す"):
		DirAccess.remove_absolute(bridge.save_path(slot))
		return
	DirAccess.remove_absolute(bridge.save_path(slot))
	game.core = bridge.core
	var core = game.core
	_check(core.persons.pilot.troop == TROOP_ID and core.scenario.unit_defs[TROOP_ID].hp == 127,
		"進行のセーブにも、人材の配属と独自兵種の能力が残る")
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	game._fight(attack, stage)
	await scene_changed
	bridge.battle_request.clear()
	bridge.core = null
	current_scene.paused = true
	var sim = current_scene.sim
	var captain_type: int = sim.utype[sim.squad_leader[0]]
	_check(sim.map.name == MAP_TITLE and sim.motion_rigs[captain_type].data.name == RIG_TITLE
		and sim.types[captain_type].has("fixed_strike"), "通常戦闘が同梱の地図・隊長の動き・技を使う")
	var troop_type: int = sim.type_ids.find(TROOP_ID)
	var members: PackedInt32Array = sim.squad_members[0]
	var squad_has_custom := false
	for member: int in members:
		if sim.utype[member] == troop_type and is_equal_approx(sim.hp[member], 127.0):
			squad_has_custom = true
	_check(squad_has_custom and sim.types[troop_type].atk == 42
		and sim.motion_rigs[troop_type].data.name == RIG_TITLE,
		"通常戦闘で配下として出撃し、独自の体力・攻撃・動きを使う")


# 作業窓のボタンとファイル選択の通知を通常の経路で呼ぶ。
func _press(parent: Node, title: String, prefix := false) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text.begins_with(title) if prefix else button.text == title:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title, prefix)


func _last_dialog(parent: Node) -> FileDialog:
	for child in parent.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			return child
	return null


func _only_folder(path: String) -> String:
	var directories := DirAccess.get_directories_at(path)
	return path.path_join(directories[0]) if directories.size() == 1 else ""


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


# 試験が自分で作った領域だけを片付ける。
func _cleanup(path: String) -> void:
	for child: String in DirAccess.get_directories_at(path):
		_cleanup(path.path_join(child))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _finish() -> void:
	if not _folder.is_empty() and "--keep" not in OS.get_cmdline_user_args():
		_cleanup(_folder)
	print("作品の持ち運び　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
