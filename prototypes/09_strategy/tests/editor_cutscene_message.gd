# 台詞のテキストを二人で20行作り、保存後のクリック待ちと表示を確かめる（旧メッセージ窓の試験を text 版へ）。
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
	print("演出の台詞テキスト編集と再生　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 非常に短い台詞でも、待ちを物の開始より前に置かない。
func _check_short_rows() -> void:
	var shot := {"duration": 2.0, "tracks": [
		{"id": "first", "layer": 1, "kind": "text", "start": 0.0, "end": 1.0, "speaker": "幕番",
			"properties": {"text": "最初<p>", "align": "left", "reveal_speed": 0.0}},
		{"id": "second", "layer": 1, "kind": "text", "start": 1.0, "end": 2.0,
			"properties": {"text": "次", "align": "left", "reveal_speed": 0.0}}]}
	var stops := Clock.stop_times(shot)
	_check(Cuts.validate(shot).is_empty() and stops.size() == 1 and stops[0] >= 0.0 and stops[0] < 1.0
		and Cuts.sample(shot, stops[0]).texts[0].id == "first", "短い台詞でも正しい台詞で待ち、負の時刻を作らない")


func _exercise(voice: String, scenario: String) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 24.0, "tracks": [
		_portrait("left_face", SPEAKERS[0], 430.0), _portrait("right_face", SPEAKERS[1], 1490.0)]})
	board.add_track("text")
	await process_frame
	if not _check(board.find_child("TextLinesPaste", true, false) != null, "テキストの設定に台詞のまとめ入力がある"):
		board.queue_free()
		return
	var script := PackedStringArray()
	for row in ROW_COUNT:
		script.append("@%s%s" % [SPEAKERS[row % 2], ":警戒" if row == 0 else ""])
		script.append("%s%s%s" % [_words(row), " #voice=" + voice if row == 0 else "", " #nowait" if row >= 2 else ""])
	if not await _paste(board, "\n".join(script), true):
		board.queue_free()
		return
	var lines := _texts(board.shot)
	if not _check(lines.size() == ROW_COUNT, "作者画面から二人の台詞を20行入力する"):
		board.queue_free()
		return
	_check(board.shot.tracks.any(func(t: Dictionary) -> bool: return t.kind == "message_window"), "窓が無かったので窓も置かれる")
	var ids := {}
	var layers := {}
	for row in ROW_COUNT:
		var line: Dictionary = lines[row]
		var body := String(line.properties.text)
		if body.trim_suffix("<p>") == _words(row) and line.get("speaker") == SPEAKERS[row % 2] \
				and body.ends_with("<p>") == (row < 2) and not String(line.get("id", "")).is_empty():
			ids[line.id] = true
		layers[line.layer] = true
	_check(ids.size() == ROW_COUNT and layers.size() == 1, "20行の話し手・本文・ID・同じ段と、必要な行のクリック待ちを記録する")
	_check(String(lines[0].get("voice", "")) == voice and lines[0].get("expressions", {}).get("left_face") == "警戒",
		"一行目の音声と左の立ち絵の表情を記録する")
	# 時刻を1秒ごとに決め直す（作者が欄で直すのと同じ結果）。
	for row in ROW_COUNT:
		lines[row].start = _time(row)
		lines[row].end = _time(row + 1) if row + 1 < ROW_COUNT else 24.0
	for window: Dictionary in board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "message_window"):
		window.start = 0.0
		window.end = 24.0
	board.edit_shot(board.shot.duplicate(true))
	await process_frame
	if not await _bulk_and_undo(board, voice) or not await _edit_second_line(board) or not await _retime_first(board, voice):
		board.queue_free()
		return
	var capture := OS.get_environment("VAHREN_MESSAGE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		board.seek(1.4)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "編集可能な台詞テキストの画面を記録する")
	var kept := _texts(board.shot)
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json").duplicate(true)
	doc.data.intro_events = {}
	doc.data.events = [{"id": "message_test", "name": "渡し場", "start": "talk", "nodes": [
		{"id": "talk", "kind": "shot", "title": "見張り二人", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "受け渡しが終わった。"}]}]
	var saved := _check(doc.save(scenario) == OK and doc.open(scenario) == OK, "20行の台詞付き演出を作品に保存し開き直す")
	board.queue_free()
	await process_frame
	if not saved:
		return
	var chapter: Dictionary = doc.data.events[0]
	_check(_norm(_texts(chapter.nodes[0].shot)) == _norm(kept), "読み直した作品に台詞と各行の設定が残る")
	await _play(doc.data, chapter)
	await _check_moved(doc, scenario.get_base_dir())


# 台詞のまとめ入力を画面操作で行う（選んでいるテキストの後ろに足す／置き換える）。
func _paste(board: Control, script: String, replace: bool) -> bool:
	var add := board.find_child("TextLinesPaste", true, false) as Button
	if not _check(add != null, "まとめて入力するボタンがある"):
		return false
	add.pressed.emit()
	await process_frame
	var dialog := board.find_child("TextPasteDialog", true, false) as AcceptDialog
	if not _check(dialog != null, "まとめて入力する窓を開く"):
		return false
	(dialog.find_child("TextPasteText", true, false) as TextEdit).text = script
	(dialog.find_child("TextPasteReplace", true, false) as CheckBox).button_pressed = replace
	dialog.get_ok_button().pressed.emit()
	await process_frame
	return true


# 第一行を時間で動かしたとき、付随する声・表情・待ちも移り、元に戻せる。
func _retime_first(board: Control, voice: String) -> bool:
	var first: Dictionary = _texts(board.shot)[0]
	board.select_track(board.shot.tracks.find(first))
	await process_frame
	var field := board.find_child("StoryTrackStart", true, false) as SpinBox
	var at := field.value - 0.5
	field.value = at
	await process_frame
	var stops := Clock.stop_times(board.shot)
	var pose := Cuts.sample(board.shot, at + 0.05)
	var _retimed := _check(is_equal_approx(float(_texts(board.shot)[0].start), at) and stops[0] < _time(0) \
		and pose.audio[0].source == voice and pose.portraits[0].pose.expression == "警戒", "台詞の時刻を動かすと声・表情・待ちも移る")
	return _check(board.undo_edit() and is_equal_approx(float(_texts(board.shot)[0].start), _time(0)), "元に戻すと台詞の時刻も戻る")


# 台詞の声と窓の画像を作品と一緒に移す。
func _check_moved(document: RefCounted, folder: String) -> void:
	var track := _window(document.data.events[0].nodes[0].shot)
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
			var moved_shot: Dictionary = reloaded.data.events[0].nodes[0].shot
			var voice: String = _texts(moved_shot)[0].voice
			var skin: String = _window(moved_shot).properties.image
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


# 入力した行だけを後ろに足し、窓の設定と一括追加をそれぞれ取り消せることを試す。
func _bulk_and_undo(board: Control, voice: String) -> bool:
	var last: Dictionary = _texts(board.shot).back()
	board.select_track(board.shot.tracks.find(last))
	await process_frame
	var script := "@%s:警戒\n確認<w0.2>の声 #voice=%s\n@\n地の文 #nowait" % [SPEAKERS[0], voice]
	if not await _paste(board, script, false):
		return false
	var lines := _texts(board.shot)
	if not _check(lines.size() == ROW_COUNT + 2, "既存20行の後に原稿の2行を加える"):
		return false
	var spoken: Dictionary = lines[ROW_COUNT]
	var narrator: Dictionary = lines.back()
	var stops := Cuts.Message.text_stops(spoken)
	var stop: float = stops[0].time
	var pose := Cuts.sample(board.shot, stop)
	var frame: Dictionary = pose.texts.filter(func(f: Dictionary) -> bool: return f.id == spoken.id)[0]
	_check(frame.pose.text == "確認の声" and frame.visible_characters == -1 \
		and pose.audio.back().source == voice and spoken.expressions.get("left_face") == "警戒", "待ちタグが見えず、声と表情が行についていく")
	_check(stop > float(spoken.start) + 0.19 and is_equal_approx(Clock.stop_times(board.shot)[-1], stop) \
		and not String(narrator.properties.text).contains("<p>") and not narrator.has("speaker"), "クリック待ち1件と、自動で進む無記名の台詞1件を足す")
	var window := _window(board.shot)
	var window_count: int = board.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "message_window").size()
	_check(window_count == 1 and float(window.start) <= float(lines[0].start) + 0.000001 \
		and float(window.end) >= float(narrator.end) - 0.000001, "後ろに足しても窓は1枚で、足した台詞まで覆う")
	board._edit_window_value("#34445fef", window, "color")
	_check(_window(board.shot).properties.color == "#34445fef", "窓の色を選んだ窓に反映する")
	board.undo_edit()
	var undone: bool = board.undo_edit()
	return _check(undone and _texts(board.shot).size() == ROW_COUNT, "窓の設定と一括追加をそれぞれ取り消せる")


