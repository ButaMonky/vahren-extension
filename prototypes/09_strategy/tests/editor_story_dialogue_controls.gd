# 演出と簡易会話で、既読スキップ・オート・履歴と音声の操作を確認する。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const FIRST := "門を開ける合図を聞いてください。"
const SECOND := "舟を出す準備ができました。"
const AUTO := "StoryDialogueAuto"
const SKIP := "StoryDialogueSkip"
const HISTORY := "StoryDialogueHistory"
const HIDE := "StoryDialogueHide"

var _passed := 0
var _failed := 0
var _folder := ""
var _receipt := ""
var _voice := ""
var _state := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
	root.size = Vector2i(1920, 1080)
	_folder = "user://story-dialogue-controls-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(_folder)
	_receipt = _folder.path_join("read.cfg")
	_voice = _folder.path_join("line.wav")
	var bridge := root.get_node("Bridge")
	var settings: Dictionary = bridge.settings.duplicate(true)
	bridge.settings["auto_wait"] = 0.2
	bridge.settings["skip_unread"] = false
	bridge.settings["text_speed"] = 100
	_check_nowait_speed()
	if _check(_wav(_voice), "3秒の試験用の台詞音声を作る"):
		var scene := _message_event()
		if await _manual_history(scene):
			await _skip_resume(scene)
			await _auto_message(scene)
			await _simple_dialogue()
	bridge.settings = settings
	# 再生停止を音声スレッドへ渡してから、一時ファイルを片づける。
	await create_timer(0.2).timeout
	for name: String in DirAccess.get_files_at(_folder):
		DirAccess.remove_absolute(_folder.path_join(name))
	DirAccess.remove_absolute(_folder)
	print("会話のクリック・履歴・オート・既読送り　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 文字送りを遅くした場合も、時刻固定で進む行は全文を読める。
func _check_nowait_speed() -> void:
	var tracks := [
		{"id": "first", "layer": 1, "kind": "text", "start": 0.0, "end": 1.2, "speaker": "門番",
			"properties": {"text": "一二三四五六七八九十", "align": "left", "reveal_speed": 10.0}},
		{"id": "second", "layer": 1, "kind": "text", "start": 1.2, "end": 3.0, "speaker": "舟番",
			"properties": {"text": "次の行", "align": "left", "reveal_speed": 10.0}}]
	var shot := {"duration": 3.0, "tracks": tracks}
	var sampled := Cuts.sample(shot, 1.18, false, null, {"text_speed": 0.5})
	_check(sampled.texts[0].id == "first" and sampled.texts[0].visible_characters == -1,
		"文字速度50％でも待たない行を次の行に切り替わる前に全文出す")


func _manual_history(scene: Dictionary) -> bool:
	var view := _open(scene, "read_work")
	if not _check(_button(view, AUTO) != null and _button(view, SKIP) != null
			and _button(view, HISTORY) != null and _button(view, HIDE) != null,
			"メッセージ窓からオート・スキップ・履歴・非表示を操作できる"):
		await _close(view)
		return false
	view._process(0.12)
	var before := _caption(view)
	_check(String(before.get("id", "")) == "first" and not view._stop_state.waiting
		and int(before.get("visible_characters", -1)) >= 0
		and int(before.get("visible_characters", -1)) < FIRST.length(), "開始直後は一行目を途中まで表示する")
	_click_view(view)
	var shown := _caption(view)
	if not _check(view._stop_state.waiting and is_equal_approx(view._clock, view._stops[0])
			and shown.get("id") == "first" and (shown.visible_characters < 0 or shown.visible_characters >= FIRST.length()),
			"表示途中のクリックで一行目を最後まで出し、待ちは解かない"):
		await _close(view)
		return false
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_state))
	_accept()
	_check(not view._stop_state.waiting and view._stop_state.next_stop == 1, "次の決定操作で初めて一行目から進む")
	if not await _history(view):
		await _close(view)
		return false
	await _close(view)
	_check(FileAccess.file_exists(_receipt), "通常再生の既読を試験用プロフィールに保存する")
	var settings: Dictionary = root.get_node("Bridge").settings
	var speed: Variant = settings.get("text_speed")
	settings["text_speed"] = 175
	view = _open(scene, "read_work", saved)
	_check(view._stop_state.waiting and is_equal_approx(view._clock, view._stops[0])
		and _caption(view).get("id") == "first", "保存したクリック待ちと表示中の台詞へ戻る")
	_check(is_equal_approx(view._clock, float(saved.shot_clock.t))
		and is_equal_approx(float(_state.shot_clock.text_speed), float(saved.shot_clock.text_speed)),
		"文字送りの設定を変えても保存した速さと停止点から再開する")
	await _close(view)
	settings["text_speed"] = speed
	return true


