# 通常のクイックセーブを別プロフィールへ持ち運び、作品の素材と進行を別々に確認する。
extends "res://tests/editor_harbor_lantern_intro.gd"

const EAST := "workshop_east"
const PRIVATE_MAP := "res://data/maps/st_field.json"
const MAP_IMAGE := "res://data/strategy/world.png"
const SAVES := {"出撃待ち": "waiting.json", "戦闘結果": "result.json"}

var _seen_saves: Array[String] = []


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_folder = OS.get_temp_dir().path_join("v415-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		await _audit()
	else:
		var parts := args[0].split("=", true, 1)
		_folder = Marshalls.base64_to_utf8(parts[1])
		var profile := _folder.path_join(parts[0])
		var user_path := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
		if _check(user_path.begins_with(profile.to_lower() + "/") and not FileAccess.file_exists(_bridge.save_path(0)),
				parts[0] + "の独立プロフィールと空のクイックセーブ枠"):
			_bridge.settings["auto_battle_default"] = false
			if parts[0] == "A":
				await _record_saves()
			else:
				await _load_moved_saves()
		_bridge.core = null
		_bridge.battle_request.clear()
		_bridge.battle_result.clear()
		await process_frame
		print("portable_profile_%s=%d,%d" % [parts[0], _passed, _failed])
		quit(int(_failed != 0))
		return
	print("セーブと作品の別プロフィール移設　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _audit() -> void:
	if not _check(DirAccess.make_dir_recursive_absolute(_folder.path_join("A")) == OK
			and DirAccess.make_dir_recursive_absolute(_folder.path_join("B")) == OK,
			"試験専用の二つのプロフィールを用意"):
		return
	if not _run_profile("A"):
		return
	var destination := _folder.path_join("new-parent")
	var old_path := _folder.path_join("received")
	var moved_path := destination.path_join("project")
	if not _check(DirAccess.make_dir_absolute(destination) == OK
			and DirAccess.rename_absolute(old_path, moved_path) == OK
			and not DirAccess.dir_exists_absolute(old_path)
			and not DirAccess.dir_exists_absolute(_folder.path_join("source")),
			"元の作者用試験コピーと受取先を外し、書き出した作品を別の親フォルダーへ移設"):
		return
	if _run_profile("B"):
		_remove_tree(_folder)
	else:
		print("診断用の試験フォルダー: " + _folder)


func _run_profile(name: String) -> bool:
	var profile := _folder.path_join(name)
	var old_environment := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		old_environment[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var output := []
	var result := OS.execute(OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://"),
		"--windowed", "--resolution", "1920x1080", "--fixed-fps", "60",
		"--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
		"--script", get_script().resource_path, "--", name + "=" + Marshalls.utf8_to_base64(_folder)], output, true)
	for key: String in old_environment:
		if String(old_environment[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, old_environment[key])
	var log := "".join(output)
	print(log.strip_edges())
	var count := RegEx.create_from_string("portable_profile_%s=(\\d+),0" % name).search(log)
	if not _check(result == 0 and count != null and not log.contains("SCRIPT ERROR") and not log.contains("\nERROR:"),
			"実画面の別プロセス " + name + " が正常終了"):
		print("診断用の試験フォルダー: " + _folder)
		return false
	_passed += int(count.get_string(1))
	return true


func _record_saves() -> void:
	for part in ["source/assets", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	var portrait := _folder.path_join("source/" + ART)
	var background := _folder.path_join("source/audit-world.png")
	var tactical := _folder.path_join("source/audit-field.json")
	if not _check(_copy(SOURCE.get_base_dir().path_join(ART), portrait)
			and _copy(MAP_IMAGE, background) and _copy(PRIVATE_MAP, tactical),
			"作者の一時作品に立ち絵、外部背景、外部の予備戦場を用意"):
		return
	var fixture: Dictionary = Loader.load_json(SOURCE)
	fixture.map_image = background
	_record(fixture.bases, EAST).maps.default = tactical
	var path := _folder.path_join("source/intro.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "試験用の作品を書ける"):
		return
	file.store_string(JSON.stringify(fixture, "  "))
	file.close()
	var received := await _make_portable(path, portrait)
	if received.is_empty() or not _prepare_work_fixture(received):
		return
	await _play_harbor(received, ["pilot", "escort"])
	_check(_seen_saves.size() == 2 and _results.size() == 1, "同一の通常試遊で二段階のF5を取り、結末まで到達")
	print("プロフィールAの実戦 " + str(_results))


func _harbor_reload(game: Node, label: String) -> Node:
	_prepare_portable_fixture(game)
	var image_visible: bool = game.map_picture.texture != null
	var reopened := await super._harbor_reload(game, label)
	if reopened != null and SAVES.has(label):
		var origin: String = ProjectSettings.globalize_path(_bridge.save_path(0))
		var copy := _folder.path_join(SAVES[label])
		if _check(image_visible and _asset_paths(reopened.core.scenario).all(FileAccess.file_exists),
				label + "のAタイトル再開では三素材があり、戦略背景も描画"):
			if _check(_copy(origin, copy) and FileAccess.get_sha256(copy) == FileAccess.get_sha256(origin),
					label + "の通常F5ファイルを変更せず記録"):
				_seen_saves.append(label)
		if label == "出撃待ち":
			await _capture_map("A-title-load")
	return reopened


func _prepare_work_fixture(path: String) -> bool:
	# 元の調査どおり、識別子のない旧世代の作品を用意してから試遊する。
	var data: Dictionary = Loader.load_json(path)
	data.erase("portable_work_id")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "識別子のない旧世代の作品を試験フォルダーに用意"):
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return true


func _prepare_portable_fixture(game: Node) -> void:
	# 元の調査の条件として、作品識別情報のない旧セーブを実F5で作る。
	game.core.portable_work = {}


func _load_moved_saves() -> void:
	var moved := _folder.path_join("new-parent/project")
	var project := HarborEditor.Document.new()
	if not _check(project.open(moved.path_join(SCENARIO_FILE)) == OK and not project.repairing_assets,
			"Bから移設後の作品を直接開くと、同梱素材を解決できる"):
		return
	var relocated := _asset_paths(project.data)
	if not _check(relocated.all(func(path: String) -> bool:
			return path.begins_with(moved + "/assets/") and FileAccess.file_exists(path)),
			"移した作品には背景、立ち絵、予備戦場が実在"):
		return
	for label: String in SAVES:
		var received := _folder.path_join(SAVES[label])
		var saved: Dictionary = Loader.load_json(received)
		var slot: String = ProjectSettings.globalize_path(_bridge.save_path(0))
		DirAccess.make_dir_recursive_absolute(slot.get_base_dir())
		if not _check(_copy(received, slot) and FileAccess.get_sha256(received) == FileAccess.get_sha256(slot),
				label + "のAのセーブをBへ同じバイト列で配置"):
			return
		var game := await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
				and game.core != null, label + "の移設セーブをBの通常タイトルから開ける"):
			return
		var snapshot := _harbor_state(game)
		_check(snapshot == _saved_state(saved), label + "の領有、人材の所属・残兵・経験値を維持")
		var stale := _asset_paths(game.core.scenario)
		_check(stale == _asset_paths(saved.scenario) and stale.size() == relocated.size()
				and stale.all(func(path: String) -> bool:
					return path.begins_with(_folder.path_join("received/assets/")) and not FileAccess.file_exists(path)),
				label + "の背景・立ち絵・予備戦場は元の絶対パスのまま欠落する現状を確認")
		_check(game.map_picture.texture == null
				and game.core.bases[EAST].maps.default == stale[2]
				and _record(saved.bases, EAST).maps.default == stale[2],
				label + "の画面で背景が消え、進行データ側の戦場も古い場所のまま")
		if label == "出撃待ち":
			await _capture_map("B-title-load")
			await _sortie_after_move(game, saved.story)
		else:
			_end_after_move(game, saved.story, snapshot)
		_bridge.battle_request.clear()
		_bridge.battle_result.clear()


func _sortie_after_move(game: Node, position: Dictionary) -> void:
	if not _check(game._story_view == null and game.core.story == position and position.get("waiting", false)
			and game.core.is_player_turn(), "移設後も出撃待ちと指定目標が同じ"):
		return
	_click(game.overlay, game.base_pos(HOME))
	await process_frame
	if not _check(_select_party(game.person_list, ["pilot", "escort"]) and _press(game, "出撃"),
			"移設後も戦略地図で船着場の人材を選び出撃"):
		return
	_click(game.overlay, game.base_pos(GATE))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "本体同梱の水門戦場を実際に開く"):
		return
	await scene_changed
	var sim = current_scene.sim
	_check(sim != null and sim.alive_count(0) > 0 and sim.alive_count(1) > 0
		and String(_bridge.battle_request.stage.map).ends_with("/town_workshop.json"),
		"移設セーブからの通常戦闘で両軍を配置できる（本体同梱戦場）")


func _end_after_move(game: Node, position: Dictionary, snapshot: Dictionary) -> void:
	var won := bool(position.get("battle_won", false))
	var story: Control = game._story_view
	if not _check(position.has("battle_won") and story != null and story.flow.current_id == ("won" if won else "lost")
			and not game.core.story.has("battle_won") and _press(story._footer, "閉じる"),
			"移設後も確定済みの戦闘結果を一度だけ分岐に渡す"):
		return
	story = game._story_view
	_check(story != null and game.core.story.event == ("harbor_open" if won else "harbor_return")
		and story.flow.current_id == "words" and _press(story._footer, "次へ") and _press(story._footer, "閉じる")
		and game._story_view == null and game.core.story.is_empty() and _harbor_state(game) == snapshot,
		"移設後も次章を読み終え、領有や経験値を二重に変えない")


func _capture_map(stem: String) -> void:
	var directory := OS.get_environment("VAHREN_PORTABLE_SAVE_CAPTURE")
	if directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(directory.path_join(stem + ".png")) == OK,
		"通常タイトルから再開した戦略画面を保存")


func _asset_paths(scenario: Dictionary) -> Array[String]:
	var cut: Dictionary = scenario.events[0].nodes[0].shot
	var portrait: Dictionary = cut.tracks.filter(func(track: Dictionary) -> bool:
		return track.kind == "portrait")[0]
	return [scenario.map_image, portrait.source, _record(scenario.bases, EAST).maps.default]


func _record(records: Array, id: String) -> Dictionary:
	for record: Dictionary in records:
		if record.id == id:
			return record
	return {}


func _saved_state(saved: Dictionary) -> Dictionary:
	var snapshot := {"owner": _record(saved.bases, GATE).owner, "player": saved.factions.filter(func(faction: Dictionary) -> bool: return faction.get("player", false))[0].id}
	for id: String in ["pilot", "escort", "keeper"]:
		var person := _record(saved.persons, id)
		if not person.is_empty():
			snapshot[id] = [person.base, person.faction, int(person.level), int(person.exp), int(person.troops)]
	return snapshot
