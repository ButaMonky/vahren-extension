# メッセージの帯に二人の台詞を20行作り、保存後のクリック待ちと表示を確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const RIG := "res://library/共通/motions/workshop_spearman/motion.json"
const ROW_COUNT := 20
const SPEAKERS := ["幕番", "舟番"]

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
	root.size = Vector2i(1920, 1080)
	_check_short_rows()
	var folder := ProjectSettings.globalize_path("user://message-acceptance-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var voice := folder.path_join("幕番.wav")
	var scenario := folder.path_join("会話の演出.json")
	if _check(_write_voice(voice), "試験用の台詞音声を保存する"):
		await _exercise(voice, scenario)
	DirAccess.remove_absolute(voice)
	DirAccess.remove_absolute(scenario)
	DirAccess.remove_absolute(folder)
	print("演出のメッセージ編集と再生　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 保存済みデータの非常に短い行でも、待ちを帯の開始より前に置かない。
func _check_short_rows() -> void:
	var message := {"id": "message", "kind": Cuts.Message.KIND, "start": 0.0, "end": 2.0,
		"properties": {"reveal_speed": 0.0}, "lines": [
			{"id": "first", "at": 0.0, "text": "最初"},
			{"id": "second", "at": 0.00000001, "text": "次", "wait": "none"}]}
	var shot := {"duration": 2.0, "tracks": [message]}
	var stops := Clock.stop_times(shot)
	_check(Cuts.validate(shot).is_empty() and stops == PackedFloat64Array([0.0])
		and Cuts.sample(shot, stops[0]).captions[0].line_id == "first", "短い台詞でも正しい台詞で待ち、負の時刻を作らない")


func _exercise(voice: String, scenario: String) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 24.0, "tracks": [
		_portrait("left_face", "左の見張り", 430.0), _portrait("right_face", "右の見張り", 1490.0)]})
	board.add_track("message")
	await process_frame
	var list := board.find_child("MessageLineList", true, false) as ItemList
	if not _check(list != null and list.is_visible_in_tree(), "演出にメッセージの帯を足して台詞一覧を開く"):
		board.queue_free()
		return
	for row in ROW_COUNT:
		if not await _enter_line(board, row, voice):
			board.queue_free()
			return
	if not await _bulk_style_and_undo(board, voice) or not await _edit_second_line(board) or not await _retime_first(board, voice):
		board.queue_free()
		return
	var message := _message(board.shot)
	var lines: Array = message.get("lines", [])
	if not _check(lines.size() == ROW_COUNT, "作者画面から二人の台詞を20行入力する"):
		board.queue_free()
		return
	var ids := {}
	for row in ROW_COUNT:
		var line: Dictionary = lines[row]
		if line.get("text") == _words(row) and line.get("speaker") == SPEAKERS[row % 2] \
				and is_equal_approx(float(line.get("at", -1.0)), _time(row)) and not String(line.get("id", "")).is_empty():
			ids[line.id] = true
	_check(ids.size() == ROW_COUNT and lines[0].get("wait", "click") == "click" and lines[1].get("wait", "click") == "click"
		and lines.back().get("wait", "click") == "none", "20行の時刻・話し手・本文・IDと、必要な行の待ちを記録する")
	_check(ProjectSettings.globalize_path(String(lines[0].get("voice", ""))) == voice
		and lines[0].get("expressions", {}).get("left_face") == "警戒", "一行目の音声と左の立ち絵の表情を記録する")
	var capture := OS.get_environment("VAHREN_MESSAGE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		board.seek(1.4)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "編集可能なメッセージ帯と台詞一覧の画面を記録する")

	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json").duplicate(true)
	doc.data.intro_events = {}
	doc.data.events = [{"id": "message_test", "name": "渡し場", "start": "talk", "nodes": [
		{"id": "talk", "kind": "shot", "title": "見張り二人", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "受け渡しが終わった。"}]}]
	var saved := _check(doc.save(scenario) == OK and doc.open(scenario) == OK, "20行のメッセージ付き演出を作品に保存し開き直す")
	board.queue_free()
	await process_frame
	if not saved:
		return
	var chapter: Dictionary = doc.data.events[0]
	_check(_message(chapter.nodes[0].shot).get("lines", []) == lines, "読み直した作品に台詞と各行の設定が残る")
	await _play(doc.data, chapter)
	await _check_moved(doc, scenario.get_base_dir())


# 第一行を時間で動かしたとき、付随する声・表情・待ちも移り、元に戻せる。
func _retime_first(board: Control, voice: String) -> bool:
	var list := board.find_child("MessageLineList", true, false) as ItemList
	list.select(0)
	var edit := board.find_child("MessageLineEdit", true, false) as Button
	edit.pressed.emit()
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	var field := dialog.find_child("MessageLineTime", true, false) as SpinBox
	var at := field.value - 0.5
	field.value = at
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var stops := Clock.stop_times(board.shot)
	var pose := Cuts.sample(board.shot, at + 0.05)
	var _retimed := _check(is_equal_approx(float(_message(board.shot).lines[0].at), at) and stops[0] < _time(0) \
		and pose.audio[0].source == voice and pose.portraits[0].pose.expression == "警戒", "台詞の時刻を動かすと声・表情・待ちも移る")
	return _check(board.undo_edit() and is_equal_approx(float(_message(board.shot).lines[0].at), _time(0)), "元に戻すと台詞の時刻も戻る")


# メッセージ帯だけが参照する音声と窓画像を作品と一緒に移す。
func _check_moved(document: RefCounted, folder: String) -> void:
	var track := _message(document.data.events[0].nodes[0].shot)
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color("#456591"))
	var source := folder.path_join("窓.png")
	if not _check(image.save_png(source) == OK, "試験の画像を保存"):
		return
	track.properties.image = source
	var destination := folder.path_join("portable")
	var moved := folder.path_join("moved")
	var exported: bool = document.export_portable(destination) == OK
	if not _check(exported and DirAccess.rename_absolute(destination, moved) == OK, "声と窓画像を含む作品を書き出して移す"):
		print(document.problem)
		_remove_fixture_tree(destination)
	else:
		var reloaded := Document.new()
		if _check(reloaded.open(moved.path_join("シナリオ.json")) == OK, "移した作品を開く"):
			var reopened := _message(reloaded.data.events[0].nodes[0].shot)
			var voice: String = reopened.lines[0].voice
			var skin: String = reopened.properties.image
			var exists := voice.begins_with(moved) and skin.begins_with(moved) and FileAccess.file_exists(voice) and FileAccess.file_exists(skin)
			if _check(exists, "声と窓画像の参照が移した先で解決される"):
				await _play(reloaded.data, reloaded.data.events[0])
		_remove_fixture_tree(moved)
	DirAccess.remove_absolute(source)