func _history(view: Control) -> bool:
	_button(view, HISTORY).pressed.emit()
	await process_frame
	var window := view.find_child("StoryDialogueHistoryWindow", true, false) as AcceptDialog
	if not _check(window != null and window.visible, "表示済みの台詞を履歴から開く"):
		return false
	var rows := window.find_child("StoryDialogueHistoryList", true, false) as ItemList
	var replay := window.find_child("StoryDialogueHistoryReplay", true, false) as Button
	if not _check(rows != null and rows.item_count > 0 and FIRST in rows.get_item_text(0) and replay != null,
			"履歴に台詞の本文と音声再生欄がある"):
		return false
	rows.select(0)
	rows.item_selected.emit(0)
	replay.pressed.emit()
	var audio := view.find_child("StoryDialogueHistoryVoice", true, false) as AudioStreamPlayer
	var wave := audio.stream as AudioStreamWAV if audio != null else null
	_check(wave != null and wave.mix_rate == 8000 and audio.playing, "履歴から同じ台詞の声を聞き直す")
	var capture := OS.get_environment("VAHREN_DIALOGUE_CONTROLS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "履歴を開いた再生画面を記録する")
	var at: float = view._clock
	var elapsed: float = view._stop_state.e
	var waiting: bool = view._stop_state.waiting
	view._process(0.8)
	_check(view._clock == at and view._stop_state.e == elapsed and view._stop_state.waiting == waiting,
		"履歴を開いている間は読み進めも待ち秒数も止まる")
	window.canceled.emit()
	await process_frame
	_check(not is_instance_valid(window) or not window.visible, "履歴を閉じて演出へ戻る")
	_check(not is_instance_valid(audio) or not audio.playing, "履歴を閉じると聞き直しの音を止める")
	return true


func _skip_resume(scene: Dictionary) -> void:
	var view := _open(scene, "read_work")
	_toggle(view, SKIP, true)
	_drive(view, 9.0)
	_check(view.flow.current_id == "shot" and view._stop_state.waiting and _caption(view).get("id") == "second",
		"同じ作品の既読だけを飛ばし、未読の二行目で止まる")
	_accept()
	_drive(view, 9.0)
	_check(view.flow.current_id == "choice" and not view.flow.context.has("choice"), "スキップは選択肢を自動で選ばない")
	await _close(view)
	view = _open(scene, "other_work")
	_toggle(view, SKIP, true)
	_drive(view, 6.0)
	_check(view.flow.current_id == "shot" and view._stop_state.waiting and _caption(view).get("id") == "first",
		"同じ台詞IDでも別の作品は未読として止める")
	await _close(view)

	var settings: Dictionary = root.get_node("Bridge").settings
	settings["skip_unread"] = true
	view = _open(scene, "skip_all_work")
	_toggle(view, SKIP, true)
	_drive(view, 9.0)
	_check(view.flow.current_id == "choice" and not view.flow.context.has("choice"),
		"設定を有効にしたときは未読も飛ばせるが選択肢は選ばない")
	await _close(view)
	settings["skip_unread"] = false

	var preview_receipt := _folder.path_join("preview.cfg")
	view = _open(scene, "preview_work", {}, true, preview_receipt)
	_drive(view, 2.0)
	_accept()
	_drive(view, 6.0)
	await _close(view)
	_check(not FileAccess.file_exists(preview_receipt), "作者の下見では既読を保存しない")


func _auto_message(scene: Dictionary) -> void:
	var view := _open(scene, "auto_work")
	_toggle(view, AUTO, true)
	_drive(view, 2.2)
	_check(view._stop_state.waiting and view._stop_state.next_stop == 0 and _caption(view).get("id") == "first",
		"文字が出終わっても一行目の3秒の声を待つ")
	_drive(view, 0.7)
	_check(view._stop_state.waiting and view._stop_state.next_stop == 0, "声が終わる0.1秒前も待ちを保つ")
	_drive(view, 0.5)
	_check(view._stop_state.next_stop >= 1, "声が終わった直後にオートが最初の待ちを進める")
	_drive(view, maxf(0.0, 4.25 - float(view._clock)))
	var partial := _caption(view)
	_check(partial.get("id") == "second" and view._stop_state.next_stop == 1 and not view._stop_state.waiting
		and int(partial.get("visible_characters", -1)) in range(SECOND.length()), "音声がない行も文字が出る前にオートで飛ばさない")
	_drive(view, 12.0)
	_check(view.flow.current_id == "choice" and not view.flow.context.has("choice"), "演出のオートは選択肢で止まる")
	await _close(view)


func _simple_dialogue() -> void:
	var doc := {"id": "simple", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "next": "choice", "lines": [
			{"speaker": "門番", "text": FIRST, "voice": _voice}, {"speaker": "舟番", "text": SECOND}]},
		_choice(), {"id": "end", "kind": "end", "text": "おわり"}]}
	var view := _open(doc, "simple_work")
	var text := view.find_child("ScenarioDialogueText", true, false) as Label
	if not _check(text != null and text.text == FIRST and _button(view, HIDE) != null, "簡易会話は最初の行と操作を表示する"):
		await _close(view)
		return
	_toggle(view, HIDE, true)
	_check(not text.is_visible_in_tree() and view.flow.current_id == "talk", "簡易会話の窓を隠しても場面は進まない")
	_check(view._dialogue_voice.stream_paused, "窓を隠している間は台詞の声も止める")
	_accept()
	_check(text.is_visible_in_tree() and _state.get("dialogue_index") == 0, "決定操作で同じ台詞を表示し直す")
	_check(not view._dialogue_voice.stream_paused, "窓を戻すと台詞の声を再開する")
	_toggle(view, AUTO, true)
	_drive(view, 2.2)
	_check(view.flow.current_id == "talk" and _state.get("dialogue_index") == 0, "簡易会話のオートも声を待つ")
	_drive(view, 10.0)
	_check(view.flow.current_id == "choice" and not view.flow.context.has("choice"), "簡易会話のオートも選択肢で止まる")
	await _close(view)


