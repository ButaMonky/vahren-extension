# 再生する場面と、プレイヤーの操作を待つ場面を同じ演出画面で渡す。
extends Control

const Cuts := preload("cutscene_sample.gd")

signal changed(state: Dictionary)
signal finished
signal battle_requested(base: String)
signal abandoned  # 出撃できない戦闘場面から、勝敗を記録せずに物語を中断する（#1270）

const Flow := preload("scenario_event.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const WorldMapPreview := preload("scenario_world_map_preview.gd")
const StrategyData := preload("strategy_data.gd")
const Composition := preload("cutscene_composition.gd")
const Clock := preload("cutscene_clock.gd")
const MarkerAuto := preload("cutscene_marker_auto.gd")
const ChoicePlay := preload("cutscene_choice_play.gd")
const DialogueRead := preload("scenario_dialogue_read.gd")
const ScenePlayback := preload("cutscene_scene_playback.gd")
const ScriptInput := preload("cutscene_script_input.gd")
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "left", MOUSE_BUTTON_RIGHT: "right", MOUSE_BUTTON_MIDDLE: "middle"}
# コントローラーで話を進める時の、役割の名前 → 画面の操作（#2673 段階7d-3）。
const PAD_ACTIONS := {"ok": &"ui_accept", "up": &"ui_up", "down": &"ui_down", "left": &"ui_left", "right": &"ui_right"}
const PAD_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
const TEXT_CLICK_WAIT := "クリックで次へ"
const TEXT_SKIP_SHOT := "演出を飛ばす"
const TEXT_RESUME_FROM_TOP := "保存していた台詞が作品の今の版に見つからないため、この会話の最初から再開します。"

var flow := Flow.new()
var preview := false
var world_change_preview := ""
var world_change_map := {}
var project: Dictionary = {}
var dialogue_work_id := ""
var dialogue_receipt_path := "user://read_lines.cfg"
var resume_notice := ""  # #1283：保存した台詞が見つからず会話の頭から再開したときの知らせ（空なら知らせなし）
const TEXT_SHOT_RESUME_FROM_TOP := "保存していたクリック待ちが作品の今の版に見つからないため、この演出の最初から再開します。"
const TEXT_KIND_RESUME_FROM_TOP := "保存していた会話が作品の今の版にないため、この場面の最初から再開します。"
# #1249：選べる選択肢が1つもない場面（検査を通す前の古い作品）で、止まらずに戻る道を示す。
const TEXT_NO_CHOICE := "この場面には選べる選択肢がないため、先へ進めません（作品の作り途中の可能性があります）。\n［物語を中断して戦略地図へ］は選んだ値を記録せず、この物語の続きは進みません。"
var _shot_notice: Control  # #1281 #1313：再開のしかたを知らせる上部の札（次の場面で消す）
var _document := {}
var apply_player_audio_settings := false
var _canvas: Control
var _mouse := ScriptInput.Collector.new()  # #2673 段階7：スクリプトの input に渡すマウス・キー
var _behind := false  # 窓が後ろに回っている間はコントローラーを読まない
var _scene_serial := 0  # 場面・台詞を出し直した回数
const CHOICE_VISIBLE_ROWS := 3  # これより多い選択肢は一覧をスクロールする（#1254）
const CHOICE_ROW_HEIGHT := 36.0
const CHOICE_LONG_LABEL := 24  # これより長い文は折り返すので、一覧の窓に入れる
var _footer: VBoxContainer
var _footer_margin: MarginContainer
var _clock := 0.0
var _stops := PackedFloat64Array()
var _stop_state := Clock.State.new()
var _choice: ChoicePlay.Session  # 選択画面の帯で止まっている間だけある
var _choice_tracks := {}
# #1347：保存から再開した直後の最初の選択画面だけ、保存済みの決定を戻してよい（再開の印）。
var _resume_choice := false
var _scene_shot := {}
var _scene_playback: ScenePlayback
var _continue: Button
var _shot_active := false
var _dialogue_index := 0
var _dialogue_voice: AudioStreamPlayer
var _history_voice: AudioStreamPlayer
var _conversation_bar: HBoxContainer
var _auto: CheckButton
var _skip: CheckButton
var _history: AcceptDialog
var _hide_window: CheckButton
var _curtain := false
# 今の出来事がコントローラーの決定・十字から置き換えた操作か（#2673 段階7d-3）。
var _pad_action := false
var _ctrl_skip := false
var _receipt := DialogueRead.new()
var _lines_read: Array[Dictionary] = []
var _history_occurrences := {}
var _displayed_lines := {}
var _line := {}
var _line_node := ""
var _line_node_kind := ""
var _waiting_since := 0.0
var _voice_seconds := 0.0
var _message_scale := 1.0
var _stop_details: Array = []
var _has_messages := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas = Canvas.new()
	_canvas.apply_player_audio_settings = apply_player_audio_settings
	_canvas.script_sound = true  # 台本の効果音（#2673 段階7e）はゲームの演出画面で鳴らす。
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)
	_dialogue_voice = AudioStreamPlayer.new()
	_dialogue_voice.name = &"ScenarioDialogueVoice"
	add_child(_dialogue_voice)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_stop_dialogue_voice())
	_footer_margin = MarginContainer.new()
	_footer_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_footer_margin)
	_layout_footer(false)
	for side in ["left", "right", "top", "bottom"]:
		_footer_margin.add_theme_constant_override("margin_" + side, 22)
	var plate := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.10, 0.15, 0.94)
	for side in ["left", "right", "top", "bottom"]:
		style.set("content_margin_" + side, 12.0)
	plate.add_theme_stylebox_override("panel", style)
	_footer_margin.add_child(plate)
	_footer = VBoxContainer.new()
	plate.add_child(_footer)
	_history_voice = AudioStreamPlayer.new()
	_history_voice.name = &"StoryDialogueHistoryVoice"
	add_child(_history_voice)
	_make_conversation_bar()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	set_process(false)


func _exit_tree() -> void:
	_stop_dialogue_voice()


func begin(document: Dictionary, facts: Dictionary, previous := {}) -> bool:
	_document = document
	_line_node = ""
	_line_node_kind = ""
	_line = {}
	_lines_read.clear()
	_history_occurrences.clear()
	var owner := project if not project.is_empty() else {"events": [document]}
	_receipt.open("" if preview else dialogue_receipt_path, DialogueRead.work_key(owner, dialogue_work_id))
	var ok := flow.resume(document, previous) if not previous.is_empty() else flow.start(document, facts)
	resume_notice = ""
	var line_index: Variant = previous.get("dialogue_index", 0)
	# #1283：保存時の台詞の文面があれば、行番号より文面を優先して同じ台詞へ戻す（古いセーブは行番号のまま）。
	# #1312：話者も残っていれば、話者と文面の両方が同じ行だけを探す（別人の同じ文へ黙って戻らない）。
	var saved_text: Variant = previous.get("dialogue_text")
	var saved_speaker: Variant = previous.get("dialogue_speaker")
	if ok and saved_text is String and flow.current().get("kind") == "dialogue":
		var found := saved_line_index(Flow.dialogue_lines(flow.current()), saved_text, line_index,
			saved_speaker if saved_speaker is String else null)
		if found < 0:
			line_index = 0
			resume_notice = TEXT_RESUME_FROM_TOP
		else:
			line_index = found
	# #1281：保存時のクリック待ちの目印（識別名と時刻）。古いセーブには無い。
	var resume_stop := {}
	var saved_stop: Variant = previous.get("shot_stop_id")
	var saved_stop_time: Variant = previous.get("shot_stop_time")
	if ok and saved_stop is String and not saved_stop.is_empty() and (saved_stop_time is int or saved_stop_time is float) \
			and is_finite(float(saved_stop_time)):
		resume_stop = {"id": saved_stop, "time": float(saved_stop_time)}
	_show_current(previous.get("shot_clock", {}), line_index, resume_stop)
	# #1313：会話の途中で保存したのに、今の版では同じ場面IDが会話でなくなっていたら（結末・選択肢・戦闘・演出など）、
	# 黙って切り替えず、その場面の頭を表示したうえで上部に知らせる。セーブと作品は変えない。
	var current_kind: String = flow.current().get("kind", "")
	var missing_dialogue := (previous.has("dialogue_index") or previous.has("dialogue_text")) and current_kind != "dialogue"
	var missing_shot := not resume_stop.is_empty() and current_kind != "shot"
	if ok and flow.problem.is_empty() and (missing_dialogue or missing_shot):
		if is_instance_valid(_shot_notice):
			_shot_notice.queue_free()
		_show_shot_notice(TEXT_KIND_RESUME_FROM_TOP, &"ScenarioKindResumeNotice")
	return ok


