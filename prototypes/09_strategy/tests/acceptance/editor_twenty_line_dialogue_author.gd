# 作者画面で独自の台詞を仕上げ、通常のゲーム登録で配布作品を作る。
extends "res://tests/editor_game_launcher.gd"

const State := preload("res://scripts/strategy/scenario_authoring.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Cast := preload("res://tests/cutscene_person_cast_fixture.gd")
const Loader := preload("res://scripts/data_loader.gd")
const BASE := "res://data/strategy/rebuilt_pass.json"
const ART := "res://assets/illustrations/river_gate_twilight.png"
const TITLE := "霧の渡し場"
const SPEAKERS := ["ミオ", "トキ"]

var _trial := ""
var _materials := ""


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_trial = OS.get_environment("VAHREN_DIALOGUE_TRIAL").replace("\\", "/")
	_materials = OS.get_environment("VAHREN_DIALOGUE_MATERIALS").replace("\\", "/")
	if _check(_trial.is_absolute_path() and _materials.is_absolute_path() and DirAccess.dir_exists_absolute(_trial),
			"作者側の試験専用フォルダーと、声の原本を使う"):
		await _author()
	print("二人20行の会話制作と書き出し　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _author() -> void:
	var setup: Variant = Loader.load_json(_materials.path_join("lines.json"))
	if not _check(setup is Array and setup.size() == 20, "二人の原稿20行を用意する"):
		return
	var shots := _make_sources(setup)
	if shots.is_empty():
		return
	var doc := State.new()
	doc.data = Loader.load_json(BASE).duplicate(true)
	doc.data.name = TITLE
	doc.data.intro_events = {"ferrymen": "night_dispatch"}
	doc.data.events = [_event(float(shots.duration))]
	var editor := EventEditor.new()
	editor.scenario = doc.data
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.select_node(0)
	await process_frame
	var board := editor._shot
	if not _check(board.is_visible_in_tree(), "イベントの演出を作者画面で開く"):
		return
	if not await _install_track(board, "background", shots.background):
		return
	for speaker in SPEAKERS.size():
		if not await _install_track(board, "portrait", shots.actors[speaker], SPEAKERS[speaker]):
			return
		for pair in [["x", 460.0 if speaker == 0 else 1480.0], ["y", 806.0], ["scale", 7.8]]:
			var field := board.find_child("StoryPropertyValue_" + pair[0], true, false) as SpinBox
			if not _check(field != null and field.is_visible_in_tree(), SPEAKERS[speaker] + "の座標・大きさを編集する"):
				return
			field.value = pair[1]
	board.add_track("message")
	var order := [0, 2, 1]
	for i in range(3, setup.size()):
		order.append(i)
	for i: int in order:
		if not await _add_row(board, setup[i], float(shots.schedule[i]), shots.voices[i]):
			return
	var track: Dictionary = board.shot.tracks.back()
	var rows: Array = track.lines
	if not _check(rows.size() == 20 and rows[1].text == setup[1].text and rows[2].text == setup[2].text,
			"先に二つの台詞を入れ、間に別の台詞を挿入する"):
		return
	if not await _reorder_and_undo(board, rows[0], float(shots.duration) + 0.3):
		return
	var expected: Array = board.shot.tracks.back().lines
	if not _check(_all_rows(board.shot, setup, shots.voices), "全20行に二人の表情・別々の声・クリック待ちを記録する"):
		return
	var capture := OS.get_environment("VAHREN_DIALOGUE_AUTHOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		board.seek(float(expected[9].at) + 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "20行の作者画面を記録する")
	var source_path := _trial.path_join("霧の渡し場_作者用.json")
	var saved := doc.save(source_path)
	var reopened := State.new()
	if not _check(saved == OK and reopened.open(source_path) == OK, "編集した作品を保存して開き直す　" + doc.problem + reopened.problem):
		return
	if not _check(reopened.data.events[0].nodes[0].shot.tracks.back().lines == expected,
			"保存し直しても20行の順序と時刻・声・配役が一致する"):
		return
	editor.queue_free()
	await process_frame
	await _register_game(source_path, shots.background)


# 外部の画像と音声にしておき、移設時に本当に同梱されるか見分ける。
func _make_sources(setup: Array) -> Dictionary:
	var source := _trial.path_join("author-input")
	if DirAccess.make_dir_recursive_absolute(source) != OK:
		return {}
	var background := source.path_join("渡し場.png")
	if not _check(DirAccess.copy_absolute(ProjectSettings.globalize_path(ART), background) == OK, "本作の夕景を独立した素材として用意する"):
		return {}
	var actors: Array[String] = []
	for i in SPEAKERS.size():
		var path := Cast.make_rig(source, i)
		var motion := Rig.load_file(path) if not path.is_empty() else {}
		if not _check(not motion.is_empty(), SPEAKERS[i] + "の独自の立ち絵を用意する"):
			return {}
		motion.expressions = {"警戒": motion.expressions.ouch, "困惑": motion.expressions.dizzy, "安心": motion.expressions.blush}
		if not _check(Rig.save_file(path, motion) == OK, SPEAKERS[i] + "の三つの表情を登録する"):
			return {}
		actors.append(path)
	var input_voices := _input_voices(setup)
	if not _check(input_voices.size() == setup.size(), "入力素材から20行の声の場所を確認する"):
		return {}
	var at := 0.0
	var voices: Array[String] = []
	var schedule: Array[float] = []
	for item: Dictionary in setup:
		var path := source.path_join(item.voice)
		var copied := DirAccess.copy_absolute(input_voices[voices.size()], path) == OK
		var audio := Canvas.load_audio(path) if copied else null
		if not _check(audio != null and audio.get_length() > 0.0, "台詞の音声を確認 " + String(item.voice)):
			return {}
		voices.append(path)
		schedule.append(at)
		at += ceilf((maxf(audio.get_length(), String(item.text).length() / 30.0) + 0.25) * 100.0) / 100.0
	return {"actors": actors, "background": background, "voices": voices, "schedule": schedule, "duration": ceilf(at + 0.2)}


# 原本の WAV フォルダーか、配布 ZIP を展開した作品を入力に使う。
func _input_voices(setup: Array) -> Array[String]:
	var result: Array[String] = []
	var manifest: Variant = Loader.load_json(_materials.path_join("game.json")) if FileAccess.file_exists(_materials.path_join("game.json")) else null
	if manifest == null:
		for row: Dictionary in setup:
			result.append(_materials.path_join("voices").path_join(row.voice))
		return result
	var scenario_path := _materials.path_join(String(manifest.scenarios[0].source))
	var document := State.new()
	if document.open(scenario_path) != OK:
		return result
	var packaged: Array = document.data.events[0].nodes[0].shot.tracks.back().lines
	if packaged.size() != setup.size():
		return result
	for i in setup.size():
		if packaged[i].text != setup[i].text or packaged[i].speaker != setup[i].speaker:
			return []
		result.append(packaged[i].voice)
	return result


func _event(duration: float) -> Dictionary:
	return {"id": "night_dispatch", "name": TITLE, "start": "briefing", "nodes": [
		{"id": "briefing", "title": "霧が下りる前に", "kind": "shot", "shot": {"duration": duration, "tracks": []},
			"next": "route"},
		{"id": "route", "kind": "choice", "text": "どこから渡し船に合図を出しますか？",
			"options": [{"label": "灯台へ", "value": "lighthouse", "next": "lamp_ending"},
				{"label": "船着場へ", "value": "pier", "next": "pier_ending"}]},
		{"id": "lamp_ending", "kind": "end", "text": "灯台の火を守った。"},
		{"id": "pier_ending", "kind": "end", "text": "船着場に合図が届いた。"}]}


func _install_track(board: Control, kind: String, source: String, label := "") -> bool:
	board.add_track(kind)
	var track: Dictionary = board.shot.tracks.back()
	if not _check(_press_text(board, "素材を選ぶ…"), "%sの素材選択を開く" % kind):
		return false
	await process_frame
	var picker := board.find_children("*", "FileDialog", true, false).back() as FileDialog
	picker.file_selected.emit(source)
	await process_frame
	if not label.is_empty():
		for candidate: Node in board._fields.find_children("*", "LineEdit", true, false):
			var field := candidate as LineEdit
			if field.text == track.id:
				field.text = label
				field.text_changed.emit(label)
				break
	return _check(track.source == source and (label.is_empty() or board.track_title(track).ends_with(label)),
		"%sの素材と帯の名前が確定する" % (kind if label.is_empty() else label))


func _add_row(board: Control, row: Dictionary, at: float, voice: String) -> bool:
	var track: Dictionary = board.shot.tracks.back()
	var count: int = track.lines.size()
	if not _press(board, "MessageLineAdd"):
		return _check(false, "台詞の追加操作を開く")
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	if dialog == null:
		return _check(false, "台詞の入力窓が出る")
	(dialog.find_child("MessageLineTime", true, false) as SpinBox).value = at
	(dialog.find_child("MessageLineSpeaker", true, false) as LineEdit).text = row.speaker
	(dialog.find_child("MessageLineText", true, false) as TextEdit).text = row.text
	(dialog.find_child("MessageLineVoice", true, false) as LineEdit).text = voice
	var portrait := dialog.find_child("MessageLinePortrait", true, false) as OptionButton
	for i in portrait.item_count:
		if String(portrait.get_item_text(i)).ends_with(row.speaker):
			portrait.select(i)
			portrait.item_selected.emit(i)
			break
	(dialog.find_child("MessageLineExpression", true, false) as LineEdit).text = row.expression
	dialog.get_ok_button().pressed.emit()
	await process_frame
	return track.lines.size() == count + 1 or _check(false, "%d行目の声・表情・時刻を確定する" % (count + 1))


func _reorder_and_undo(board: Control, line: Dictionary, at: float) -> bool:
	var list := board.find_child("MessageLineList", true, false) as ItemList
	list.select(0)
	if not _check(_press(board, "MessageLineEdit"), "最初の台詞を編集する"):
		return false
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	(dialog.find_child("MessageLineTime", true, false) as SpinBox).value = at
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var moved: Dictionary = board.shot.tracks.back().lines.back()
	if not _check(moved.id == line.id and moved.voice == line.voice and moved.expressions == line.expressions,
			"台詞を最初から最後へ移しても声と表情がついていく"):
		return false
	return _check(board.undo_edit() and board.shot.tracks.back().lines[0] == line, "取り消しで元の順番と配役に戻る")


func _all_rows(shot: Dictionary, setup: Array, voices: Array) -> bool:
	var rows: Array = shot.tracks.back().lines
	for i in rows.size():
		var row: Dictionary = rows[i]
		var actor: Dictionary = shot.tracks[1 + i % 2]
		if row.text != setup[i].text or row.speaker != setup[i].speaker or row.voice != voices[i] \
				or row.expressions != {actor.id: setup[i].expression} or row.wait != "click":
			return false
	return rows.size() == setup.size()


func _register_game(source_path: String, title_art: String) -> void:
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	if not _check(_press(current_scene, "CreateRegisteredGame"), "通常のゲーム選択から新しいゲームを登録する"):
		return
	await process_frame
	var window := current_scene.get_node_or_null("GameRegistration")
	if not _check(is_instance_valid(window) and window.visible, "作品を登録する画面を開く"):
		return
	(window.find_child("GameRegistrationName", true, false) as LineEdit).text = TITLE
	(window.find_child("GameRegistrationBackground", true, false) as LineEdit).text = title_art
	var problem: String = window.add_scenario(source_path)
	if not _check(problem.is_empty(), "保存した会話の作品を選ぶ　" + problem):
		return
	(window.find_child("GameRegistrationRole_faction_ferrymen", true, false) as LineEdit).text = "ferrymen"
	(window.find_child("GameRegistrationDestination", true, false) as LineEdit).text = _trial
	(window.find_child("GameRegistrationSubmit", true, false) as Button).pressed.emit()
	if not _check(not String(window._exported_path).is_empty(), "ゲームのタイトルと会話素材を書き出す　" + String(window._problem.text)):
		return
	var target := _trial.path_join("original-game")
	var original: String = String(window._exported_path).get_base_dir()
	_check(original.get_base_dir() == _trial and DirAccess.rename_absolute(original, target) == OK
		and FileAccess.file_exists(target.path_join("game.json")), "作者側から移せる作品一式を作る")
