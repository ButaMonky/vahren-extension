# 作者画面で独自の台詞を仕上げ、通常のゲーム登録で配布作品を作る。
extends "res://tests/editor_game_launcher.gd"

const ProjectEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const State := preload("res://scripts/strategy/scenario_authoring.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Cast := preload("res://tests/cutscene_person_cast_fixture.gd")
const Loader := preload("res://scripts/data_loader.gd")
const BASE := "res://data/strategy/rebuilt_pass.json"
const ART := "res://assets/illustrations/river_gate_twilight.png"
const TITLE := "霧の渡し場"
const SPEAKERS := ["ミオ", "トキ"]
# #1231：保存し直したときの時刻は、隣り合う小数の内部表現の差（1ns以内）だけを同じとみなす。
const TIME_FIELDS := ["start", "end"]
const TIME_TOLERANCE := 0.000000001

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
	# 台詞はテキストの物。先に19行をまとめて入力し、あとから1行を足して時刻で並べる。
	board.add_track("text")
	var order: Array[int] = [0]
	for i in range(2, setup.size()):
		order.append(i)
	if not await _paste_lines(board, setup, shots.voices, order, true):
		return
	var windows: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "message_window")
	if not _check(windows.size() == 1 and _dialogue(board.shot).size() == 19, "まとめて入力で窓と19行のテキストが置かれる"):
		return
	var window: Dictionary = windows[0]
	var pasted: Array = _dialogue(board.shot)
	board.select_track(board.shot.tracks.find(pasted.back()))
	await process_frame
	if not await _paste_lines(board, setup, shots.voices, [1], false):
		return
	var windows_now: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "message_window")
	var lines_now: Array = _dialogue(board.shot)
	var numbers := {}
	for line: Dictionary in lines_now:
		numbers[_line_number(line, setup)] = true
	var in_order: bool = numbers.size() == setup.size() and not numbers.has(-1)
	if not _check(lines_now.size() == 20 and windows_now.size() == 1 and windows_now[0] == window and in_order \
			and float(window.start) <= float(lines_now[0].start) + 0.000001 and float(window.end) >= float(lines_now.back().end) - 0.000001,
			"間に入れる台詞を足して20行にし、窓は1枚のまま全部を覆う"):
		return
	# 時刻は声の長さに合わせる。台詞を時間順に並べて、1行ずつ始まりと終わりを決める。
	var by_line: Dictionary = {}
	for track: Dictionary in _dialogue(board.shot):
		by_line[_line_number(track, setup)] = track
	for i in setup.size():
		var track: Dictionary = by_line.get(i, {})
		var finish: float = float(shots.schedule[i + 1]) if i + 1 < setup.size() else float(shots.duration)
		if track.is_empty() or not await _set_span(board, track, float(shots.schedule[i]), finish):
			return _check(false, "%d行目の始まりと終わりを声に合わせる" % (i + 1))
	if not await _set_span(board, window, 0.0, float(shots.duration)):
		return
	if not _check(_all_rows(board.shot, setup, shots.voices, shots.schedule), "全20行に二人の表情・別々の声・クリック待ちを記録する"):
		return
	var first_line: Dictionary = by_line[0]
	if not await _reorder_and_undo(board, first_line, float(shots.duration) - 0.3):
		return
	if not _preview_tenth(board, by_line[9]):
		return
	var expected: Array = _stage_tracks(board.shot).duplicate(true)
	var capture := OS.get_environment("VAHREN_DIALOGUE_AUTHOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		board.seek(float(shots.schedule[9]) + 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "20行の作者画面を記録する")
	var source_path := _trial.path_join("霧の渡し場_作者用.json")
	var saved := doc.save(source_path)
	var reopened := State.new()
	if not _check(saved == OK and reopened.open(source_path) == OK, "編集した作品を保存して開き直す　" + doc.problem + reopened.problem):
		return
	var difference := stage_difference(expected, _stage_tracks(reopened.data.events[0].nodes[0].shot))
	if not _check(difference.is_empty(), "保存し直しても20行の順序と時刻・声・配役が一致する　" + difference):
		return
	editor.queue_free()
	await process_frame
	var repaired_path := _trial.path_join("霧の渡し場_修復済み.json")
	if await _repair_tenth(reopened, repaired_path):
		await _register_game(repaired_path, shots.background)


# 下見で10行目の本文を出し切り、待ちを解除しても台本を変えない。
func _preview_tenth(board: Control, row: Dictionary) -> bool:
	board.seek(float(row.start))
	if not _check(board._preview_stops.size() == 20 and board._preview_markers[9].get("text") == row.id,
			"下見の待ち20個のうち10番目が対象の台詞を指す"):
		return false
	board._play.pressed.emit()
	board.set_process(false)
	board._process((float(board._preview_stops[9]) - board.time) * 0.5)
	var key := "%d:%s%s" % [String(row.id).length(), row.id, Message.LINE_ID]
	var audio: AudioStreamPlayer = board._canvas._playing.get(key)
	if not _check(is_instance_valid(audio) and audio.playing and audio.stream is AudioStreamWAV,
			"下見の10行目で音声プレーヤーが再生する"):
		board.pause()
		return false
	# 一度に台詞の尺全体を進めると、下見の自動解除時間まで消費してしまう。
	board._process(maxf(0.0, float(board._preview_stops[9]) - board.time) + 0.000001)
	var held: bool = board._preview_clock.waiting and board._preview_clock.next_stop == 9
	var shown := false
	for frame: Dictionary in board._canvas._pose.get("texts", []):
		if frame.id == row.id and frame.pose.text == _plain(row) and frame.voice == row.voice and frame.visible_characters == -1:
			shown = true
	board._play.pressed.emit()
	var released: bool = not board._preview_clock.waiting
	board.pause()
	return _check(held and shown and released, "下見の10行目で本文と声を確認しクリック待ちを解除する（待ち=%s 表示=%s 解除=%s）" % [
		held, shown, released])


# 試験用にコピーした声だけを移動し、作者画面の検査から同じ音源を指定し直す。
func _repair_tenth(doc: RefCounted, path: String) -> bool:
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	var expected := _stage_tracks(shot).duplicate(true)
	var rows := _dialogue(shot)
	var original: String = rows[9].voice
	var folder := _trial.path_join("author-input")
	var replacement := folder.path_join("十行目の声.wav")
	var evidence: Array = []
	for row: Dictionary in rows:
		var digest := FileAccess.get_sha256(row.voice)
		if digest.is_empty():
			return _check(false, "修復前の音源を照合できない " + row.id)
		evidence.append({"id": row.id, "text": row.properties.text, "speaker": row.speaker,
			"expressions": row.expressions, "sha256": digest})
	if not _check(original.get_base_dir() == folder and not FileAccess.file_exists(replacement)
			and DirAccess.rename_absolute(original, replacement) == OK, "試験用の10行目の声だけを移動する"):
		return false
	var author := ProjectEditor.new()
	author.initial_data = doc.data
	root.add_child(author)
	await process_frame
	var repaired := await _pick_voice(author, rows[9].id, replacement)
	var opened := State.new()
	if repaired:
		author._save(path, true)
		repaired = _check(author._status.text.begins_with("保存しました") and not author.doc.repairing_assets
			and opened.open(path) == OK,
			"修復後の通常保存と再読込 " + author.doc.problem + opened.problem)
	author.queue_free()
	await process_frame
	if not repaired:
		return false
	for track: Dictionary in expected:
		if track.id == rows[9].id:
			track.voice = replacement
	var difference := stage_difference(expected, _stage_tracks(opened.data.events[0].nodes[0].shot))
	if not _check(difference.is_empty(), "10行目の声の場所だけを変更し、すべての本文と待ちと配役を維持 " + difference):
		return false
	# 照合表はゲームの外に置き、移設した音源そのものと比較する。
	var file := FileAccess.open(_trial.path_join("dialogue-before-repair.json"), FileAccess.WRITE)
	if not _check(file != null, "受取先で照合する原稿を記録する"):
		return false
	file.store_string(JSON.stringify(evidence))
	file.close()
	return true


func _pick_voice(author: Control, id: String, replacement: String) -> bool:
	if not _check(Menu.press_item(author, "作品の検査…"), "作品の検査を開く"):
		return false
	var list := author.find_child("StrategyProjectIssues", true, false) as ItemList
	var index := -1
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.get("track_path") == [id] and issue.get("field") == "voice":
			index = i
			break
	if not _check(index >= 0, "10行目の台詞の声を検査結果から選ぶ"):
		return false
	list.select(index)
	for button: Button in author._project_issues.find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	var replace := author.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "台詞の声の修復画面を開く"):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	for picker: FileDialog in window.find_children("*", "FileDialog", true, false):
		picker.file_selected.emit(replacement)
		await process_frame
		await process_frame
		return _check(not is_instance_valid(window) or not window.visible, "移動先の声を指定する")
	return _check(false, "差し替え用の音声ファイル選択を開く")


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
	var packaged: Array = _dialogue(document.data.events[0].nodes[0].shot)
	if packaged.size() != setup.size():
		return result
	for i in setup.size():
		if _plain(packaged[i]) != setup[i].text or packaged[i].get("speaker", "") != setup[i].speaker:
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


