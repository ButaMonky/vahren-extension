# 移設した20行の会話を、別のゲーム選択から登録し、通常のタイトルと保存枠で遊ぶ。
extends "res://tests/editor_game_launcher.gd"

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const STORY := "night_dispatch"
const SHOT := "briefing"
const ROW_COUNT := 20
const SPEAKERS := ["ミオ", "トキ"]

var _folder := ""
var _game_id := ""
var _bridge: Node
var _rows: Array = []
var _protected_settings := {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_folder = OS.get_environment("VAHREN_DIALOGUE_RECEIVED").replace("\\", "/").simplify_path()
	_bridge = root.get_node("Bridge")
	_protected_settings = _bridge.settings.duplicate(true)
	if _check(_folder.is_absolute_path() and FileAccess.file_exists(_folder.path_join("game.json"))
			and not FileAccess.file_exists("user://read_lines.cfg"), "空の受取用プロフィールと移設したゲームを使う"):
		_bridge.settings["skip_unread"] = false
		_bridge.settings["text_speed"] = 100
		_bridge.settings["auto_wait"] = 0.15
		await _receive()
	_bridge.settings = _protected_settings
	_bridge.core = null
	await create_timer(0.25).timeout
	print("移設した20行の会話を通常タイトルで再生　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _receive() -> void:
	var launcher := await _launcher()
	if not _check(launcher != null and _press(launcher, "RegisterExistingGame"), "通常のゲーム選択からゲームの登録を開く"):
		return
	await process_frame
	var options := launcher.find_children("*", "FileDialog", true, false)
	if not _check(options.size() == 1, "登録する game.json のファイル選択を開く"):
		return
	var manifest := _folder.path_join("game.json")
	var package: Dictionary = Loader.load_json(manifest)
	if not _check(Catalog.game(package.get("id", "")).is_empty(), "受け取るゲームはこのプロフィールにまだ未登録"):
		return
	(options[0] as FileDialog).file_selected.emit(manifest)
	_game_id = launcher._selected
	var registered := Catalog.game(_game_id)
	if not _check(not registered.is_empty() and registered.manifest_path == manifest and registered.scenarios.size() == 1,
			"ゲームが移設先を参照して登録された"):
		return
	var game := await _launch(launcher)
	if game == null:
		return
	if not _check(not FileAccess.file_exists(_bridge.save_path(0)), "このゲーム専用の空のクイック枠を使う"):
		return
	var view := await _new_story(game)
	if view == null or not _verify_pack(game):
		return
	if not await _play_manual_half(view):
		return

	var tenth: Dictionary = _rows[9]
	var wait_time: float = view._clock
	_key(KEY_F5)
	var saved: Variant = Loader.load_json(_bridge.save_path(0))
	if not _check(saved is Dictionary and saved.story.event == STORY and saved.story.node == SHOT
			and saved.story.shot_clock.waiting and int(saved.story.shot_clock.next_stop) == 9
			and is_equal_approx(float(saved.story.shot_clock.t), wait_time), "10行目のクリック待ちをF5で保存"):
		return
	game = await _restart_title()
	if not _check(game != null and _press(game, "GameMenuContinue") and _press_text(game.dialog, "すばやく 0", true),
			"同じゲームの通常タイトルからF5枠を開く"):
		return
	view = game._story_view
	if not _check(view != null and view._stop_state.waiting and is_equal_approx(float(view._clock), wait_time)
			and _caption(view).get("id") == tenth.id, "同じ時刻・表情・台詞が出る10行目に復帰"):
		return
	view.set_process(false)
	for i in range(9, ROW_COUNT):
		if i != 9 and not _arrive_on_row(view, i):
			return
		if not _check(_matches(view, i, true), "%d行目の声・本文・話し手・表情に到達" % (i + 1)):
			return
		_accept()
	if not _finish_route(view, "灯台へ", "灯台の火を守った。"):
		return
	game = await _restart_title()
	if game == null:
		return
	view = await _new_story(game)
	if view == null:
		return
	_toggle(view, "StoryDialogueSkip", true)
	# 書き出した音声の間隔を含む台本の長さを上限にする。
	var frame_limit := ceili(float(view.flow.current().shot.duration) / 0.05) + ROW_COUNT + 2
	for _tick in frame_limit:
		if view.flow.current_id != SHOT:
			break
		view._process(0.05)
		if view._stop_state.waiting and _caption(view).get("id") == _rows[0].id:
			break
	if not _check(view.flow.current_id == "route", "再プレイでは20行を既読送りでき、行き先の選択では止まる"):
		return
	_finish_route(view, "船着場へ", "船着場に合図が届いた。")


func _launcher() -> Node:
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	return current_scene


func _launch(launcher: Node) -> Node:
	if not _check(_press(launcher, "GameSelect_" + _game_id) and _press(launcher, "LaunchSelectedGame"),
			"ゲーム選択から移設したゲームのタイトルを起動"):
		return null
	await scene_changed
	await process_frame
	var game := current_scene
	game.set_process(false)
	return game


func _restart_title() -> Node:
	_bridge.core = null
	var launcher := await _launcher()
	return await _launch(launcher)


func _new_story(game: Node) -> Control:
	if not _check(_press(game, "GameMenuNew") and _press(game, "GameFaction_ferrymen"),
			"通常タイトルの「はじめから」で渡し守を選ぶ"):
		return null
	await process_frame
	var view: Control = game._story_view
	if not _check(view != null and _bridge.core.story.get("event") == STORY and view.flow.current_id == SHOT,
			"渡し守の開始イベントから演出へ入る"):
		return null
	view.set_process(false)
	return view


func _verify_pack(game: Node) -> bool:
	var scene: Dictionary = game._story_view.flow.current()
	var art := {"background": 0, "portrait": 0}
	_rows = []
	for track: Dictionary in scene.shot.tracks:
		if track.kind == "text":
			_rows.append(track)
		elif art.has(track.kind):
			var path := Rig.image_path(Canvas.SOURCE_BASE, track.source)
			if not _check(_is_pack_asset(path), "背景または立ち絵が移設先の素材を使う　" + track.id):
				return false
			art[track.kind] += 1
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
	var windows: Array = scene.shot.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "message_window")
	if not _check(art.background >= 1 and art.portrait == 2 and _rows.size() == ROW_COUNT and windows.size() >= 1,
			"背景と二人の立ち絵、20行のテキストと窓を受け取る"):
		return false
	# 移設先から期待値を作らず、作者が修復する前の原稿と声に照らす。
	var before: Variant = Loader.load_json(_folder.get_base_dir().path_join("dialogue-before-repair.json"))
	if not _check(before is Array and before.size() == ROW_COUNT, "修復前の原稿20行と照合する"):
		return false
	var voices := {}
	var ids := {}
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var expected: Dictionary = before[i]
		var path := Rig.image_path(Canvas.SOURCE_BASE, row.get("voice", ""))
		if not _is_pack_asset(path) or not Canvas.load_audio(path) is AudioStreamWAV:
			return _check(false, "移設先で声を読めません　" + row.id)
		if not _check(row.id == expected.id and row.properties.text == expected.text
				and String(expected.text).ends_with("<p>") and row.speaker == expected.speaker
				and row.expressions == expected.expressions and FileAccess.get_sha256(path) == expected.sha256,
				"%d行目の本文・待ち・話者・表情・音源が修復前と一致する" % (i + 1)):
			return false
		voices[path] = true
		ids[row.id] = true
	return _check(voices.size() == ROW_COUNT and ids.size() == ROW_COUNT,
		"20行の別々のWAVと台詞IDを受け取る")


func _is_pack_asset(path: String) -> bool:
	var absolute := ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()
	return absolute.to_lower().begins_with(_folder.to_lower() + "/") and FileAccess.file_exists(absolute)


func _play_manual_half(view: Control) -> bool:
	_toggle(view, "StoryDialogueSkip", true)
	for _tick in 120:
		if view._stop_state.waiting:
			break
		view._process(0.05)
	view._process(1.0)
	if not _check(view._stop_state.waiting and _matches(view, 0, true), "未読への既読送りは1行目で止まる"):
		return false
	var capture := OS.get_environment("VAHREN_DIALOGUE_PLAY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "移設したゲームの通常再生画面を保存")
	_toggle(view, "StoryDialogueSkip", false)
	_accept()
	for i in range(1, 10):
		if not _arrive_on_row(view, i):
			return false
		if not _check(_matches(view, i, true), "%d行目の声・本文・話し手・表情に到達" % (i + 1)):
			return false
		if i == 1:
			if not await _use_history(view):
				return false
			_toggle(view, "StoryDialogueAuto", true)
			# この台詞の残り音声と読了時間から、オートが送る境界を独立に求める。
			var row: Dictionary = _rows[i]
			var voice := Canvas.load_audio(Rig.image_path(Canvas.SOURCE_BASE, row.voice))
			var remaining := voice.get_length() - (float(view._stops[i]) - float(row.start))
			var reading := float(_bridge.setting("auto_wait", 1.5)) + String(row.properties.text).trim_suffix("<p>").length() * 0.05
			var delay := maxf(reading, remaining)
			if not _check(is_equal_approx(view._shot_auto_delay(), delay),
					"下見後のオート待ちが読了と声の残りに合う 期待%.4f 実際%.4f" % [delay, view._shot_auto_delay()]):
				return false
			var waited: float = view._stop_state.waits[i]
			view._process(maxf(0.0, delay - waited - 0.025))
			if not _check(view._stop_state.waiting and view._stop_state.next_stop == i, "オートが声と表示の待ちを残す"):
				return false
			view._process(0.05)
			_toggle(view, "StoryDialogueAuto", false)
			if not _check(not view._stop_state.waiting and view._stop_state.next_stop == i + 1, "待った後だけオートで次へ送る"):
				return false
		elif i != 9:
			_accept()
	return true


func _arrive_on_row(view: Control, index: int) -> bool:
	if not _check(view.flow.current_id == SHOT and view._stops.size() == ROW_COUNT
			and view._stop_state.next_stop == index and not view._stop_state.waiting,
			"%d行目のクリック待ちへ移れる" % (index + 1)):
		return false
	var origin := float(_rows[index].start)
	var stop: float = view._stops[index]
	view._process(maxf(0.0, midpoint(origin, stop) - float(view._clock)))
	if not _check(_matches(view, index, false) and _voice_is_playing(view, index),
			"%d行目の途中で移設先の声が実際に鳴る" % (index + 1)):
		return false
	if not view._stop_state.waiting:
		_accept()
	if not view._stop_state.waiting:
		view._process(maxf(0.0, stop - float(view._clock)) + 0.000001)
	return _check(view._stop_state.waiting and is_equal_approx(float(view._clock), stop), "%d行目を全文表示して待つ" % (index + 1))


func midpoint(left: float, right: float) -> float:
	return left + minf(0.025, (right - left) * 0.5)


func _caption(view: Control) -> Dictionary:
	for frame: Dictionary in view._canvas._pose.get("texts", []):
		if frame.get("dialogue", false):
			return frame
	return {}


func _matches(view: Control, index: int, complete: bool) -> bool:
	var row: Dictionary = _rows[index]
	var frame := _caption(view)
	if frame.is_empty() or frame.id != row.id or frame.pose.text != String(row.properties.text).trim_suffix("<p>") or frame.speaker != SPEAKERS[index % 2] \
			or frame.voice != row.voice or (complete and frame.visible_characters != -1):
		return false
	var expressions: Dictionary = row.get("expressions", {})
	if expressions.is_empty():
		return false
	for id: String in expressions:
		var found := false
		for portrait: Dictionary in view._canvas._pose.get("portraits", []):
			if portrait.id == id and portrait.pose.expression == expressions[id] and _is_pack_asset(Rig.image_path(Canvas.SOURCE_BASE, portrait.source)):
				found = true
				break
		if not found:
			return false
	return true


func _voice_is_playing(view: Control, index: int) -> bool:
	var row: Dictionary = _rows[index]
	var id := "%d:%s%s" % [String(row.id).length(), row.id, Message.LINE_ID]
	var audio: AudioStreamPlayer = view._canvas._playing.get(id)
	return is_instance_valid(audio) and audio.stream is AudioStreamWAV and audio.playing


func _use_history(view: Control) -> bool:
	if not _check(_press(view, "StoryDialogueHistory"), "再生の下のボタンから会話履歴を開く"):
		return false
	await process_frame
	var history := view.find_child("StoryDialogueHistoryWindow", true, false) as AcceptDialog
	if not _check(history != null and history.visible, "会話の履歴が開く"):
		return false
	var rows := history.find_child("StoryDialogueHistoryList", true, false) as ItemList
	if not _check(rows != null and rows.item_count == 2 and String(_rows[0].properties.text).trim_suffix("<p>") in rows.get_item_text(0),
			"履歴に読んだ2行の順序と本文が出る"):
		return false
	rows.select(0)
	rows.item_selected.emit(0)
	if not _check(_press(history, "StoryDialogueHistoryReplay"), "履歴の一行目の声を再生する"):
		return false
	var audio := view.find_child("StoryDialogueHistoryVoice", true, false) as AudioStreamPlayer
	var clock: float = view._clock
	var age: float = view._stop_state.e
	view._process(0.5)
	if not _check(audio != null and audio.stream is AudioStreamWAV and audio.playing
			and view._clock == clock and view._stop_state.e == age, "履歴の試聴中も元の再生と待ち時間は止まる"):
		return false
	history.canceled.emit()
	await process_frame
	return _check(not audio.playing, "履歴を閉じると試聴の声が止まる")


func _finish_route(view: Control, option: String, ending: String) -> bool:
	var remaining: float = maxf(0.0, float(view.flow.current().shot.duration) - view._clock) if view.flow.current_id == SHOT else 0.0
	for _tick in ceili(remaining / 0.05) + 2:
		if view.flow.current_id != SHOT:
			break
		view._process(0.05)
	if not _check(view.flow.current_id == "route" and not view.flow.context.has("choice"), "会話を終えても行き先は自動で決まらない"):
		return false
	if not _check(_press_text(view, option), "行き先を選ぶ　" + option):
		return false
	return _check(view.flow.current().get("kind") == "end" and view.flow.current().get("text") == ending,
		"選んだ行き先の結末へ　" + ending)


func _toggle(parent: Node, id: String, on: bool) -> void:
	var button := parent.find_child(id, true, false) as CheckButton
	button.button_pressed = on


func _accept() -> void:
	var event := InputEventAction.new()
	event.action = "ui_accept"
	event.pressed = true
	root.push_input(event)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event)