func _edit_second_line(board: Control) -> bool:
	var second: Dictionary = _texts(board.shot)[1]
	var before: Dictionary = second.duplicate(true)
	board.select_track(board.shot.tracks.find(second))
	await process_frame
	var words := board.find_child("TextBody", true, false) as TextEdit
	if not _check(words != null and words.text == before.properties.text, "二行目の入力を選び直して編集する"):
		return false
	words.text = _words(1) + "<p>"
	words.text_changed.emit()
	var edited: Dictionary = _texts(board.shot)[1]
	return _check(edited.id == before.id and edited.properties.text == _words(1) + "<p>" and edited.start == before.start,
		"同じ台詞IDと開始時刻を保ったまま本文を編集する")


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
		var captions: Array = sampled.get("texts", [])
		_check(captions.any(func(frame: Dictionary) -> bool:
			return frame.pose.get("text") == _words(row) and frame.get("speaker") == SPEAKERS[row % 2] \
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


# 保存し直すと整数が小数に変わるので、一度 JSON を通してから比べる。
func _norm(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)))


# 台詞のテキストを始まりの時刻順に返す。
func _texts(shot: Dictionary) -> Array:
	var rows: Array = shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "text")
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	return rows


func _window(shot: Dictionary) -> Dictionary:
	for track: Dictionary in shot.tracks:
		if track.kind == "message_window":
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