# #1283：場面の中で保存時と同じ文面の行を探す。複数あれば保存時の行番号に最も近い行（同じ近さなら前の行）。
# #1312：saved_speaker（line_speaker_key の値）があれば、話者も同じ行だけを候補にする。
# null（話者を残していない古いセーブ）なら従来どおり文面だけで探す。見つからなければ -1。
static func saved_line_index(lines: Array, saved_text: String, saved_index: Variant, saved_speaker: Variant = null) -> int:
	var origin := 0
	if (saved_index is int or saved_index is float) and is_finite(float(saved_index)):
		origin = int(saved_index)
	var best := -1
	for i in lines.size():
		var line: Variant = lines[i]
		if line is Dictionary and line.get("text") is String and line.text == saved_text:
			if saved_speaker is String and line_speaker_key(line) != saved_speaker:
				continue
			if best < 0 or absi(i - origin) < absi(best - origin):
				best = i
	return best


# #1312：台詞の行の話者を見分ける文字列。人材ID（person）があれば「person:人材ID」、
# なければ話し手の名前で「speaker:名前」（語り手などで名前が空なら「speaker:」）。
# 人材の表示名が新しい版で直っても同じ人と分かるよう、人材IDを名前より優先する。
static func line_speaker_key(line: Dictionary) -> String:
	var person: Variant = line.get("person", "")
	if person is String and not person.is_empty():
		return "person:" + person
	var speaker: Variant = line.get("speaker", "")
	return "speaker:" + (speaker if speaker is String else "")


# #1281：クリック待ちを版をまたいで見分ける名前。台詞の待ちは「帯ID/行ID」、作者の目印は名前。
# 同じ時刻にまとめられた待ちは両方の名前を持つ。
static func stop_keys(marker: Dictionary) -> PackedStringArray:
	var keys := PackedStringArray()
	for key: String in marker.get("keys", []):
		if key.begins_with(ScenePlayback.SCENE_KEY):
			keys.append(key)
	if marker.has("text") and keys.is_empty():
		keys.append("text:%s/%s" % [str(marker.text), str(marker.get("index", 0))])
	var title: Variant = marker.get("name")
	if title is String and not title.is_empty():
		keys.append("stop:" + title)
	if marker.has("choice"):
		keys.append("choice:%s" % str(marker.choice))
	for key: String in marker.get("keys", []):
		if key not in keys:
			keys.append(key)
	return keys


# #1281：今の版の待ちの中から保存時と同じ名前の待ちを探す。複数あれば保存時の時刻に最も近い待ち
# （同じ近さなら前の待ち）。見つからなければ -1。
static func saved_stop_index(details: Array, saved_id: String, saved_time: float) -> int:
	var best := -1
	for i in details.size():
		var marker: Dictionary = details[i]
		if saved_id in stop_keys(marker):
			if best < 0 or absf(float(marker.time) - saved_time) < absf(float(details[best].time) - saved_time):
				best = i
	return best


# #1281：保存した再生位置を、今の版で同じ待ち（index）の位置へ移す。
# 待っている途中なら新しい時刻で待たせる。クリック済みなら、その待ちからの経過分だけ進んだ位置へ戻す
# （次の待ちは越えない）。それより後の待ちでは普通に止まる。
static func moved_stop_state(saved: Clock.State, stops: PackedFloat64Array, index: int,
		saved_time: float, duration: float) -> Clock.State:
	var moved := Clock.State.new()
	moved.duration = duration
	moved.waits.resize(stops.size())
	moved.shift = saved.shift
	moved.choices = saved.choices.duplicate()
	moved.t = stops[index]
	if saved.waiting:
		moved.next_stop = index
		moved.waiting = true
		if saved.next_stop >= 0 and saved.next_stop < saved.waits.size():
			moved.waits[index] = saved.waits[saved.next_stop]
	else:
		moved.next_stop = index + 1
		moved.t = minf(duration, stops[index] + maxf(0.0, saved.t - saved_time))
		if moved.next_stop < stops.size():
			moved.t = minf(moved.t, stops[moved.next_stop])
	moved.e = Clock.elapsed_at(stops, moved.waits, moved.t) + moved.shift
	return moved


# #1316：目印の名前を持たない古いセーブの待ちが、今の版の待ち（stops）と合うかを調べる。
# 待っている途中なら、保存時の時刻 t と同じ時刻（差が Clock.SAME_STOP 未満）の待ちの番号を返す。
# クリック済みなら越えた待ちの時刻は残っていないので、今の版で t までにある待ちの数が
# 保存時に越えた数（next_stop）と同じなら、最後に越えた待ちの番号を返す。合わなければ -1。
# まだどの待ちにも着いていないセーブ（未クリックかつ next_stop が0）は調べる対象にしない（呼ぶ側で除く）。
static func legacy_stop_index(saved: Clock.State, stops: PackedFloat64Array) -> int:
	if saved.waiting:
		for i in stops.size():
			if absf(stops[i] - saved.t) < Clock.SAME_STOP:
				return i
		return -1
	var passed := 0
	for stop in stops:
		if stop - saved.t < Clock.SAME_STOP:
			passed += 1
	return saved.next_stop - 1 if passed == saved.next_stop else -1


func _process(delta: float) -> void:
	_sync_legacy_voice_volume()
	if is_instance_valid(_history) or _curtain:
		return
	_mouse.tick(delta)
	_canvas.input_snapshot = _mouse.take()
	if _shot_active:
		var length := float(flow.current().shot.duration)
		var active_clock := _stop_state
		Clock.advance(_stop_state, _stops, length, delta)
		_apply_clock()
		if active_clock == _stop_state and _shot_active:
			_tick_choice(delta)
		if active_clock == _stop_state and _shot_active and _choice == null:
			var on_message := _on_message_wait()
			if on_message and not _stop_state.waiting and _skip_shot_wait() and not _line.ready:
				_reveal_current_line()
			if _stop_state.waiting and ((on_message and _skip_shot_wait()) or _auto_passes_stop()):
				_continue_shot()
	elif not _line.is_empty() and flow.current().get("kind") == "dialogue":
		_waiting_since += delta
		if _skip_line() or (_auto.button_pressed and not _ctrl_skip and _waiting_since >= _auto_delay()):
			_advance_dialogue(flow.current_id, _dialogue_index)


