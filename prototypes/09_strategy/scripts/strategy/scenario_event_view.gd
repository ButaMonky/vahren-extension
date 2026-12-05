# 再生する場面と、プレイヤーの操作を待つ場面を同じ演出画面で渡す。
extends Control

const Cuts := preload("cutscene_sample.gd")

signal changed(state: Dictionary)
signal finished
signal battle_requested(base: String)

const Flow := preload("scenario_event.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const WorldMapPreview := preload("scenario_world_map_preview.gd")
const StrategyData := preload("strategy_data.gd")
const Composition := preload("cutscene_composition.gd")
const Clock := preload("cutscene_clock.gd")
const TEXT_CLICK_WAIT := "クリックで次へ"
const TEXT_SKIP_SHOT := "演出を飛ばす"

var flow := Flow.new()
var preview := false
var world_change_preview := ""
var world_change_map := {}
var project: Dictionary = {}
var _document := {}
var _canvas: Control
var _footer: VBoxContainer
var _footer_margin: MarginContainer
var _clock := 0.0
var _stops := PackedFloat64Array()
var _stop_state := Clock.State.new()
var _continue: Button
var _shot_active := false
var _dialogue_index := 0
var _dialogue_voice: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas = Canvas.new()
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
	set_process(false)


func _exit_tree() -> void:
	_stop_dialogue_voice()


func begin(document: Dictionary, facts: Dictionary, previous := {}) -> bool:
	_document = document
	var ok := flow.resume(document, previous) if not previous.is_empty() else flow.start(document, facts)
	_show_current(previous.get("shot_clock", {}), previous.get("dialogue_index", 0))
	return ok


func _process(delta: float) -> void:
	if not _shot_active:
		return
	var length := float(flow.current().shot.duration)
	Clock.advance(_stop_state, _stops, length, delta)
	_apply_clock()


func _apply_clock() -> void:
	_clock = _stop_state.t
	var clock := {} if _stops.is_empty() else {
		"e": _stop_state.e, "stops": _stops, "waits": _stop_state.waits,
		"play_loops": _stop_state.waiting and not _stop_state.finished}
	_canvas.seek(_clock, not _stop_state.waiting and not _stop_state.finished, clock)
	if _stop_state.finished:
		_advance()
	elif not _stops.is_empty():
		_continue.visible = _stop_state.waiting
		_continue.modulate.a = 0.55 + 0.45 * absf(cos(_stop_state.e * TAU))
		_emit_state()


func _continue_shot() -> void:
	if _shot_active and _stop_state.waiting:
		Clock.release(_stop_state)
		_apply_clock()


func _input(event: InputEvent) -> void:
	if _shot_active and _stop_state.waiting and event.is_action_pressed("ui_accept") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_continue_shot()


func _gui_input(event: InputEvent) -> void:
	if _shot_active and _stop_state.waiting and event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		_continue_shot()


func _emit_state() -> void:
	var state := {"event": _document.get("id", ""), "node": flow.current_id, "context": flow.context.duplicate(true)}
	if _shot_active and not _stops.is_empty():
		state.shot_clock = _stop_state.to_dict()
	if flow.problem.is_empty() and flow.current().get("kind") == "dialogue":
		state.dialogue_index = _dialogue_index
	changed.emit(state)


func _advance() -> void:
	flow.next()
	_show_current()


func _show_current(resume_clock: Dictionary = {}, dialogue_index: Variant = 0) -> void:
	_stop_dialogue_voice()
	var node := flow.current()
	var was_playing := _shot_active
	_shot_active = false
	set_process(false)
	if was_playing:
		_canvas.seek(_clock)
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
				_emit_state()
				_text(resolved.problem)
				_button("次へ", _advance)
				return
			var scene := Cuts.upgrade_layer_order(resolved.shot)
			_canvas.present(scene)
			_layout_footer(true)
			_stops = Clock.stop_times(resolved.shot)
			_stop_state = Clock.State.new() if _stops.is_empty() else Clock.State.from_dict(resume_clock, float(resolved.shot.duration))
			if _stop_state.next_stop < 0 or _stop_state.next_stop > _stops.size() \
					or (_stop_state.waiting and _stop_state.next_stop == _stops.size()):
				_stop_state = Clock.State.new()
			_shot_active = true
			set_process(true)
			if not _stops.is_empty():
				_continue = _button("▼", _continue_shot)
				_continue.tooltip_text = TEXT_CLICK_WAIT
				_button(TEXT_SKIP_SHOT, _advance)
				Clock.advance(_stop_state, _stops, float(resolved.shot.duration), 0.0)
				_apply_clock()
			else:
				_clock = 0.0
				_button("次へ", _advance)
				_emit_state()
		"dialogue":
			_show_dialogue(node, dialogue_index)
		"choice":
			_text(node.text)
			for index in node.options.size():
				_button(node.options[index].label, func():
					flow.choose(index)
					_show_current())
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
	var speaker: Variant = person.get("name", "")
	_text(speaker if speaker is String and not speaker.is_empty() else line.speaker, 23, &"ScenarioDialogueSpeaker", content)
	_text(line.text, 20, &"ScenarioDialogueText", content)
	var next := _button("次へ", _advance_dialogue.bind(node.id, _dialogue_index), CONNECT_ONE_SHOT, content)
	next.name = &"ScenarioDialogueNext"
	_play_dialogue_voice(line.get("voice", ""))
	_emit_state()


func _play_dialogue_voice(source: String) -> void:
	var stream := load_dialogue_voice(source)
	if stream != null:
		_dialogue_voice.stream = stream
		_dialogue_voice.play()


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


func _button(title: String, callback: Callable, flags := 0, parent: Container = null) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 36
	b.pressed.connect(callback, flags)
	var container := _footer if parent == null else parent
	container.add_child(b)
	return b