# 台詞のテキスト（話し手か声か <p> を持つ物）を、始まりの時刻順に返す。
func _dialogue(shot: Dictionary) -> Array:
	var rows: Array = shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "text")
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	return rows


# 保存前と開き直した後の台詞・窓を比べ、違う所を返す（同じなら空）。
# 時刻（start・end）だけは1ns以内の差を同じとみなし、それ以外は厳密に比べる。
static func stage_difference(expected: Array, actual: Array) -> String:
	if expected.size() != actual.size():
		return "帯の数 %d→%d" % [expected.size(), actual.size()]
	for i in expected.size():
		var problem := _value_difference(expected[i], actual[i], "%d番目の帯" % (i + 1), "")
		if not problem.is_empty():
			return problem
	return ""


# 値を再帰的に比べる。保存し直すと整数が小数に変わるので、数どうしは値で比べる。
static func _value_difference(before: Variant, after: Variant, where: String, field: String) -> String:
	if field in TIME_FIELDS:
		return "" if _same_time(before, after) else "%sの%s %s→%s" % [where, field, var_to_str(before), var_to_str(after)]
	if before is Dictionary:
		if not after is Dictionary or (before as Dictionary).size() != (after as Dictionary).size():
			return where + "の項目"
		for key: Variant in before:
			if not (after as Dictionary).has(key):
				return "%sの%s" % [where, str(key)]
			var problem := _value_difference(before[key], after[key], "%s.%s" % [where, str(key)], str(key))
			if not problem.is_empty():
				return problem
		return ""
	if before is Array:
		if not after is Array or (before as Array).size() != (after as Array).size():
			return where + "の並び"
		for i in (before as Array).size():
			var problem := _value_difference(before[i], after[i], "%s[%d]" % [where, i], "")
			if not problem.is_empty():
				return problem
		return ""
	if _is_number(before) and _is_number(after):
		return "" if float(before) == float(after) else where
	return "" if typeof(before) == typeof(after) and before == after else where