# #1281：保存した待ちを今の版で探して再生位置を合わせる。同じ位置ならそのまま。
# 見つからなければ黙って飛ばさず、演出の最初から再開して画面で知らせる。読み込んだ状態や台本は変えない。
func _resume_moved_stop(resume_stop: Dictionary, duration: float) -> void:
	var saved_time := float(resume_stop.time)
	var anchor := _stop_state.next_stop if _stop_state.waiting else _stop_state.next_stop - 1
	var found := saved_stop_index(_stop_details, String(resume_stop.id), saved_time)
	if found < 0:
		_stop_state = Clock.State.new()
		_show_shot_notice(TEXT_SHOT_RESUME_FROM_TOP)
	elif found != anchor or float(_stop_details[found].time) != saved_time:
		_stop_state = moved_stop_state(_stop_state, _stops, found, saved_time, duration)


# #1316：目印の名前がない古いセーブは、保存時の待ちが今の版の待ちと合うときだけ従来どおり戻す。
# 合わなければ（台本の待ちが動いた・消えた）、旧い位置で黙って続けず、演出の最初から再開して知らせる。
# 同じ時刻の待ちが前にずれた番号にあるときは、その番号の待ちで待たせる。読み込んだ状態や台本は変えない。
func _resume_legacy_stop(resume_clock: Dictionary, duration: float) -> void:
	var saved := Clock.State.from_dict(resume_clock, duration)
	if not saved.waiting and saved.next_stop <= 0:
		return
	var found := legacy_stop_index(saved, _stops)
	if found < 0:
		_stop_state = Clock.State.new()
		_show_shot_notice(TEXT_SHOT_RESUME_FROM_TOP)
	elif saved.waiting and found != saved.next_stop:
		_stop_state = moved_stop_state(saved, _stops, found, saved.t, duration)


# #1281：演出の上の端に、再開のしかたの知らせを出す（次の場面へ移るまで）。
# #1313：場面の種類が変わったときの知らせも、同じ置き場所に別の名前（id）で出す。
func _show_shot_notice(message: String, id: StringName = &"ScenarioShotResumeNotice") -> void:
	var plate := PanelContainer.new()
	plate.name = id
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	plate.offset_left = 22.0
	plate.offset_right = -22.0
	plate.offset_top = 22.0
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", 18)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plate.add_child(label)
	add_child(plate)
	_shot_notice = plate


func _apply_clock() -> void:
	_sync_choice()
	_clock = _stop_state.t
	var clock := {"e": _stop_state.e, "stops": _stops, "waits": _stop_state.waits,
		"play_loops": _stop_state.waiting and not _stop_state.finished, "scene": _scene_playback.root,
		"scene_time": _clock}
	if _has_messages:
		clock.text_speed = _message_scale
		if _stop_state.waiting:
			clock.message_waits = _message_stops()
		if _skip_line():
			clock.skip_voices = [[_line.get("path", []), _line.track]]
	_canvas.seek(_clock, not _stop_state.waiting and not _stop_state.finished, clock)
	if _has_messages:
		_observe_message()
	if _stop_state.finished:
		_advance()
	elif not _stops.is_empty() or _has_messages:
		if not _stops.is_empty():
			_continue.visible = _stop_state.waiting and _choice == null
			_continue.modulate.a = 0.55 + 0.45 * absf(cos(_stop_state.e * TAU))
		_emit_state()


func _continue_shot() -> void:
	if _shot_active and _stop_state.waiting and _choice == null:
		_release_shot_wait()
		_apply_clock()


# クリック済みの停止だけ時計に残し、次の候補を必要になったときに足す。
func _release_shot_wait() -> void:
	_mark_waiting_messages()
	var marker: Dictionary = _stop_details[_stop_state.next_stop]
	Clock.release(_stop_state)
	if _scene_playback.has_nested_stops and not _stop_state.finished:
		_append_scene_stop(_scene_playback.next_stop(_stop_state.t, marker))


# 既に通った停止と、次に止まる一箇所だけを時計へ渡す。
func _append_scene_stop(marker: Dictionary) -> void:
	if not marker.is_empty():
		_stop_details.append(marker)
		_stops.append(float(marker.time))


# 目印への移動では飛ばした周回を展開せず、移動先以降の候補を計算し直す。
func _seek_scene_stop(target: float) -> void:
	var kept := _stops.bsearch(target)
	_stops.resize(kept)
	_stop_details.resize(kept)
	_append_scene_stop(_scene_playback.next_stop(target))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_instance_valid(_history):
		return
	_track_mouse(event)
	var downs := _track_keys(event)
	# 決定・上下左右に使うコントローラーの出来事は GUI に流さない（会話の操作の枠が動かないように）。
	if _is_pad_advance_event(event):
		get_viewport().set_input_as_handled()
	if downs.is_empty():
		_handle_input(event)
		return
	# 台本は見るだけ。ゲームの部品が使った押下は、押していることだけ覚える。
	var hidden := _curtain
	var serial := _scene_serial
	var given := _pad_as_action(event, downs)
	_pad_action = given != event
	var used := _handle_input(given)
	_pad_action = false
	for change: Dictionary in downs:
		if hidden or used or serial != _scene_serial:
			_mouse.key_swallow(change.source, change.names)
		else:
			_mouse.key_press(change.source, change.names)


# コントローラーの下のボタン・十字ボタン・左スティックか。
static func _is_pad_advance_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.button_index in PAD_BUTTONS
	return event is InputEventJoypadMotion and (event.axis == JOY_AXIS_LEFT_X or event.axis == JOY_AXIS_LEFT_Y)


# コントローラーの新しい押下は、キーボードと同じ道を通せる Action に置き換える。倒し続け・揺れは元のまま。
func _pad_as_action(event: InputEvent, downs: Array) -> InputEvent:
	if not _is_pad_advance_event(event):
		return event
	for change: Dictionary in downs:
		if not _mouse.is_new_source(change.source):
			continue
		for name: String in change.names:
			if PAD_ACTIONS.has(name):
				var action := InputEventAction.new()
				action.action = PAD_ACTIONS[name]
				action.pressed = true
				return action
	return event


# コントローラーを抜くと離した合図が来ないので、押しているキーを全部離す。
func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected:
		_mouse.release_keys()


# 離した合図とスティックの値はここで反映し、押した合図を返す。出来事は消費しない。
func _track_keys(event: InputEvent) -> Array:
	var downs: Array = []
	if _behind and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return downs
	if event is InputEventJoypadMotion:
		_mouse.axis(event.device, event.axis, event.axis_value)
	for change: Dictionary in ScriptInput.key_change(event):
		if change.down:
			downs.append(change)
		else:
			_mouse.key_release(change.source)
	return downs


# ゲームの操作。選択画面か会話の操作の枠がキーを使ったら true。
func _handle_input(event: InputEvent) -> bool:
	if _choice != null and _choice_input(event):
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventKey and event.keycode == KEY_CTRL:
		_ctrl_skip = event.pressed
	if _conversation_bar.visible and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			_hide_window.button_pressed = not _curtain
			return false
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not _lines_read.is_empty():
			get_viewport().set_input_as_handled()
			_open_dialogue_history()
			return false
	var focus := get_viewport().gui_get_focus_owner()
	# コントローラーの決定は会話の操作の枠を押せないので、枠があっても話を進める・窓を戻す。
	var focused_control := not _pad_action and focus != null and _conversation_bar.is_ancestor_of(focus)
	if not focused_control and not event.is_echo() and event.is_action_pressed("ui_accept") and _accept_dialogue_action():
		get_viewport().set_input_as_handled()
	elif _conversation_bar.visible and event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_DELETE:
		get_viewport().set_input_as_handled()
		_hide_window.button_pressed = not _curtain
	return focused_control and event.is_action("ui_accept")


# スクリプトの input に渡す位置と「離した」。出来事は消費しない。
func _track_mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse.move(_canvas.stage_point(event.global_position), _canvas.stage_inside(event.global_position))
	elif event is InputEventMouseButton and not event.pressed and MOUSE_NAMES.has(event.button_index):
		_mouse.release(MOUSE_NAMES[event.button_index])


