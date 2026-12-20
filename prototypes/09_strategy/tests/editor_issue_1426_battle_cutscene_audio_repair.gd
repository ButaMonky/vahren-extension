extends "res://tests/editor_issue_1137_map_asset_repair.gd"

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const REPAIRED_RATE := 16000
const REPAIRED_PCM := 1234


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://map-audio-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var path := _folder.path_join("field.json")
	var bad := _folder.path_join("共用.wav")
	var good := _folder.path_join("正常.wav")
	var replacement := _folder.path_join("交換.wav")
	_write(bad, "not a WAV")
	_check(_save_audio(good, 8000) == OK and _save_audio(replacement, 12000) == OK, "正常な2種類のWAVを用意する")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmicks = ["canal_warning"]
	map.gimmick_scripts = {"canal_warning": {"start": {"type": "time", "t": 0.0}, "tracks": [
		{"type": "cutscene", "shot": {"duration": 1.0, "tracks": [
			_audio_track("alarm", "./共用.wav"), _audio_track("other_audio", "./正常.wav"),
		]}},
	]}}
	_write(path, JSON.stringify(map))
	var map_hash := FileAccess.get_sha256(path)
	var bad_hash := FileAccess.get_sha256(bad)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var east: Dictionary = editor.doc.data.bases[0]
	var west: Dictionary = editor.doc.data.bases[1]
	east.name = "同名の門"
	west.name = east.name
	east.maps.default = path
	west.maps.default = path
	editor.doc.data.events[0].start = "siege"
	var out := _folder.path_join("package")
	_check(editor.doc.export_portable(out) != OK and "読めません" in editor.doc.problem, "壊れたまま配布に進めない")
	_check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く")
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var rows := _audio_rows(list)
	if _check(rows.size() == 2, "両拠点の壊れた音の帯を検出する"):
		var first: Dictionary = list.get_item_metadata(rows[0])
		var second: Dictionary = list.get_item_metadata(rows[1])
		_check(first.id != second.id and "読めません" in first.message and "共用.wav" in first.message,
			"拠点IDと音源名を保ち、欠落と読込失敗を区別する")
		await _replace(editor, list, rows[0], replacement, false)
		_check(east.maps.default != path and west.maps.default == path, "選んだ拠点の地図だけを差し替える")
		_check(FileAccess.get_sha256(path) == map_hash and FileAccess.get_sha256(bad) == bad_hash,
			"元の地図と壊れた音源を上書きしない")
		var partial: Dictionary = Loader.load_json(east.maps.default)
		var tracks := _audio_tracks(partial)
		_check(tracks[0].source == replacement and tracks[1].source == good, "同じ地図の正常な帯の参照を保持する")
		_check(editor.doc.export_portable(out) != OK, "共有先が壊れている間は配布を止める")
		rows = _audio_rows(list)
		if _check(rows.size() == 1 and list.get_item_metadata(rows[0]).id == second.id, "残りの拠点だけを再検出する"):
			await _replace(editor, list, rows[0], replacement, false)
			_check(_audio_rows(list).is_empty(), "両拠点を修復したら一覧から消える")
			await _verify_audio_package(editor.doc, out, good, replacement)
	editor.free()
	print("戦場の埋め込み音源の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _verify_audio_package(doc, out: String, good: String, replacement: String) -> void:
	var saved := _folder.path_join("fixed.json")
	var reopened := Document.new()
	_check(doc.save(saved) == OK and reopened.open(saved) == OK, "修復した通常作品を厳格に読込む")
	if not _check(reopened.export_portable(out) == OK, "修復版を素材付きで書き出す"):
		print(reopened.problem)
		return
	var moved := _folder.path_join("moved")
	_check(DirAccess.rename_absolute(out, moved) == OK
		and DirAccess.rename_absolute(good, good + ".offline") == OK
		and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK, "配布先を移設して元の正常音源を隠す")
	var portable := Document.new()
	var manifest := moved.path_join("シナリオ.json")
	if not _check(portable.open(manifest) == OK, "移設先だけで配布作品を厳格に読込む"):
		print(portable.problem)
		return
	var map_path: String = portable.data.bases[0].maps.default
	var loaded := Loader.load_all({"map": map_path})
	var tracks := _audio_tracks(loaded.map)
	var fixed := Canvas.load_audio(tracks[0].source) as AudioStreamWAV
	var other := Canvas.load_audio(tracks[1].source) as AudioStreamWAV
	_check(String(tracks[0].source).begins_with(moved + "/") and fixed != null and fixed.mix_rate == 12000,
		"通常戦闘の地図読込と演出音源読込で修復音を移設先から開く")
	_check(String(tracks[1].source).begins_with(moved + "/") and other != null and other.mix_rate == 8000,
		"同じ地図の正常な帯も移設先から開く")
	var broken: String = String(tracks[0].source).simplify_path()
	if not _check(broken.begins_with(moved + "/assets/") and FileAccess.file_exists(broken)
			and broken != String(tracks[1].source).simplify_path(), "試験用配布先の別の帯のWAVだけを壊す"):
		return
	var expected: Array[String] = []
	for base: Dictionary in portable.data.bases.slice(0, 2):
		var loaded_map: Dictionary = Loader.load_all({"map": base.maps.default}).map
		if String(_audio_tracks(loaded_map)[0].source).simplify_path() == broken:
			expected.append(base.id)
	if not _check("workshop_city" in expected, "出撃先も試験用配布先の破損対象WAVを参照している"):
		return
	# RIFFとfmtは正常なまま、PCM本体だけを途中で切る。
	var original_bytes := FileAccess.get_file_as_bytes(broken)
	var damaged_bytes := original_bytes.slice(0, 12044)
	var damage := FileAccess.open(broken, FileAccess.WRITE)
	if not _check(original_bytes.size() == 24044 and damage != null, "正常なWAVのPCM本体を切断できる"):
		return
	damage.store_buffer(damaged_bytes)
	damage.close()
	var damaged := Document.new()
	_check(damaged.open(manifest) != OK and "読めません" in damaged.problem,
		"配布後に壊された音源を厳格読込で拒む")
	await _repair_and_republish(manifest, moved, broken, expected, FileAccess.get_sha256(tracks[1].source), damaged_bytes)


# 配布後の受け手が、作者の修復画面を使って同じ作品を再度配布する。
func _repair_and_republish(manifest: String, old_package: String, broken: String, expected: Array[String], good_sha: String, damaged_bytes: PackedByteArray) -> void:
	var replacement := _folder.path_join("再修復.wav")
	if not _check(_save_audio(replacement, REPAIRED_RATE, REPAIRED_PCM) == OK, "再修復用に異なるPCMのWAVを作る"):
		return
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	editor._load(manifest)
	await process_frame
	var saved := _folder.path_join("再修復済み.json")
	var verified := Document.new()
	var can_publish := false
	if _check(editor.doc.repairing_assets, "配布作品を作者画面の修復用読込で開ける"):
		var before: Array = Inspector.inspect(editor.doc.data, editor.doc._portable_root)
		var found := _audio_issues(before)
		var bases: Array = found.map(func(row: Dictionary) -> String: return row.id)
		bases.sort()
		expected.sort()
		if _check(bases == expected, "通常の作品検査で破損WAVを使う拠点をすべて発見する"):
			for remaining in range(expected.size(), 0, -1):
				if not await _repair_packaged_audio(editor, replacement):
					break
				var current := _audio_issues(Inspector.inspect(editor.doc.data, editor.doc._portable_root))
				if not _check(current.size() == remaining - 1, "再検査で直した拠点の行だけが消える"):
					break
			can_publish = _check(editor.doc.asset_issues().is_empty() and editor.doc.save(saved) == OK
				and verified.open(saved) == OK and FileAccess.get_file_as_bytes(broken) == damaged_bytes,
				"別名保存を通常読込し、破損した元のWAVを上書きしていない")
	editor.queue_free()
	await process_frame
	if not can_publish:
		return
	var out := _folder.path_join("再配布")
	var moved := _folder.path_join("再配布の移設先")
	if not _check(verified.export_portable(out) == OK and DirAccess.rename_absolute(out, moved) == OK
			and DirAccess.rename_absolute(old_package, old_package + ".offline") == OK
			and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK,
			"再配布を移設し、旧配布版と差し替え元のWAVを外す"):
		return
	if _check(verified.open(moved.path_join("シナリオ.json")) == OK, "旧配布版のない環境で再配布した作品を通常読込する"):
		await _play_battle_audio(verified.data, moved, replacement + ".offline", good_sha)


# 破損版を開いた時点の一覧から、対象の行を通常の素材修復窓へ渡す。
func _repair_packaged_audio(editor: Control, replacement: String) -> bool:
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		var window := list.get_window()
		if not window.visible:
			continue
		var rows := _audio_rows(list)
		if rows.is_empty():
			continue
		await _replace(editor, list, rows[0], replacement, false)
		if is_instance_valid(window):
			window.hide()
		if not editor.doc.asset_issues().is_empty():
			editor._inspect_project()
			await process_frame
		return true
	return _check(false, "修復一覧から音の帯を開く")


# 他種の指摘を、同梱した戦場音の件数に混ぜない。
func _audio_issues(issues: Array) -> Array:
	return issues.filter(func(issue: Dictionary) -> bool:
		return issue.get("route") == "repair_embedded" and issue.get("kind") == "audio")


# 移設先の通常出撃から、戦場演出で使われる音声の再生状態とPCMを観測する。
func _play_battle_audio(data: Dictionary, package: String, replacement: String, good_sha: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	if not _check(change_scene_to_file(STRATEGY_SCENE) == OK, "再配布した作品を戦略画面で開く"):
		return
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null, "戦略画面が開く"):
		return
	game._workshop_scenario = data
	game._start_new("blue")
	if not _check(_press_visible(game._story_view, "戦略地図へ"), "章から戦略地図の出撃待ちへ進む"):
		return
	var attack: Dictionary = game.core.make_attack(["pilot"], "workshop_city")
	attack.seed = 3987
	game._open_battle_dialog(attack, "attack")
	if not _check(_press_visible(game.dialog, "戦う（戦闘画面へ）"), "修復した拠点の通常戦闘を選ぶ"):
		return
	var battle := await _wait_scene(BATTLE_SCENE)
	if not _check(battle != null and String(bridge.battle_request.stage.map).begins_with(package + "/"),
			"通常戦闘は再配布先の戦場を開く"):
		return
	battle.set_process(false)
	var canvas: Control
	for step in 15:
		battle._process(battle.sim.dt)
		canvas = battle.gimmick_view._cutscene
		if canvas != null and canvas._playing.has("alarm") and canvas._playing.has("other_audio"):
			break
	if not _check(canvas != null and canvas._playing.has("alarm") and canvas._playing.has("other_audio"),
			"実際の戦場演出で二つの音声帯を再生する"):
		return
	var alarm: AudioStreamPlayer = canvas._playing.alarm
	var other: AudioStreamPlayer = canvas._playing.other_audio
	var repaired := alarm.stream as AudioStreamWAV
	var unaffected := other.stream as AudioStreamWAV
	var source: String = canvas.shot.tracks[0].source
	_check(alarm.playing and repaired != null and repaired.mix_rate == REPAIRED_RATE
		and repaired.data.decode_s16(0) == REPAIRED_PCM and source.begins_with(package + "/")
		and FileAccess.get_sha256(source) == FileAccess.get_sha256(replacement),
		"再配布先に同梱された差し替えWAVのPCMで音声が再生状態になる")
	var other_source: String = canvas.shot.tracks[1].source
	_check(other.playing and unaffected != null and unaffected.mix_rate == 8000
		and other_source.begins_with(package + "/") and not good_sha.is_empty()
		and FileAccess.get_sha256(other_source) == good_sha,
		"同じ演出で正常だった別の音声帯も同梱版から同じ内容で再生する")


# 通常の遷移を待ち、遷移できない試験は有限時間で失敗させる。
func _wait_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 8000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene


# 表示されている通常の操作ボタンを押す。
func _press_visible(panel: Node, caption: String) -> bool:
	if panel != null:
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.text == caption and button.is_visible_in_tree() and not button.disabled:
				button.pressed.emit()
				return true
	return false


func _audio_tracks(map: Dictionary) -> Array:
	return map.gimmick_scripts.canal_warning.tracks[0].shot.tracks


func _audio_track(id: String, path: String) -> Dictionary:
	return {"id": id, "kind": "audio", "source": path, "start": 0.0, "end": 1.0}


func _audio_rows(list: ItemList) -> Array[int]:
	var found: Array[int] = []
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.route == "repair_embedded" and issue.get("kind") == "audio":
			found.append(i)
	return found


func _save_audio(path: String, rate: int, sample := 0) -> Error:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	var data := PackedByteArray()
	data.resize(rate * 2)
	if sample != 0:
		for frame in rate:
			data.encode_s16(frame * 2, sample if frame % 12 < 6 else -sample)
	wav.data = data
	return wav.save_to_wav(path)
