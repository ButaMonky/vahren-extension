# テキスト帯の声が壊れた作品を検査し、修復・移設後に台詞を再生する。
extends "res://tests/check_broken_cutscene_audio.gd"

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const PlayerCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://text-voice-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var broken := _folder.path_join("台詞.wav")
	var replacement := _folder.path_join("交換.wav")
	if _check(_save_wav(broken) and _save_wav(replacement), "正常なWAVを用意する"):
		await _exercise_voice(broken, replacement)
	_verify_battle_voice()
	_finish()


# 本文と帯の時刻を保ったまま声だけを修復する。
func _exercise_voice(broken: String, replacement: String) -> void:
	var text_track := {"id": "gate", "kind": "text", "title": "門番", "speaker": "門番", "layer": 1,
		"start": 0.1, "end": 0.85, "voice": broken, "properties": {"text": "門を守る<p>", "reveal_speed": 0.0}}
	var next_track := {"id": "next", "kind": "text", "layer": 1,
		"start": 0.85, "end": 1.0, "properties": {"text": "門が開いた", "reveal_speed": 0.0}}
	var data := _scenario({"gate_scene": _scene("門", [text_track, next_track])})
	_check(_audio_issues(Inspector.inspect(data)).is_empty(), "正常な声を指摘しない")
	if not _check(_save_bytes(broken, "not a WAV".to_utf8_buffer()), "声を同名のまま破損させる"):
		return
	var original := FileAccess.get_sha256(broken)
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var rows := _audio_issues(Inspector.inspect(editor.doc.data))
	var issue: Dictionary = rows[0] if rows.size() == 1 else {}
	_check(issue.get("track_path") == ["gate"] and issue.get("field") == "voice"
		and "台詞の声" in issue.get("message", "") and "読めません" in issue.get("message", ""),
		"破損したテキスト帯の声を検査で特定する")
	var output := _folder.path_join("配布")
	_check(editor.doc.export_portable(output) != OK and not DirAccess.dir_exists_absolute(output),
		"破損した声を含む配布を拒否する")
	if not issue.is_empty():
		var tracks: Array = editor.doc.data.events[0].nodes[0].shot.tracks
		var expected: Array = tracks.duplicate(true)
		expected[0].voice = replacement
		_check(not editor.doc.repair_asset(issue, broken), "破損した差し替え候補を拒否する")
		if await _repair_voice_from_inspection(editor, replacement):
			_check(tracks == expected and FileAccess.get_sha256(broken) == original,
				"声の参照だけが変わり、本文・クリック待ち・ほかの帯と元の音源を保つ")
			_check(_audio_issues(Inspector.inspect(editor.doc.data)).is_empty(), "再検査の指摘が消える")
			await _verify_voice_package(editor.doc, output, replacement)
	editor.queue_free()
	await process_frame


# 既存の検査一覧と素材選択窓を操作する。
func _repair_voice_from_inspection(editor: Control, replacement: String) -> bool:
	if not _check(Menu.press_item(editor, "作品の検査…"), "作品検査を開く"):
		return false
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var row := -1
	for index: int in list.item_count:
		var item: Dictionary = list.get_item_metadata(index)
		if item.get("track_path") == ["gate"] and item.get("field") == "voice":
			row = index
			break
	if not _check(row >= 0, "該当するテキスト帯の声の行がある"):
		return false
	list.select(row)
	for button: Button in editor._project_issues.find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "既存の素材修復窓を開く"):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	for picker: FileDialog in window.find_children("*", "FileDialog", true, false):
		picker.file_selected.emit(replacement)
		await process_frame
		await process_frame
		return _check(not is_instance_valid(window) or not window.visible, "正常なWAVに差し替える")
	return _check(false, "声のファイル選択を開く")