# 押したまま別の画面へ移った時などに、ボタンを離し、古い pressed・released を捨てる。
func _drop_mouse_buttons() -> void:
	_mouse.release_all()
	_mouse.take()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse.leave()
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_behind = true
			_mouse.leave()
			_mouse.release_keys()
		NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN:
			_behind = false
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				_mouse.leave()
				_mouse.release_keys()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or is_instance_valid(_history):
		return
	# 台本が読む押下。話を進める処理より前に集める。「窓を隠す」を解くクリックは数えない。
	if not _curtain and MOUSE_NAMES.has(event.button_index):
		_mouse.move(_canvas.stage_point(event.global_position), _canvas.stage_inside(event.global_position))
		_mouse.press(MOUSE_NAMES[event.button_index], _canvas.stage_point(event.global_position))
	if event.button_index == MOUSE_BUTTON_LEFT and _accept_dialogue_action():
		accept_event()


# ---- 演出の中の選択画面（帯 choice）：止まっている間だけ選べる ----

func _choice_marker() -> Dictionary:
	if _shot_active and _stop_state.waiting and _stop_state.next_stop < _stop_details.size():
		var marker: Dictionary = _stop_details[_stop_state.next_stop]
		if marker.has("choice") and _choice_tracks.has(marker.choice):
			return marker
	return {}


# 選択画面の帯で止まったらカーソルを用意し、離れたら片づける。
func _sync_choice() -> void:
	var marker := _choice_marker()
	if marker.is_empty():
		if _choice != null:
			_choice = null
			_canvas.set_choice_state({})
		return
	if _choice == null or _choice.band != marker.choice:
		_choice = ChoicePlay.open(_choice_tracks[marker.choice])
		_restore_or_clear_choice(_choice_tracks[marker.choice])
	_canvas.set_choice_state({"track": _choice.band, "cursor": _choice.cursor, "selected": _choice.selected})


# #1347：選択画面を開いたときの結果の扱い。
# 保存から再開した直後で、保存に「この選択画面の結果」が残っていれば決定済みとして戻す
# （決めた後、目印へ移る前に保存した場合）。結果と履歴は記録し直さず、選んだ見た目の待ちから続ける。
# それ以外（初めて着いた・目印で戻って同じ選択画面にまた着いた）は、前の決定を保存の中の
# 「待っている選択画面の結果」に残さない。こうしておくと、再開時に結果があれば決定済みと見分けられる。
# 物語の条件が読む context.choice_results は消さない（前の決定は選び直すまで有効）。
func _restore_or_clear_choice(track: Dictionary) -> void:
	var key := ChoicePlay.result_name(track)
	var saved: Variant = _stop_state.choices.get(key)
	var results: Variant = flow.context.get("choice_results")
	if _resume_choice and saved is String and results is Dictionary and results.get(key) == saved:
		var items: Array = track.get("items", [])
		for index in items.size():
			if items[index] is Dictionary and String(items[index].get("value", "")) == saved:
				_choice.cursor = index
				_choice.selected = index
				_choice.timer = 0.0
				_choice.wait = ChoicePlay.selected_seconds(track, index)
				return
	_stop_state.choices.erase(key)


static func is_choice_control(event: InputEvent) -> bool:
	return ChoicePlay.is_control(event)


func _choice_input(event: InputEvent) -> bool:
	return ChoicePlay.handle_input(_choice, _choice_tracks[_choice.band], _canvas, event, _sync_choice, _choose_item)


# 決めた項目の結果を残し、「選んだ」の見た目の秒数だけ止まったまま待つ。
func _choose_item(index: int) -> void:
	var track: Dictionary = _choice_tracks[_choice.band]
	var item: Dictionary = track.items[index]
	_choice.selected = index
	_choice.timer = 0.0
	_choice.wait = ChoicePlay.selected_seconds(track, index)
	_stop_state.choices[ChoicePlay.result_name(track)] = String(item.value)
	var results: Dictionary = flow.context.get("choice_results", {}) if flow.context.get("choice_results") is Dictionary else {}
	results[ChoicePlay.result_name(track)] = String(item.value)
	flow.context["choice_results"] = results
	_lines_read.append({"track": _choice.band, "id": String(item.id), "speaker": "選択",
		"text": "選んだ：%s" % String(item.get("label", "")), "voice": ""})
	_sync_choice()
	# #1347：決めた直後に保存しても決定が入るよう、すぐ今の状態を知らせる。
	_emit_state()


func _tick_choice(delta: float) -> void:
	if _choice == null or not _choice.is_decided():
		return
	_choice.timer += delta
	if _choice.timer < _choice.wait:
		return
	var track: Dictionary = _choice_tracks[_choice.band]
	var goto := String(track.items[_choice.selected].get("goto", ""))
	var target := Clock.label_time(_scene_shot, goto) if not goto.is_empty() else -1.0
	_choice = null
	_canvas.set_choice_state({})
	if target >= 0.0:
		_mark_waiting_messages()
		if _scene_playback.has_nested_stops:
			_seek_scene_stop(target)
		Clock.jump(_stop_state, _stops, target)
	else:
		_release_shot_wait()
	_apply_clock()


# 文字送りの途中では、その台詞の待ちまで時計を進める。次の操作で待ちを解除する。
func _accept_dialogue_action() -> bool:
	if _curtain:
		_hide_window.button_pressed = false
		return true
	if _shot_active:
		if _stop_state.waiting:
			_continue_shot()
			return true
		if not _line.is_empty() and not _line.ready and _on_message_wait():
			return _reveal_current_line()
	elif not _line.is_empty() and flow.current().get("kind") == "dialogue":
		_advance_dialogue(flow.current_id, _dialogue_index)
		return true
	return false


# 途中で手動の目印を越えずに、今回の自動待ちへ移る。
func _reveal_current_line() -> bool:
	var next := _stops[_stop_state.next_stop]
	if next < _stop_state.t:
		return false
	Clock.advance(_stop_state, _stops, float(flow.current().shot.duration), next - _stop_state.t)
	_apply_clock()
	return true


func _emit_state() -> void:
	var state := {"event": _document.get("id", ""), "node": flow.current_id, "context": flow.context.duplicate(true)}
	if _shot_active and (not _stops.is_empty() or _has_messages):
		state.shot_clock = _stop_state.to_dict()
		if _has_messages:
			state.shot_clock.text_speed = _message_scale
		# #1281：新しい版で目印が動いても同じ待ちを探せるよう、待っている（または最後に越えた）待ちの名前と時刻を残す。
		var anchor := _stop_state.next_stop if _stop_state.waiting else _stop_state.next_stop - 1
		if _scene_playback.has_nested_stops:
			state.shot_clock.scene_times = Array(_stops.slice(0, anchor + 1))
		if anchor >= 0 and anchor < _stop_details.size():
			if _scene_playback.has_nested_stops:
				state.shot_clock.scene_search = _stop_details[anchor].get("search", {})
			var keys := stop_keys(_stop_details[anchor])
			if not keys.is_empty():
				state.shot_stop_id = keys[0]
				state.shot_stop_time = float(_stop_details[anchor].time)
	if flow.problem.is_empty() and flow.current().get("kind") == "dialogue":
		state.dialogue_index = _dialogue_index
		# #1283：作品が新しい版になって行がずれても、同じ台詞を探せるよう文面も残す。
		var lines := Flow.dialogue_lines(flow.current())
		var text: Variant = lines[_dialogue_index].get("text") if _dialogue_index < lines.size() and lines[_dialogue_index] is Dictionary else null
		if text is String:
			state.dialogue_text = text
			# #1312：同じ文を別の人が言う行と取り違えないよう、話者も残す。
			state.dialogue_speaker = line_speaker_key(lines[_dialogue_index])
	changed.emit(state)