# 時刻は有限の数で、差が1ns以内なら同じ。欠落・文字列・非有限の値は違うものとする。
static func _same_time(before: Variant, after: Variant) -> bool:
	if not _is_number(before) or not _is_number(after):
		return false
	var a := float(before)
	var b := float(after)
	return is_finite(a) and is_finite(b) and absf(a - b) <= TIME_TOLERANCE


# 整数か小数か（JSON を通ると整数が小数になる）。
static func _is_number(value: Variant) -> bool:
	return value is int or value is float


# 台詞と窓だけの写し（保存して開き直した結果との比較用）。
func _stage_tracks(shot: Dictionary) -> Array:
	return shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind in ["text", "message_window"])


func _plain(track: Dictionary) -> String:
	return String(track.properties.get("text", "")).trim_suffix("<p>")


func _line_number(track: Dictionary, setup: Array) -> int:
	for i in setup.size():
		if _plain(track) == setup[i].text and track.get("voice", "") != "" and String(track.voice).ends_with(String(setup[i].voice)):
			return i
	return -1


# 「台詞をまとめて入力」を実際の画面操作で使う。
func _paste_lines(board: Control, setup: Array, voices: Array, indices: Array, replace: bool) -> bool:
	if not _check(_press(board, "TextLinesPaste"), "テキストの設定から台詞のまとめ入力を開く"):
		return false
	await process_frame
	var dialog := board.find_child("TextPasteDialog", true, false) as AcceptDialog
	if dialog == null:
		return _check(false, "台詞のまとめ入力の窓が出る")
	var script := PackedStringArray()
	for i: int in indices:
		script.append("@%s:%s" % [setup[i].speaker, setup[i].expression])
		script.append("%s #voice=%s" % [setup[i].text, voices[i]])
	(dialog.find_child("TextPasteText", true, false) as TextEdit).text = "\n".join(script)
	(dialog.find_child("TextPasteReplace", true, false) as CheckBox).button_pressed = replace
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var error := dialog.get_node_or_null("TextPasteError") if is_instance_valid(dialog) else null
	return _check(not is_instance_valid(dialog) or dialog.is_queued_for_deletion(), "台詞をまとめて入力する　" + (str(error.text) if error != null else ""))


