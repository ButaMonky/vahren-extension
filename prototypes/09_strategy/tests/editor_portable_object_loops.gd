# 作った物を通常の地図として書き出し、元の素材がない場所で開き直す。
extends "res://tests/editor_shared_frame_clip.gd"

const Map := preload("res://scripts/battle_map.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")
const TARGET := Vector2i(12, 11)
var _home := ProjectSettings.globalize_path("user://map-loop-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
var _game: Node
var _producer_only := false


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("receive="):
			_home = arg.trim_prefix("receive=")
			await _open_received()
			if is_instance_valid(_game): _game.free()
			await _finish()
			return
		if arg.begins_with("send="):
			_home = arg.trim_prefix("send=")
			_producer_only = true
			if DirAccess.dir_exists_absolute(_home):
				_check("作成先は新しい専用フォルダーを選ぶ", false)
				await _finish()
				return
	if _prepare():
		var art := Library.load_world(world)
		art.anims[_sequence].durations_ms = [80, 190, 470]
		art.anims[_sequence].tags = {"湯気": [1, 2]}
		art.objects[_first_object].anim_tag = "湯気"
		art.objects[_second_object].merge({"anim": _sheet, "height": 4,
			"block": {"top": "#8866bb", "side": "#553366"}}, true)
		_check("物を作るで使う時間・区間を設定済みの素材を用意", Tiles._write(world, art).is_empty())
		await _map_journey()
	if is_instance_valid(_game):
		_game.free()
	if not _producer_only: _clear_own_files(_home)
	await _finish()


func _map_journey() -> void:
	var written := _home.path_join("作者")
	var moved := _home.path_join("移した地図")
	var work := _home.path_join("開き直す作業")
	DirAccess.make_dir_recursive_absolute(written)
	DirAccess.make_dir_recursive_absolute(work)
	ed = EditorScene.instantiate()
	root.add_child(ed)
	await _settle()
	ed.replace_map(Map.blank_dict(24, 22), false)
	ed.set_mode("object")
	_check("配置道具で時間・区間付きの物を置ける", ed.place_object(_first_object, TARGET))
	_check("箱の物にもコマ素材を割り当てて配置", ed.place_object(_second_object, Vector2i(17, 12)))
	var authored_path := written.path_join("合図の旗.json")
	if not ed._export_map(authored_path):
		_check("通常のゲーム用書き出しでコマ素材も添える", false)
		return
	var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(authored_path))
	_check("通常のゲーム用書き出しでPNGと区間を保存", baked.has(ObjectLoops.FIELD)
		and not baked.has(ObjectLoops.ORIGIN) and baked.object_loop_assets.objects[_first_object].definition.anim_tag == "湯気")
	_check("作品の検査で地図を受け付ける", ScenarioAssets.new().replacement_problem("map", authored_path).is_empty())
	ed.replace_map(Map.blank_dict(24, 22), false)
	_clear_own_files(folder)
	Clips.invalidate()
	ed.reload_library()
	var moved_path := moved.path_join(authored_path.get_file())
	if DirAccess.rename_absolute(written, moved) != OK or ed._read_tab(moved_path, false) < 0:
		_check("元の画像がない別フォルダーの地図を開ける", false)
		return
	_check("元の素材がなくても移した地図の物とコマを読める", not Library.load_objects().has(_first_object)
		and Library.load_anim(_sequence).is_empty() and ed.map.objects.size() == 2
		and ed.map.object_loop_clips.has(_sequence) and ed.map.object_loop_issues.is_empty())
	var area := work.path_join("続き.work.json")
	if not ed._save(area) or ed._read_tab(area, false) < 0:
		_check("別フォルダーに作業保存して再開できる", false)
		return
	_check("別フォルダーへ作業保存して開き直してもコマと区間を保持", ed.map.object_loop_clips.has(_sequence)
		and ed.map.object_loop_issues.is_empty() and ed.map.objects[0].def.anim_tag == "湯気")
	var second := work.path_join("もう一つ.json")
	_check("開き直した作業を別のゲーム用地図に再書き出し", ed._export_map(second))
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(second))
	var loose := second.get_base_dir().path_join(String(stored.object_loop_assets.clips[_sequence].sheet).trim_prefix("./"))
	_check("欠落時は明示名で案内し、既存ゲーム用ファイルを残す", _check_missing(ed, second, loose))
	_check("別タブを閉じて戻っても同梱の物と画像が残る", ed.map.objects.size() == 2
		and ed.map.object_loop_clips.has(_sequence) and not ed.map.object_loop_clips[_sequence].is_empty())
	await _recover_backup(work)
	var playable := _pack_project(second)
	_check("戦略作品の書き出しと移設で同梱地図を開く", not playable.is_empty())
	if playable.is_empty(): return
	if _producer_only:
		var receipt := {"sequence": _sequence, "sheet": _sheet, "first": _first_object, "second": _second_object}
		_check("別の起動で検査する地図と作品を引き渡す", _write_json(_home.path_join("試験.json"), receipt) == OK)
	else:
		await _view_journey(second, playable)