func _advance() -> void:
	# 選択画面は「演出を飛ばす」でも飛ばさない（作者決定 2026-12-11）。
	if _choice != null and not _choice.is_decided():
		return
	flow.next()
	_show_current()


func _show_current(resume_clock: Dictionary = {}, dialogue_index: Variant = 0, resume_stop: Dictionary = {}) -> void:
	_stop_dialogue_voice()
	if is_instance_valid(_shot_notice):
		_shot_notice.queue_free()
	_shot_notice = null
	var node := flow.current()
	if _line_node != String(node.get("id", "")):
		_line_node = String(node.get("id", ""))
		var next_kind := String(node.get("kind", ""))
		# 同じイベントの連続した簡易会話だけは、実際に表示した行を残す。
		if _line_node_kind != "dialogue" or next_kind != "dialogue":
			_lines_read.clear()
			_history_occurrences.clear()
		_line_node_kind = next_kind
	_line = {}
	_displayed_lines.clear()
	_conversation_bar.hide()
	_hide_window.set_pressed_no_signal(false)
	_set_dialogue_hidden(false)
	_has_messages = false
	var was_playing := _shot_active
	_shot_active = false
	set_process(false)
	if was_playing:
		_canvas.seek(_clock)
	# 次の場面の最初のコマが、前の場面の回数を読まないようにする。
	_scene_serial += 1
	_mouse.reset()
	_canvas.input_snapshot = _mouse.peek()
	for child in _footer.get_children():
		_footer.remove_child(child)
		child.queue_free()
	_layout_footer(false)
	_continue = null
	if node.get("kind") not in ["shot", "dialogue"] or not flow.problem.is_empty():
		_emit_state()
	if not flow.problem.is_empty():
		_text(flow.problem)
		_button("閉じる", func(): finished.emit())
		return
	if preview and not world_change_preview.is_empty():
		_show_world_change_preview(world_change_preview)
		world_change_preview = ""
	if preview and not world_change_map.is_empty():
		var compare := _button("地図で変更前・変更後を比べる…", _open_world_comparison.bind(world_change_map))
		compare.name = &"ScenarioWorldMapCompare"
		compare.set_meta("change", world_change_map)
		world_change_map = {}
	match node.get("kind", ""):
		"shot":
			var owner := project if not project.is_empty() else {"events": [_document]}
			var origin := {"event": _document.get("id", ""), "node": node.id}
			var resolved := Composition.resolve(node.shot, owner, origin)
			if not resolved.problem.is_empty():
				if not resume_stop.is_empty():
					_show_shot_notice(TEXT_SHOT_RESUME_FROM_TOP)
				_emit_state()
				_text(resolved.problem)
				_button("次へ", _advance)
				return
			var scene := Cuts.upgrade_layer_order(resolved.shot)
			_scene_shot = scene
			_choice = null
			_choice_tracks.clear()
			for track: Dictionary in scene.tracks:
				if track.kind == "choice":
					_choice_tracks[track.id] = track
			_canvas.present(scene)
			_layout_footer(true)
			var selected_speed := float(_setting("text_speed", 100)) / 100.0 if resume_clock.is_empty() else 1.0
			_message_scale = clampf(float(resume_clock.get("text_speed", selected_speed)) if not preview else 1.0, 0.5, 2.0)
			_scene_playback = ScenePlayback.new(scene, origin, _message_scale)
			_has_messages = _scene_playback.has_messages
			if _has_messages or MarkerAuto.has_auto(scene):
				_show_conversation_bar()
			_prepare_shot_clock(resume_clock, resume_stop, float(scene.duration))
			_shot_active = true
			set_process(true)
			# #1347：保存から戻した直後の1回だけ、選択画面の決定を保存から戻してよい。
			_resume_choice = not resume_clock.is_empty()
			if not _stops.is_empty():
				_continue = _button("▼", _continue_shot)
				_continue.tooltip_text = TEXT_CLICK_WAIT
				_button(TEXT_SKIP_SHOT, _advance)
				Clock.advance(_stop_state, _stops, float(resolved.shot.duration), 0.0)
				_apply_clock()
			else:
				_button("次へ", _advance)
				if _has_messages:
					Clock.advance(_stop_state, _stops, float(resolved.shot.duration), 0.0)
					_apply_clock()
				else:
					_clock = 0.0
					_emit_state()
			_resume_choice = false
		"dialogue":
			_show_dialogue(node, dialogue_index)
		"choice":
			_text(node.text)
			var shown: Array[int] = []
			for index in node.options.size():
				# #1223：文字が空の選択肢は、空白のボタンとしてプレイヤーに押させない。
				if not Flow.is_blank_label(node.options[index].label):
					shown.append(index)
			# #1249：選べる選択肢が1つもない古い作品では、止まったままにせず理由と戻り先を示す（勝敗や選んだ値は記録しない）。
			if shown.is_empty():
				if preview:
					_text("この場面には選べる選択肢がないため、先へ進めません。\n［編集に戻る］で下見を終了します。", 18, &"StoryNoChoiceReason")
					var back := _button("編集に戻る", func(): finished.emit(), CONNECT_ONE_SHOT)
					back.name = &"StoryNoChoiceAuthorReturn"
					return
				_text(TEXT_NO_CHOICE, 18, &"StoryNoChoiceReason")
				if not preview:
					var stop := _button("物語を中断して戦略地図へ", func(): abandoned.emit())
					stop.name = &"StoryNoChoiceAbandon"
					stop.tooltip_text = "選んだ値は記録せず、この物語の続き（後の場面や次の章）は進みません。"
				return
			# #1254：選択肢が多いときは、窓の中だけをスクロールして全件を選べるようにする。
			var holder: Container = null
			# 長い選択肢（折り返して何行にもなる）も、同じ上限の窓に入れる（#1256）。
			var long_label := shown.any(func(i: int) -> bool: return String(node.options[i].label).length() > CHOICE_LONG_LABEL)
			var scroll: ScrollContainer = null
			if shown.size() > CHOICE_VISIBLE_ROWS or long_label:
				scroll = ScrollContainer.new()
				scroll.name = &"StoryChoiceScroll"
				scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
				scroll.follow_focus = true
				scroll.custom_minimum_size.y = CHOICE_ROW_HEIGHT
				_footer.add_child(scroll)
				holder = VBoxContainer.new()
				holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				scroll.add_child(holder)
			for index in shown:
				var choice_button := _button(node.options[index].label, func():
					flow.choose(index)
					_show_current(), 0, holder)
				# #1256：長い選択肢は画面の幅で折り返し、末尾まで読めるようにする。
				choice_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				choice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				choice_button.tooltip_text = String(node.options[index].label)
			if scroll != null:
				_fit_choice_scroll.call_deferred(scroll, holder)
		"battle":
			_text(String(node.get("text", "戦略地図に戻り、指定された拠点へ出撃してください。")))
			if preview:
				_button("勝利した場合", resolve_battle.bind(true))
				_button("敗北した場合", resolve_battle.bind(false))
				_button("撤退した場合", resolve_battle.bind(false, true))
				_button("時間切れ（攻め側）", resolve_battle.bind(false, false, true))
				_button("時間切れ（守り側）", resolve_battle.bind(true, false, true))
			else:
				_button("戦略地図へ", func(): battle_requested.emit(node.base))
		"end":
			_text(node.get("text", ""))
			_button("閉じる", func(): finished.emit())
		_:
			finished.emit()