func _remove_fixture_tree(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		_remove_fixture_tree(path.path_join(child))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


# 入力した行だけを追加し、窓の画像と声が同じ形式で保存できることを試す。
func _bulk_style_and_undo(board: Control, voice: String) -> bool:
	var add := board.find_child("MessageLinesPaste", true, false) as Button
	if not _check(add != null, "まとめて入力するボタンがある"):
		return false
	add.pressed.emit()
	await process_frame
	var dialog := board.find_child("MessagePasteDialog", true, false) as AcceptDialog
	if not _check(dialog != null, "まとめて入力する窓を開く"):
		return false
	(dialog.find_child("MessagePasteText", true, false) as TextEdit).text = \
		"@左の見張り:警戒\n確認<w0.2>の声 #voice=%s\n@\n地の文 #nowait" % voice
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var track := _message(board.shot)
	var lines: Array = track.lines
	if not _check(lines.size() == ROW_COUNT + 2, "既存20行の後に原稿の2行を加える"):
		return false
	var spoken: Dictionary = lines[ROW_COUNT]
	var narrator: Dictionary = lines.back()
	var stop := Cuts.Message.stop_time(track, ROW_COUNT)
	var pose := Cuts.sample(board.shot, stop)
	_check(pose.captions.back().pose.text == "確認の声" and pose.captions.back().visible_characters == -1 \
		and pose.audio.back().source == voice and spoken.expressions.get("left_face") == "警戒", "待ちタグが見えず、声と表情が行についていく")
	_check(stop > float(spoken.at) + 0.19 and is_equal_approx(Clock.stop_times(board.shot)[-1], stop) \
		and narrator.wait == "none" and narrator.speaker.is_empty(), "クリック待ち1件と、自動で進む無記名の台詞1件を足す")
	var style_button := board.find_child("MessageStyle", true, false) as Button
	style_button.pressed.emit()
	await process_frame
	var style := board.find_child("MessageStyleDialog", true, false) as AcceptDialog
	if not _check(style != null, "窓の見た目を編集する"):
		return false
	(style.find_child("MessageStyle_color", true, false) as LineEdit).text = "#34445fef"
	style.get_ok_button().pressed.emit()
	await process_frame
	_check(_message(board.shot).properties.color == "#34445fef", "窓の色を選んだ帯に反映する")
	return _check(board.undo_edit() and board.undo_edit() and _message(board.shot).lines.size() == ROW_COUNT,
		"窓の設定と一括追加をそれぞれ取り消せる")


func _enter_line(board: Control, row: int, voice: String) -> bool:
	var add := board.find_child("MessageLineAdd", true, false) as Button
	if add == null or add.disabled:
		return _check(false, "台詞を足すボタンを表示する")
	add.pressed.emit()
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	if dialog == null or not dialog.visible:
		return _check(false, "%d行目の入力窓を開く" % (row + 1))
	var at := dialog.find_child("MessageLineTime", true, false) as SpinBox
	var speaker := dialog.find_child("MessageLineSpeaker", true, false) as LineEdit
	var text := dialog.find_child("MessageLineText", true, false) as TextEdit
	var path := dialog.find_child("MessageLineVoice", true, false) as LineEdit
	var wait := dialog.find_child("MessageLineWait", true, false) as CheckBox
	if at == null or speaker == null or text == null or path == null or wait == null:
		return _check(false, "時刻・話し手・本文・音声・待ちを一行ずつ設定できる")
	at.value = _time(row)
	speaker.text = SPEAKERS[row % 2]
	speaker.text_changed.emit(speaker.text)
	text.text = "二行目の下書き。" if row == 1 else _words(row)
	text.text_changed.emit()
	wait.button_pressed = row < 2
	if row == 0:
		path.text = voice
		path.text_changed.emit(path.text)
		var portrait := dialog.find_child("MessageLinePortrait", true, false) as OptionButton
		if portrait == null or not _pick_portrait(portrait, "left_face", "左の見張り"):
			return _check(false, "台詞の編集で左の立ち絵を選べる")
		var expression := dialog.find_child("MessageLineExpression", true, false) as LineEdit
		if expression == null:
			return _check(false, "表情名を入力する欄がある")
		expression.text = "警戒"
		expression.text_changed.emit(expression.text)
	dialog.get_ok_button().pressed.emit()
	await process_frame
	if _message(board.shot).get("lines", []).size() != row + 1:
		return _check(false, "%d行目の入力を確定する" % (row + 1))
	return true


func _edit_second_line(board: Control) -> bool:
	var list := board.find_child("MessageLineList", true, false) as ItemList
	var edit := board.find_child("MessageLineEdit", true, false) as Button
	if list == null or edit == null:
		return _check(false, "追加した二行目を編集する操作がある")
	var before: Dictionary = _message(board.shot).lines[1].duplicate(true)
	list.select(1)
	list.item_selected.emit(1)
	edit.pressed.emit()
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	var words := dialog.find_child("MessageLineText", true, false) as TextEdit if dialog != null else null
	if not _check(words != null and words.text == before.text, "二行目の入力を選び直して編集する"):
		return false
	words.text = _words(1)
	words.text_changed.emit()
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var edited: Dictionary = _message(board.shot).lines[1]
	return _check(edited.id == before.id and edited.text == _words(1) and edited.at == before.at,
		"同じ台詞IDと開始時刻を保ったまま本文を編集する")


func _pick_portrait(portrait: OptionButton, id: String, label: String) -> bool:
	for i in portrait.item_count:
		if portrait.get_item_metadata(i) == id or label in portrait.get_item_text(i):
			portrait.select(i)
			portrait.item_selected.emit(i)
			return true
	return false


func _play(work: Dictionary, chapter: Dictionary) -> void:
	var player := Player.new()
	player.project = work
	root.add_child(player)
	var started := player.begin(chapter, {})
	player.set_process(false)
	if not _check(started and player._stops.size() == 2 and player._stops[0] >= _time(0)
			and player._stops[1] >= _time(1), "再生に待ちを付けた2行の停止点だけができる"):
		player.queue_free()
		return
	player._process(_time(0) + 0.05)
	var playing: Dictionary = player._canvas._playing
	_check(playing.values().any(func(audio: AudioStreamPlayer) -> bool:
		var wav := audio.stream as AudioStreamWAV
		return audio.playing and wav != null and wav.mix_rate == 8000), "一行目の音声を演出の再生画面で聞ける")
	var faces: Array = player._canvas._pose.portraits
	_check(faces.any(func(frame: Dictionary) -> bool:
		return frame.id == "left_face" and frame.pose.get("expression") == "警戒"),
		"一行目の開始で対応する立ち絵が警戒の表情になる")
	for row in 2:
		player._process(24.0)
		var at: float = player._stops[row]
		_check(player._stop_state.waiting and is_equal_approx(player._clock, at) and player._continue.visible,
			"再生画面は%d行目を表示してクリックを待つ" % (row + 1))
		var sampled: Dictionary = player._canvas._pose
		var captions: Array = sampled.get("captions", [])
		_check(captions.any(func(frame: Dictionary) -> bool:
			return frame.pose.get("text") == _words(row) and frame.pose.get("speaker") == SPEAKERS[row % 2] \
				and (frame.visible_characters < 0 or frame.visible_characters >= _words(row).length())), "停止点に%d行目の話し手と本文が出る" % (row + 1))
		player._process(0.2)
		_check(is_equal_approx(player._clock, at), "クリックしなければ演出の時間は進まない")
		var accept := InputEventAction.new()
		accept.action = "ui_accept"
		accept.pressed = true
		root.push_input(accept)
		_check(not player._stop_state.waiting, "決定操作で%d行目の待ちを解除する" % (row + 1))
	player._process(24.0)
	_check(player.flow.current_id == "end", "待たない残りの台詞を通過し次の場面へ進む")
	player.queue_free()
	await process_frame


func _message(shot: Dictionary) -> Dictionary:
	for track: Dictionary in shot.tracks:
		if track.kind == "message":
			return track
	return {}


func _portrait(id: String, label: String, x: float) -> Dictionary:
	return {"id": id, "name": label, "kind": "portrait", "source": RIG, "start": 0.0, "end": 24.0,
		"properties": {"x": x, "y": 765.0, "scale": 6.0, "clip": "idle"}}


func _words(row: int) -> String:
	return "渡し場で交わす第%02dの台詞。" % (row + 1)


func _time(row: int) -> float:
	return float(row + 1)


func _write_voice(path: String) -> bool:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(6400)
	for i in 3200:
		data.encode_s16(i * 2, roundi(800.0 * sin(TAU * 330.0 * i / stream.mix_rate)))
	stream.data = data
	return stream.save_to_wav(path) == OK


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