# 元音源を外して配布先の音を再生し、台詞の停止と再開を確かめる。
func _verify_voice_package(doc, output: String, replacement: String) -> void:
	var saved := _folder.path_join("修復済み.json")
	var reopened := Document.new()
	if not _check(doc.save(saved) == OK and reopened.open(saved) == OK, "修復済みの作品を保存して開く"):
		return
	var moved := _folder.path_join("移設先")
	if not _check(reopened.export_portable(output) == OK and DirAccess.rename_absolute(output, moved) == OK
		and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK, "配布先を移設して元音源を外す"):
		return
	var manifest := moved.path_join("シナリオ.json")
	var portable := Document.new()
	if not _check(portable.open(manifest) == OK, "移設先の作品を厳格に開く"):
		return
	var chapter: Dictionary = portable.data.events[0]
	var voice: String = chapter.nodes[0].shot.tracks[0].voice
	_check(voice.begins_with(moved + "/") and FileAccess.get_sha256(voice) == FileAccess.get_sha256(replacement + ".offline"),
		"修復した音声を移設先の同梱ファイルから読む")
	var player := Player.new()
	player.project = portable.data
	root.add_child(player)
	if _check(player.begin(chapter, {}), "移設先の演出を再生する"):
		player.set_process(false)
		player._process(0.12)
		_check(player._canvas._playing.values().any(
			func(audio: AudioStreamPlayer) -> bool: return audio.playing and audio.stream is AudioStreamWAV),
			"台詞の再生経路が同梱音声を開く")
		player._process(2.0)
		var stopped: float = player._clock
		player._process(0.2)
		_check(player._stop_state.waiting and is_equal_approx(player._clock, stopped),
			"台詞の末尾で決定操作を待つ")
		var accept := InputEventAction.new()
		accept.action = "ui_accept"
		accept.pressed = true
		root.push_input(accept)
		player._process(2.0)
		_check(not player._stop_state.waiting and player.flow.current_id == "done", "決定操作で演出の次へ進む")
	player.queue_free()
	await process_frame
	_check(_save_bytes(voice, "damaged after packaging".to_utf8_buffer()), "同梱音声も同名のまま破損させる")
	_check(portable.open(manifest) != OK and "音声を開けません" in portable.problem, "配布後の破損を厳格読込で拒む")
	var editing := Document.new()
	if _check(editing.open_for_editing(manifest) == OK and editing.repairing_assets, "編集用に開いて修復できる"):
		var issues := editing.asset_issues()
		_check(issues.size() == 1 and issues[0].get("field") == "voice"
			and DirAccess.rename_absolute(replacement + ".offline", replacement) == OK
			and editing.repair_asset(issues[0], replacement) and editing.asset_issues().is_empty(),
			"配布後の破損も声を選んで修復する")


# 戦場のテキスト帯でも、同じ欄の声を直して地図と一緒に持ち運べる。
func _verify_battle_voice() -> void:
	var folder := _folder.path_join("戦場")
	DirAccess.make_dir_recursive_absolute(folder)
	var source := folder.path_join("声.wav")
	var replacement := folder.path_join("交換.wav")
	var map_path := folder.path_join("field.json")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmick_scripts = {"canal_warning": {"tracks": [{"type": "cutscene", "shot": {
		"duration": 1.0, "tracks": [{"id": "guard", "kind": "text", "start": 0.0, "end": 1.0,
			"voice": "./声.wav", "properties": {"text": "戦場の声<p>"}}],
	}}]}}
	var doc := Document.new()
	doc.data = Loader.load_json(WORKSHOP)
	doc.data.bases[0].maps.default = map_path
	if not _check(_save_wav(source) and _save_wav(replacement)
		and _save_bytes(map_path, JSON.stringify(map).to_utf8_buffer()), "戦場のテキスト帯と正常な声を作る"):
		return
	_check(_audio_issues(Inspector.inspect(doc.data)).is_empty(), "戦場の正常な声を指摘しない")
	_check(_save_bytes(source, "not a WAV".to_utf8_buffer()), "戦場の声を同名で壊す")
	var issues := _audio_issues(Inspector.inspect(doc.data))
	var issue: Dictionary = issues[0] if issues.size() == 1 else {}
	_check(issue.get("route") == "repair_embedded" and issue.get("field") == "voice",
		"作品検査は戦場の声を修復対象にする")
	var package := folder.path_join("配布")
	_check(doc.export_portable(package) != OK, "破損した戦場の声の配布を止める")
	if issue.is_empty() or not _check(doc.repair_embedded_map_asset(issue, replacement, false),
		"選んだ戦場の地図コピーで声を修復する"):
		return
	var moved := folder.path_join("移設")
	var reopened := Document.new()
	if not _check(doc.export_portable(package) == OK and DirAccess.rename_absolute(package, moved) == OK
		and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK
		and reopened.open(moved.path_join("シナリオ.json")) == OK, "戦場の声を配布して移設先で開く"):
		return
	var loaded := Loader.load_all({"map": reopened.data.bases[0].maps.default})
	var track: Dictionary = loaded.map.gimmick_scripts.canal_warning.tracks[0].shot.tracks[0]
	_check(String(track.voice).begins_with(moved + "/") and PlayerCanvas.load_audio(track.voice) is AudioStreamWAV
		and track.properties.text == "戦場の声<p>", "戦闘の読込経路から同梱した声と本文を読む")