# #1270：出撃先へ出撃できない理由を示し、何も変えずに戦闘場面へ戻るか、物語を中断して地図へ戻るかを選ばせる。
# どちらも勝敗を記録せず、勝った後・負けた後の場面や次章へは進まない。
# 既存の最上位の待ちと、必要な周回だけ検索する入れ子の待ちを同じ時計に渡す。
func _prepare_shot_clock(resume_clock: Dictionary, resume_stop: Dictionary, duration: float) -> void:
	_stops.clear()
	_stop_details.clear()
	_stop_state = Clock.State.from_dict(resume_clock, duration)
	if _scene_playback.has_nested_stops:
		_restore_scene_clock(resume_clock, resume_stop, duration)
		return
	for marker: Dictionary in _scene_playback.root_stops():
		_append_scene_stop(marker)
	if not resume_clock.is_empty():
		if not resume_stop.is_empty():
			_resume_moved_stop(resume_stop, duration)
		else:
			_resume_legacy_stop(resume_clock, duration)
	if _stop_state.next_stop < 0 or _stop_state.next_stop > _stops.size() \
			or (_stop_state.waiting and _stop_state.next_stop == _stops.size()):
		_stop_state = Clock.State.new()


# 版が同じ停止ではそれ以前の経過を戻し、位置が動いた停止は新しい時刻で待たせる。
func _restore_scene_clock(resume_clock: Dictionary, resume_stop: Dictionary, duration: float) -> void:
	var saved := _stop_state
	var anchor := saved.next_stop if saved.waiting else saved.next_stop - 1
	if anchor < 0 and resume_stop.is_empty():
		if saved.next_stop < 0 or not is_finite(saved.t):
			_stop_state = Clock.State.new()
		_append_scene_stop(_scene_playback.next_stop(_stop_state.t))
		return
	var previous: Variant = resume_clock.get("scene_times", [])
	var marker := {}
	var saved_time := saved.t
	if not resume_stop.is_empty():
		saved_time = resume_stop.time
		var search: Variant = resume_clock.get("scene_search", {})
		marker = _scene_playback.find_stop(resume_stop.id, saved_time, search if search is Dictionary else {})
	if not resume_clock.has("scene_times"):
		var root_markers := _scene_playback.root_stops()
		var root_times := PackedFloat64Array()
		for root_marker: Dictionary in root_markers:
			root_times.append(float(root_marker.time))
		var index := legacy_stop_index(saved, root_times) if resume_stop.is_empty() else saved_stop_index(root_markers, resume_stop.id, saved_time)
		if index >= 0:
			if resume_stop.is_empty():
				saved_time = root_times[index]
				marker = _scene_playback.find_stop(stop_keys(root_markers[index])[0], saved_time)
			if index == anchor:
				previous = Array(root_times.slice(0, index + 1))
	if marker.is_empty():
		_stop_state = Clock.State.new()
		_append_scene_stop(_scene_playback.next_stop(0.0))
		_show_shot_notice(TEXT_SHOT_RESUME_FROM_TOP)
		return
	var same_time := ScenePlayback.same_time(float(marker.time), saved_time)
	if same_time and previous is Array and previous.size() == anchor + 1:
		var last := -INF
		for i in anchor:
			var time: Variant = previous[i]
			if (not time is float and not time is int) or not is_finite(float(time)) or float(time) < last or float(time) > saved_time:
				break
			_append_scene_stop({"time": float(time)})
			last = float(time)
	_append_scene_stop(marker)
	var restored_index := _stops.size() - 1
	if not saved.waiting:
		_append_scene_stop(_scene_playback.next_stop(float(marker.time), marker))
	if same_time and restored_index == anchor and (saved.waiting or restored_index + 1 >= _stops.size() or saved.t <= _stops[restored_index + 1]):
		if saved.waiting:
			saved.t = float(marker.time)
		return
	_stop_state = moved_stop_state(saved, _stops, restored_index, saved_time, duration)


func show_blocked_battle(reason: String) -> void:
	if flow.current().get("kind") != "battle":
		return
	for child in _footer.get_children():
		_footer.remove_child(child)
		child.queue_free()
	_layout_footer(false)
	_continue = null
	_text(reason)
	_button("戦闘の場面に戻る", _show_current).name = &"StoryBlockedBattleBack"
	var stop := _button("物語を中断して戦略地図へ", func(): abandoned.emit())
	stop.name = &"StoryBlockedBattleAbandon"
	stop.tooltip_text = "勝敗は記録せず、この物語の続き（戦闘の後の場面や次の章）は進みません。"


func _show_dialogue(node: Dictionary, index: Variant) -> void:
	var lines := Flow.dialogue_lines(node)
	_dialogue_index = 0
	# JSONの数値も受け付け、台詞が削られた作品では残っている最後の行まで戻す。
	if (index is int or index is float) and is_finite(float(index)) and floorf(float(index)) == float(index):
		_dialogue_index = int(clampf(float(index), 0.0, lines.size() - 1))
	var line: Dictionary = lines[_dialogue_index]
	var person := Flow.dialogue_person(line, project)
	var portrait := _dialogue_portrait(person, line.get("expression", ""))
	var content := _footer if portrait == null else _layout_dialogue_portrait(portrait, line.get("portrait_side", "left"))
	if not resume_notice.is_empty():
		# #1283：台詞を黙って飛ばさず会話の頭から再開したことを、再開した最初の行でだけ知らせる。
		_text(resume_notice, 18, &"ScenarioDialogueResumeNotice", content)
		resume_notice = ""
	var speaker: Variant = person.get("name", "")
	var displayed: String = speaker if speaker is String and not speaker.is_empty() else line.speaker
	_text(displayed, 23, &"ScenarioDialogueSpeaker", content)
	_text(line.text, 20, &"ScenarioDialogueText", content)
	var next := _button("次へ", _advance_dialogue.bind(node.id, _dialogue_index), CONNECT_ONE_SHOT, content)
	next.name = &"ScenarioDialogueNext"
	_enter_dialogue_line({"track": "dialogue", "id": "%d:%s" % [_dialogue_index, String(line.text).sha256_text()], "speaker": displayed,
		"text": line.text, "voice": line.get("voice", ""), "ready": true})
	_show_conversation_bar()
	if not _skip_line():
		_play_dialogue_voice(_line.voice)
	_voice_seconds = _dialogue_voice.stream.get_length() if _dialogue_voice.stream != null else 0.0
	set_process(true)
	_emit_state()


# 台詞の帯を再生するときと簡易会話で、同じ操作を同じ場所に出す。
func _make_conversation_bar() -> void:
	_conversation_bar = HBoxContainer.new()
	add_child(_conversation_bar)
	_conversation_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_conversation_bar.offset_left = -422.0
	_conversation_bar.offset_top = -51.0
	_conversation_bar.offset_right = -22.0
	_conversation_bar.offset_bottom = -15.0
	_conversation_bar.alignment = BoxContainer.ALIGNMENT_END
	_auto = _conversation_toggle("StoryDialogueAuto", "オート", "文字と声を待って次へ進みます。")
	_skip = _conversation_toggle("StoryDialogueSkip", "既読送り", "既読の台詞を送ります。Ctrlを押している間も使えます。")
	_auto.toggled.connect(func(on: bool):
		if on:
			_skip.set_pressed_no_signal(false))
	_skip.toggled.connect(func(on: bool):
		if on:
			_auto.set_pressed_no_signal(false))
	_button("履歴", _open_dialogue_history, 0, _conversation_bar).name = &"StoryDialogueHistory"
	_hide_window = _conversation_toggle("StoryDialogueHide", "窓を隠す", "右クリックまたはDeleteでも切り替えられます。")
	_hide_window.toggled.connect(_set_dialogue_hidden)
	_conversation_bar.hide()


