# #1195：台詞の音声を試聴しているあいだだけボタンが［停止］になり、止める・最後まで流れる・行や場面を移る・下見を始めると［試聴］へ戻るか確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1195-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var short := folder.path_join("short.wav")
	var long := folder.path_join("long.wav")
	if _check(_make_wav(short, 8000, 0.2) and _make_wav(long, 16000, 3.0), "試験用の短い音声と長い音声を作る"):
		await _verify(folder, short, long)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("台詞の試聴ボタンの表示　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _make_wav(path: String, rate: int, seconds: float) -> bool:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	var count := int(rate * seconds)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(2 * i, roundi(1200.0 * sin(TAU * 330.0 * i / rate)))
	sample.data = bytes
	return sample.save_to_wav(path) == OK


func _verify(folder: String, short: String, long: String) -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "voice", "name": "声の確認", "start": "talk", "nodes": [
		{"id": "talk", "title": "門番の話", "kind": "dialogue", "next": "other", "lines": [
			{"speaker": "門番", "text": "長い台詞", "voice": long},
			{"speaker": "門番", "text": "短い台詞", "voice": short},
			{"speaker": "門番", "text": "声のない台詞"},
			{"speaker": "門番", "text": "読めない声", "voice": folder.path_join("missing.wav")}]},
		{"id": "other", "title": "次の話", "kind": "dialogue", "speaker": "", "text": "次", "next": "done"},
		{"id": "done", "kind": "end", "text": ""}]}]
	data.intro_events = {"blue": "voice"}
	var before := data.duplicate(true)
	var editor := Editor.new()
	editor.scenario = data
	root.add_child(editor)
	await process_frame
	editor.select_node(0)
	var listen := _listen(editor)
	_check(listen != null and listen.text == "試聴" and not listen.disabled, "音声のある行は［試聴］で押せる")
	listen.pressed.emit()
	var player := editor.find_child("ScenarioDialogueVoicePreview", true, false) as AudioStreamPlayer
	_check(player != null and player.playing and listen.text == "停止", "再生できたら［停止］に変わる")
	listen.pressed.emit()
	_check(not player.playing and listen.text == "試聴", "もう一度押すと止まり［試聴］へ戻る")
	_row(editor, 1)
	listen = _listen(editor)
	listen.pressed.emit()
	_check(player.playing and listen.text == "停止", "短い音声の試聴中も［停止］")
	var waited := 0
	while player.playing and waited < 40:
		await create_timer(0.05).timeout
		waited += 1
	await process_frame
	_check(not player.playing and listen.text == "試聴", "最後まで流れると［試聴］へ戻る")
	listen.pressed.emit()
	_check(player.playing and listen.text == "停止", "最後まで流れた後も一回押せば再び再生できる")
	_row(editor, 0)
	listen = _listen(editor)
	_check(not player.playing and listen.text == "試聴", "別の行へ移ると止まり、次の行は［試聴］")
	_row(editor, 2)
	listen = _listen(editor)
	_check(listen.disabled and listen.text == "試聴", "音声のない行は今までどおり試聴できない")
	_row(editor, 3)
	listen = _listen(editor)
	listen.pressed.emit()
	_check(not player.playing and listen.text == "試聴" and editor._status.text.contains("開けません"),
		"読めない音声は再生中の表示にしない")
	_row(editor, 0)
	_listen(editor).pressed.emit()
	editor.select_node(1)
	_check(not player.playing and player.stream == null, "別の場面へ移ると試聴が止まる")
	editor.select_node(0)
	listen = _listen(editor)
	listen.pressed.emit()
	if _check(_press(editor, "選んだ場面から下見") and is_instance_valid(editor._preview), "試聴中に下見を始める"):
		_check(not player.playing and listen.text == "試聴", "下見を始めると試聴が止まり［試聴］へ戻る")
		editor._close_preview()
		await process_frame
	_check(data == before, "台詞・音声の参照・作品データは変えない")
	editor.queue_free()
	await process_frame


# 選んでいる行の試聴ボタン。名前が無い古い画面でも、表示の文字から探して比べられるようにする。
func _listen(editor: Node) -> Button:
	var named := editor.find_child("ScenarioDialogueVoiceListen", true, false) as Button
	if named != null:
		return named
	for button: Button in editor.find_children("*", "Button", true, false):
		if button.text in ["試聴", "停止"] and button.is_inside_tree():
			return button
	return null


# 台詞の行を、作者が一覧から選んだときと同じ信号で切り替える。
func _row(editor: Node, index: int) -> void:
	var rows := editor.find_child("ScenarioDialogueRows", true, false) as OptionButton
	rows.select(index)
	rows.item_selected.emit(index)


# ボタンの有効状態も含めて作者と同じ入口を使う。
func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


# 失敗した確認だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