# 始まりと終わりを数値欄で決める（後ろへ動かすときは終わりを先に変える）。
func _set_span(board: Control, track: Dictionary, start: float, finish: float) -> bool:
	board.select_track(board.shot.tracks.find(track))
	await process_frame
	var from := board.find_child("StoryTrackStart", true, false) as SpinBox
	var to := board.find_child("StoryTrackEnd", true, false) as SpinBox
	if from == null or to == null:
		return _check(false, "開始と終了の欄がある")
	if finish >= float(track.end):
		to.value = finish
		from.value = start
	else:
		from.value = start
		to.value = finish
	return _check(absf(float(track.start) - start) < 0.006 and absf(float(track.end) - finish) < 0.006,
		"%s の時刻を決める" % str(track.id))


func _reorder_and_undo(board: Control, line: Dictionary, at: float) -> bool:
	var before: Dictionary = line.duplicate(true)
	var id := String(line.id)
	if not await _set_span(board, line, at, at + 0.3):
		return false
	var moved := _by_id(board.shot, id)
	if not _check(_dialogue(board.shot).back().id == id and moved.voice == before.voice and moved.expressions == before.expressions,
			"台詞を最初から最後へ移しても声と表情がついていく"):
		return false
	for _step in 4:
		if _by_id(board.shot, id) == before:
			break
		board.undo_edit()
	return _check(_by_id(board.shot, id) == before and _dialogue(board.shot)[0].id == id, "取り消しで元の順番と配役に戻る")


func _by_id(shot: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in shot.tracks:
		if track.id == id:
			return track
	return {}


func _all_rows(shot: Dictionary, setup: Array, voices: Array, schedule: Array) -> bool:
	var rows: Array = _dialogue(shot)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var actor: Dictionary = shot.tracks[1 + i % 2]
		if _plain(row) != setup[i].text or row.get("speaker", "") != setup[i].speaker or row.get("voice", "") != voices[i] \
				or row.get("expressions", {}) != {actor.id: setup[i].expression} or not String(row.properties.text).ends_with("<p>") \
				or absf(float(row.start) - float(schedule[i])) > 0.006:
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
	# 書き出しに成功すると登録画面は次の書き出しに備えて場所を消すので、完了の窓が示すフォルダーを使う（#1172）。
	var done := current_scene.find_child("GameRegistrationDone", true, false) as AcceptDialog
	if not _check(done != null and done.has_meta("folder"), "ゲームのタイトルと会話素材を書き出す　" + String(window._problem.text)):
		return
	var target := _trial.path_join("original-game")
	var original: String = String(done.get_meta("folder"))
	_check(original.get_base_dir() == _trial and DirAccess.rename_absolute(original, target) == OK
		and FileAccess.file_exists(target.path_join("game.json")), "作者側から移せる作品一式を作る")