func _conversation_toggle(id: String, title: String, tip: String) -> CheckButton:
	var control := CheckButton.new()
	control.name = id
	control.text = title
	control.tooltip_text = tip
	_conversation_bar.add_child(control)
	return control


func _show_conversation_bar() -> void:
	_footer_margin.offset_bottom = -47.0
	_footer_margin.offset_top -= 47.0
	_conversation_bar.show()


func _set_dialogue_hidden(hidden: bool) -> void:
	_curtain = hidden
	# 場面の出し直し（hidden=false）では離さない。押したままのキーは reset() が数えない扱いにする。
	if hidden:
		_mouse.release_keys()
	_drop_mouse_buttons()
	_canvas.set_dialogue_hidden(hidden)
	_footer_margin.visible = not hidden
	_hide_window.text = "窓を戻す" if hidden else "窓を隠す"
	_pause_conversation_audio()


# 現在または次の停止に含まれる台詞。作者が置いた目印だけの停止は手動で進める。
func _message_stops() -> Array:
	if _stop_state.next_stop < _stop_details.size():
		return _stop_details[_stop_state.next_stop].get("messages", [])
	return []


# 描画と停止検索が同じ道筋と帯を指すかを確かめる。
func _line_matches_stop(line: Dictionary, stop: Dictionary) -> bool:
	return line.get("path", []) == stop.path and line.get("track") == stop.track


# 台本の待ち位置と表示中の台詞が同じものかを調べる。
func _on_message_wait() -> bool:
	return not _line.is_empty() and _message_stops().any(func(stop: Dictionary) -> bool: return _line_matches_stop(_line, stop))


# 履歴には表示された各配置を一度ずつ記録し、送りには今止まる台詞を優先する。
func _observe_message() -> void:
	var current := {}
	var selected_wait := false
	var visible := {}
	var stops := _message_stops()
	for frame: Dictionary in _canvas._dialogue_frames:
		var occurrence := [frame.path, frame.id, frame.line_id]
		var line := {"track": frame.id, "id": frame.line_id, "speaker": frame.speaker,
			"text": frame.pose.text, "voice": frame.voice, "ready": frame.visible_characters == -1,
			"wait": frame.wait, "path": frame.path, "source": frame.source_line, "arrived": frame.arrived,
			"voice_offset": frame.get("voice_offset", 0.0)}
		line.seen = _receipt.is_scene_seen(line.source, line.track, line.id)
		var on_stop := false
		for stop: Dictionary in stops:
			if _line_matches_stop(line, stop):
				line.seen = _receipt.is_scene_seen(line.source, line.track, line.id, stop.index)
				on_stop = true
				break
		if on_stop or not selected_wait:
			current = line
			selected_wait = on_stop
		visible[occurrence] = line
		if not _history_occurrences.has(occurrence):
			_history_occurrences[occurrence] = true
			_lines_read.append(line.duplicate())
	for occurrence: Array in _displayed_lines:
		var past: Dictionary = _displayed_lines[occurrence]
		if not visible.has(occurrence) and past.wait == "none" and past.ready:
			_receipt.mark_scene(past.source, past.track, past.id)
	_displayed_lines = visible
	_line = current
	if _skip_shot_wait():
		_canvas.stop_message_voice(_line.track, _line.id, _line.path)


# 同じ停止に含まれる全ての台詞を確認してから既読送りする。
func _skip_shot_wait() -> bool:
	if _line.is_empty() or not (_ctrl_skip or _skip.button_pressed):
		return false
	var stops := _message_stops()
	if stops.size() <= 1:
		return _skip_line()
	for stop: Dictionary in stops:
		if not _receipt.is_scene_seen(stop.source, stop.track, Cuts.Message.LINE_ID, stop.index):
			return false
	return true


# 描かれた配置で、今の停止まで表示された行だけを既読にする。
func _mark_waiting_messages() -> void:
	for line: Dictionary in _displayed_lines.values():
		for stop: Dictionary in _message_stops():
			if _line_matches_stop(line, stop) and stop.index in line.arrived:
				_receipt.mark_scene(line.source, line.track, line.id, stop.index)


func _enter_dialogue_line(line: Dictionary) -> void:
	_line = line
	_line.seen = _receipt.is_seen(str(_document.get("id", "")), flow.current_id, line.track, line.id)
	_waiting_since = 0.0
	# 別場面で同じ行番号になっても別の台詞。同じ場面の再訪では増やさない。
	var occurrence := [_line_node, line.track, line.id]
	if not _history_occurrences.has(occurrence):
		_history_occurrences[occurrence] = true
		_lines_read.append(line.duplicate())


func _mark_dialogue_line() -> void:
	if not _line.is_empty():
		_receipt.mark(str(_document.get("id", "")), flow.current_id, _line.track, _line.id)


func _skip_line() -> bool:
	return not _line.is_empty() and (_ctrl_skip or _skip.button_pressed) \
		and (_line.get("seen", false) or bool(_setting("skip_unread", false)))


func _auto_delay() -> float:
	var reading := clampf(float(_setting("auto_wait", 1.5)), 0.0, 5.0) + String(_line.text).length() * 0.05
	return maxf(reading, _voice_seconds)


# 台詞が同時に止まれば、一番長い本文と声を待つ。
func _shot_auto_delay() -> float:
	var result := 0.0
	var wait := _stop_state.waits[_stop_state.next_stop]
	for line: Dictionary in _displayed_lines.values():
		if line.arrived.is_empty():
			continue
		var reading := clampf(float(_setting("auto_wait", 1.5)), 0.0, 5.0) + String(line.text).length() * 0.05
		var voice := 0.0
		if not String(line.voice).is_empty():
			var length: float = _canvas.audio_source_length(Rig.image_path(Canvas.SOURCE_BASE, line.voice))
			voice = maxf(0.0, length - (float(line.voice_offset) - wait))
		result = maxf(result, maxf(reading, voice))
	return result


# オート中に、今の停止を進めてよいか（台詞の待ちと目印の秒数の長い方）。
func _auto_passes_stop() -> bool:
	if not _auto.button_pressed or _ctrl_skip or _stop_state.next_stop >= _stop_details.size():
		return false
	var line_delay := _shot_auto_delay() if _on_message_wait() else -1.0
	return MarkerAuto.passes(_stop_details[_stop_state.next_stop], _stop_state.waits[_stop_state.next_stop], line_delay)


func _setting(key: String, fallback: Variant) -> Variant:
	var bridge := get_node_or_null("/root/Bridge")
	return bridge.setting(key, fallback) if bridge != null else fallback


# 台本の時計と再生中の音を止め、選んだ過去の台詞だけを別のプレーヤーで聞く。
func _open_dialogue_history() -> void:
	if _lines_read.is_empty() or is_instance_valid(_history):
		return
	_history = AcceptDialog.new()
	_history.name = &"StoryDialogueHistoryWindow"
	_history.title = "会話の履歴"
	_history.ok_button_text = "会話に戻る"
	_history.exclusive = true
	_history.transient = true
	_history.confirmed.connect(_close_dialogue_history)
	_history.canceled.connect(_close_dialogue_history)
	add_child(_history)
	var layout := VBoxContainer.new()
	_history.add_child(layout)
	var list := ItemList.new()
	list.name = &"StoryDialogueHistoryList"
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size = Vector2(590, 218)
	layout.add_child(list)
	var body := RichTextLabel.new()
	body.fit_content = false
	body.custom_minimum_size.y = 110
	layout.add_child(body)
	var replay := _button("声を再生", _replay_history_voice.bind(list), 0, layout)
	replay.name = &"StoryDialogueHistoryReplay"
	for line: Dictionary in _lines_read:
		list.add_item(("%s  %s" % [line.speaker, line.text]).replace("\n", " "))
		list.set_item_tooltip(list.item_count - 1, line.text)
	list.item_selected.connect(_select_history_line.bind(body, replay))
	list.item_activated.connect(func(_index: int): _replay_history_voice(list))
	var last := list.item_count - 1
	list.select(last)
	list.ensure_current_is_visible()
	_select_history_line(last, body, replay)
	_pause_conversation_audio()
	_mouse.release_keys()
	_drop_mouse_buttons()
	_history.popup_centered(Vector2i(760, 470))