func _open(chapter: Dictionary, work: String, previous := {}, preview := false, receipt := "") -> Control:
	var view: Control = Player.new()
	view.dialogue_receipt_path = _receipt if receipt.is_empty() else receipt
	view.dialogue_work_id = work
	view.preview = preview
	root.add_child(view)
	view.changed.connect(func(state: Dictionary): _state = state)
	_check(view.begin(chapter, {}, previous), "会話の再生画面を開く")
	view.set_process(false)
	return view


func _close(view: Control) -> void:
	view.queue_free()
	await process_frame


func _click_view(view: Control) -> void:
	var at := view.get_global_rect().position + Vector2(400, 400)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		root.push_input(click, true)


func _accept() -> void:
	var action := InputEventAction.new()
	action.action = "ui_accept"
	action.pressed = true
	root.push_input(action)


func _drive(view: Control, seconds: float) -> void:
	for i in roundi(seconds * 20.0):
		view._process(0.05)


func _caption(view: Control) -> Dictionary:
	var captions: Array = view._canvas._pose.get("texts", [])
	return captions.front() if not captions.is_empty() else {}


func _button(parent: Node, id: String) -> BaseButton:
	return parent.find_child(id, true, false) as BaseButton


func _toggle(parent: Node, id: String, on: bool) -> void:
	var button := _button(parent, id)
	if button != null:
		button.button_pressed = on


func _message_event() -> Dictionary:
	return {"id": "message_trial", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "next": "choice", "shot": {"duration": 7.0, "tracks": [
			{"id": "first", "layer": 1, "kind": "text", "start": 0.0, "end": 4.0, "speaker": "門番", "voice": _voice,
				"properties": {"text": FIRST + "<p>", "align": "left", "reveal_speed": 12.0}},
			{"id": "second", "layer": 1, "kind": "text", "start": 4.0, "end": 7.0, "speaker": "舟番",
				"properties": {"text": SECOND + "<p>", "align": "left", "reveal_speed": 12.0}}]}},
		_choice(), {"id": "end", "kind": "end", "text": "おわり"}]}


func _choice() -> Dictionary:
	return {"id": "choice", "kind": "choice", "text": "舟を出しますか？",
		"options": [{"label": "出す", "value": "depart", "next": "end"}]}


func _wav(path: String) -> bool:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(48000)
	for i in 24000:
		data.encode_s16(i * 2, roundi(700.0 * sin(TAU * 220.0 * i / stream.mix_rate)))
	stream.data = data
	return stream.save_to_wav(path) == OK


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