func _check_missing(editor: Node, path: String, image: String) -> bool:
	var original := FileAccess.get_file_as_bytes(path)
	if DirAccess.rename_absolute(image, image + ".old") != OK:
		return false
	var opened: int = editor._read_tab(path, true)
	var notice: String = editor._notice
	var can_export: bool = editor._export_map(path)
	DirAccess.rename_absolute(image + ".old", image)
	if opened >= 0:
		editor.close_tab(opened, true)
	return opened >= 0 and notice.contains(_first_object) and notice.contains(_sequence) \
		and not can_export and original == FileAccess.get_file_as_bytes(path)


func _recover_backup(work: String) -> void:
	var directory := work.path_join("自動保存")
	DirAccess.make_dir_recursive_absolute(directory)
	ed.autosave.directory = directory
	var prefix := String(ed.docs[ed.doc_i].autosave_id) + "-"
	ed.dirty = true
	ed.autosave.capture()
	while ed.autosave.worker != null:
		await process_frame
	var backups := Array(DirAccess.get_files_at(directory)).filter(func(file: String) -> bool:
		return file.begins_with(prefix) and file.ends_with(".work.json"))
	if backups.is_empty() or ed._read_tab(directory.path_join(backups[0]), true) < 0:
		_check("自動保存から同梱した物を復元できる", false)
		return
	_check("自動保存から開くと別の場所のPNGと区間が残る", ed.map.objects.size() == 2
		and ed.map.object_loop_issues.is_empty() and not ed.map.object_loop_clips.get(_sequence, {}).is_empty())



# 作者のプロファイルと異なる起動からも、新しいフォルダーの地図・作品だけを開ける。
func _open_received() -> void:
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(_home.path_join("試験.json")))
	if not receipt is Dictionary:
		_check("移設した地図の目録を開く", false)
		return
	_sequence = receipt.sequence
	_sheet = receipt.sheet
	_first_object = receipt.first
	_second_object = receipt.second
	var path := _home.path_join("開き直す作業/もう一つ.json")
	var playable := _read_project(_home.path_join("移した作品"))
	var ready := not playable.is_empty() and not Library.load_objects().has(_first_object) and Library.load_anim(_sequence).is_empty()
	_check("別プロファイルで元画像なしの単体地図と戦略作品を開く", ready)
	if not ready: return
	ed = EditorScene.instantiate()
	root.add_child(ed)
	await _settle()
	await _view_journey(path, playable)


func _pack_project(path: String) -> String:
	var story: Dictionary = preload("res://scripts/data_loader.gd").load_json("res://data/strategy/city_workshop.json")
	story.bases[0].maps.default = path
	var author := _home.path_join("作者の作品")
	var moved := _home.path_join("移した作品")
	var assets := ScenarioAssets.new()
	if assets.export_folder(author, story, _write_json) != OK or DirAccess.rename_absolute(author, moved) != OK:
		print(assets.problem)
		return ""
	return _read_project(moved)


func _read_project(path: String) -> String:
	var model: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.path_join(ScenarioAssets.FILE_NAME)))
	if not model is Dictionary:
		return ""
	var assets := ScenarioAssets.new()
	assets.resolve(model, path, false, true)
	if not assets.problem.is_empty():
		print(assets.problem)
		return ""
	var stage: String = model.bases[0].maps.default
	return stage if stage.get_base_dir() == path.path_join("assets") else ""


func _write_json(path: String, model: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(model))
	var reason := file.get_error()
	file.close()
	return reason