func _select_history_line(index: int, body: RichTextLabel, replay: Button) -> void:
	var entry: Dictionary = _lines_read[index]
	body.text = ("%s\n\n%s" % [entry.speaker, entry.text]).strip_edges()
	replay.disabled = String(entry.voice).is_empty()


func _replay_history_voice(list: ItemList) -> void:
	var selected := list.get_selected_items()
	if not selected.is_empty():
		var stream := load_dialogue_voice(_lines_read[selected[0]].voice)
		if stream != null:
			_history_voice.stream = stream
			_sync_legacy_voice_volume()
			_history_voice.play()


func _close_dialogue_history() -> void:
	if not is_instance_valid(_history):
		return
	_history_voice.stop()
	_history_voice.stream = null
	_history.queue_free()
	_history = null
	_pause_conversation_audio()
	_ctrl_skip = Input.is_physical_key_pressed(KEY_CTRL)


func _pause_conversation_audio() -> void:
	var paused := _curtain or is_instance_valid(_history)
	_dialogue_voice.stream_paused = paused
	_canvas.pause_dialogue_audio(paused)


func _play_dialogue_voice(source: String) -> void:
	var stream := load_dialogue_voice(source)
	if stream != null:
		_dialogue_voice.stream = stream
		_sync_legacy_voice_volume()
		_dialogue_voice.play()


# These two legacy players bypass the Canvas mixer; authoring keeps its own preview level.
func _sync_legacy_voice_volume() -> void:
	if not apply_player_audio_settings:
		return
	var gain := clampf(float(_setting("voice_volume", 100)), 0.0, 100.0) / 100.0
	if not is_equal_approx(_dialogue_voice.volume_linear, gain):
		_dialogue_voice.volume_linear = gain
	if not is_equal_approx(_history_voice.volume_linear, gain):
		_history_voice.volume_linear = gain


static func load_dialogue_voice(source: String) -> AudioStream:
	if source.strip_edges().is_empty():
		return null
	var stream := Canvas.load_audio(Rig.image_path(Canvas.SOURCE_BASE, source))
	# 読み込んだ素材のループが有効でも、台詞では一度だけ鳴らす。
	if stream is AudioStreamWAV and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		stream = stream.duplicate() as AudioStreamWAV
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif (stream is AudioStreamOggVorbis or stream is AudioStreamMP3) and stream.loop:
		stream = stream.duplicate() as AudioStream
		stream.loop = false
	return stream


func _stop_dialogue_voice() -> void:
	if is_instance_valid(_dialogue_voice):
		_dialogue_voice.stop()
		_dialogue_voice.stream = null


# 選んだ表情が欠けているときは、既定の絵が読める場合だけ表示する。
func _dialogue_portrait(person: Dictionary, expression: String) -> Texture2D:
	var portraits: Variant = person.get("portraits", {})
	if not portraits is Dictionary:
		return null
	if not expression.is_empty() and expression != "default":
		var selected := _read_dialogue_portrait(portraits.get(expression))
		if selected != null:
			return selected
	return _read_dialogue_portrait(portraits.get("default"))


func _read_dialogue_portrait(path: Variant) -> Texture2D:
	return Rig.read_image(Canvas.SOURCE_BASE, path) if path is String else null


func _layout_dialogue_portrait(texture: Texture2D, side: String) -> VBoxContainer:
	var row := HBoxContainer.new()
	row.name = &"ScenarioDialoguePortraitRow"
	row.add_theme_constant_override("separation", 16)
	_footer.add_child(row)
	var portrait := TextureRect.new()
	portrait.name = &"ScenarioDialoguePortrait"
	portrait.texture = texture
	portrait.custom_minimum_size = Vector2(148.0, 148.0)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_SHRINK_END
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(content)
	if side == "right":
		row.move_child(portrait, -1)
	return content


func _advance_dialogue(node_id: String, index: int) -> void:
	var node := flow.current()
	if not flow.problem.is_empty() or node.get("kind") != "dialogue" or node.id != node_id or index != _dialogue_index:
		return
	_mark_dialogue_line()
	if index + 1 < Flow.dialogue_lines(node).size():
		_show_current({}, index + 1)
	else:
		_advance()


# 演出中は「次へ」だけを右下に置き、舞台の字幕と重なる幅を減らす。
func _layout_footer(shot_only: bool) -> void:
	_footer_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if shot_only else Control.PRESET_BOTTOM_WIDE)
	_footer_margin.offset_left = -174.0 if shot_only else 0.0
	_footer_margin.offset_top = -108.0 if shot_only else -240.0
	_footer_margin.offset_right = 0.0
	_footer_margin.offset_bottom = 0.0


# 下見の変更が多い場合も、その下の操作を隠さず一覧だけをスクロールできる。
func _show_world_change_preview(notice: String) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 26.0 * mini(notice.count("\n") + 1, 4)
	var label := Label.new()
	label.text = notice
	label.add_theme_font_size_override("font_size", 16)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(label)
	_footer.add_child(scroll)


# 効果の直前と直後を並べる。下見の台本は、窓を閉じてから進める。
func _open_world_comparison(change: Dictionary) -> void:
	var window := Window.new()
	window.name = &"ScenarioWorldCompareWindow"
	window.title = "戦略地図の変更前・変更後"
	window.transient = true
	window.exclusive = true
	window.min_size = Vector2i(740, 370)
	window.close_requested.connect(window.queue_free)
	add_child(window)
	var body := MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 8)
	window.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	body.add_child(layout)
	var map := WorldMapPreview.new()
	map.name = &"ScenarioWorldCompareMap"
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(map)
	var back := Button.new()
	back.text = "下見に戻る"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(window.queue_free)
	layout.add_child(back)
	map.show_maps(change.before, change.after, StrategyData.map_texture(String(project.get("map_image", "strategy/world.png"))))
	window.size = Vector2i(1250, 475)
	window.popup_centered()


# 下見と実戦からの帰還で、同じ結果の分岐を使う。
func resolve_battle(won: bool, withdrew := false, timed_out := false, signals: Array = [],
		people: Dictionary = {}) -> void:
	flow.resolve_battle(won, withdrew, timed_out, signals, people)
	_show_current()


func _text(value: String, font_size := 20, id: StringName = &"", parent: Container = null) -> void:
	if value.is_empty() and id.is_empty():
		return
	var label := Label.new()
	if not id.is_empty():
		label.name = id
	label.text = value
	label.visible = not value.is_empty()
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var container := _footer if parent == null else parent
	container.add_child(label)


# 一覧の高さを中身に合わせ、3行ぶんを上限にする。折り返しが決まってから測る。
func _fit_choice_scroll(scroll: ScrollContainer, holder: Container) -> void:
	await get_tree().process_frame
	if not is_instance_valid(scroll) or not is_instance_valid(holder):
		return
	scroll.custom_minimum_size.y = clampf(holder.get_combined_minimum_size().y, CHOICE_ROW_HEIGHT,
		CHOICE_VISIBLE_ROWS * (CHOICE_ROW_HEIGHT + 4.0))


func _button(title: String, callback: Callable, flags := 0, parent: Container = null) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 36
	b.pressed.connect(callback, flags)
	var container := _footer if parent == null else parent
	container.add_child(b)
	return b
