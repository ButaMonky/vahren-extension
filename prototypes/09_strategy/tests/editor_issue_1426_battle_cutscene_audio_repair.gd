extends "res://tests/editor_issue_1137_map_asset_repair.gd"

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")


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
			_verify_audio_package(editor.doc, out, good, replacement)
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
	_write(tracks[0].source, "damaged after packaging")
	var damaged := Document.new()
	_check(damaged.open(manifest) != OK and "読めません" in damaged.problem,
		"配布後に壊された音源を厳格読込で拒む")
	var editing := Document.new()
	_check(editing.open_for_editing(manifest) == OK and editing.repairing_assets and not editing.asset_issues().is_empty(),
		"同じ配布作品は編集用読込で修復を続けられる")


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


func _save_audio(path: String, rate: int) -> Error:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	var data := PackedByteArray()
	data.resize(rate * 2)
	wav.data = data
	return wav.save_to_wav(path)