func _view_journey(path: String, battle_path: String) -> void:
	if ed._read_tab(path, false) < 0:
		_check("再書き出しした地図を表示する", false)
		return
	ed.set_mode("object")
	ed.split_view.set_enabled(true)
	var notice := "書き出し先：" + "長いフォルダー名/".repeat(32) + "合図の旗.json"
	ed._message(notice)
	await _settle()
	var visible_area := root.get_visible_rect()
	_check("長い通知の全文を確認でき、真上と斜めの両画面が表示範囲に収まる",
		ed._status.tooltip_text == notice and ed._status.mouse_filter != Control.MOUSE_FILTER_IGNORE
		and visible_area.encloses(ed.split_view.area("top")) and visible_area.encloses(ed.split_view.area("iso")))
	_check("別の場所の地図を真上と斜めへ開ける", ed.split_view.pane("top").is_visible_in_tree()
		and ed.split_view.pane("iso").is_visible_in_tree())
	if DisplayServer.get_name() != "headless":
		await _split_pixels()
	ed.free()
	ed = null
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": battle_path, "_seed": 527, "squads": [
		{"team": 0, "leader": "soldier", "x": 2.5, "y": 2.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 20.5, "y": 19.5, "facing": [-1, 0], "troops": [], "hold": true},
	]}}
	_game = load("res://scenes/main.tscn").instantiate()
	root.add_child(_game)
	_game.paused = true
	bridge.battle_request.clear()
	await _settle()
	_check("通常戦闘で移した作品の地図とコマ素材をロード", _game.sim != null
		and _game.sim.map.object_loop_clips.has(_sequence) and _game.sim.map.objects[0].id == _first_object)
	_check("通常戦闘で箱の仮の描画と配置した箱のコマを準備", _game.view.batch_has_all_objects()
		and _game.view.ob_key(_game.sim.map.objects[1]).begins_with("@anim/" + _sheet + "/"))
	if DisplayServer.get_name() != "headless":
		await _battle_pixels()

func _split_pixels() -> void:
	ed.set_process(false)
	var split = ed.split_view
	split.activate_kind("top")
	ed.look_at_cell(Vector2(TARGET) + Vector2.ONE * 0.5)
	ed.camera.force_update_scroll()
	split.sync()
	var uses := [split.pane("top"), split.pane("iso")]
	var probes: Array[Vector2] = []
	for pane in uses:
		probes.append(pane.global_position + pane.project_ground(Vector2(TARGET) + Vector2.ONE * 0.5))
	var early := _sample_time(0.04)
	var timings := [early, early + 0.23, early + 0.66]
	var frames: Array[Image] = []
	for t: float in timings:
		ed.view.anim_time = t
		split.sync()
		await RenderingServer.frame_post_draw
		frames.append(root.get_texture().get_image())
	for i in uses.size():
		var title: String = "真上" if i == 0 else "斜め"
		_check(title + "で指定区間の先頭→長いコマ→先頭を実画素で確認",
			_has_color(frames[0], probes[i], COLORS[1]) and _has_color(frames[1], probes[i], COLORS[2])
			and _has_color(frames[2], probes[i], COLORS[1]) and not _has_color(frames[1], probes[i], COLORS[0]))
	var capture := OS.get_environment("VAHREN_OBJECT_LOOP_CAPTURE")
	if not capture.is_empty():
		_check("見開きの実画面を記録", frames[1].save_png(capture) == OK)
	ed.set_process(true)


func _sample_time(part_of_loop: float) -> float:
	var phase := float((TARGET.x * 7 + TARGET.y * 13) % 17) * 0.137
	return fposmod(-phase, 0.66) + part_of_loop


func _has_color(image: Image, point: Vector2, color: Color) -> bool:
	var around := Rect2i(Vector2i(point) - Vector2i(20, 24), Vector2i(41, 42))
	var bounds := around.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - color.r) < 0.04 and absf(pixel.g - color.g) < 0.04 and absf(pixel.b - color.b) < 0.04:
				return true
	return false


func _battle_pixels() -> void:
	var view = _game.view
	_game.set_process(false)
	_game.camera.position = view.world(TARGET.x + 0.5, TARGET.y + 0.5, _game.sim.map.h_at(TARGET))
	_game.camera.force_update_scroll()
	await _settle()
	var probe: Vector2 = view.get_global_transform_with_canvas() * _game.camera.position
	var color_checks: Array[bool] = []
	for t: float in [_sample_time(0.04), _sample_time(0.27)]:
		view.anim_time = t
		view.advance(0.0)
		await RenderingServer.frame_post_draw
		var color: Color = COLORS[1 + color_checks.size()]
		color_checks.append(_has_color(root.get_texture().get_image(), probe, color))
	_check("通常の戦闘画面にも移設先の指示区間を二コマ実画素で描く", color_checks == [true, true])


func _clear_own_files(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir: String in DirAccess.get_directories_at(path):
		_clear_own_files(path.path_join(dir))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _finish() -> void:
	if is_instance_valid(ed):
		ed.free()
	_clear_own_files(folder)
	print("地図の物のコマ素材：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))