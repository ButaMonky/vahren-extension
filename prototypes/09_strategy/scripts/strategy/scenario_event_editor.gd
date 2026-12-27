# シナリオにある複数のイベントを選び、場面とつなぎ先を編集する。
extends Control

signal edited
signal close_requested
signal battle_map_requested(base_id: String)

const Flow := preload("scenario_event.gd")
const DialogueShot := preload("scenario_dialogue_shot.gd")
# 行き先を「next」1つだけ持つ場面。選んでいる場面の次に新しい場面を差し込める。
const SINGLE_NEXT_KINDS := ["shot", "dialogue", "lua_effect"]
const Player := preload("scenario_event_view.gd")
const Shot := preload("cutscene_editor.gd")
const Canvas := preload("cutscene_canvas.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const Composition := preload("cutscene_composition.gd")
const Cuts := preload("cutscene_sample.gd")
const StrategyCore := preload("core.gd")
const StrategyData := preload("strategy_data.gd")
const WorldMapPreview := preload("scenario_world_map_preview.gd")
const Authoring := preload("scenario_authoring.gd")
const Equipment := preload("scenario_equipment.gd")
const Loader := preload("../data_loader.gd")
# #1191：場面の行き先を選ぶ欄の名前（画面の見出しと同じ）。入口の案内に使う。
const LINK_TITLES := {
	"shot": {"next": "次の場面"}, "dialogue": {"next": "クリック後"}, "lua_effect": {"next": "変更した後"},
	"branch": {"yes": "成立したとき", "no": "不成立のとき"},
	"battle": {"win": "勝った後", "lose": "負けた後", "retreat": "撤退した後", "timeout": "時間切れの後"},
}
const BATTLE_FIELD_CONTROLS := {
	"base": &"BattleBase", "win": &"BattleWinLink", "lose": &"BattleLoseLink",
	"retreat": &"BattleRetreatLink", "timeout": &"BattleTimeoutLink",
}
# #1197：選んだ場面からの下見で引き継がないもの。ボタンの説明と下見中の札に使う。
const MIDDLE_PREVIEW_NOTE := "選んだ場面から、下見の勢力で始めます。それより前の選択肢の答えや戦闘の結果は引き継がず、" \
	+ "「選択なし」「戦闘なし」として進みます。前の選択や勝敗で分かれる場面は［冒頭から下見］で、実際に選びながら確かめてください。"
const CONDITION_EXAMPLES := [
	["遊んでいる勢力", "return faction_id() == 'blue'"],
	["最後に選んだ選択肢", "return choice_value() == 'go'"],
	["直前の戦闘の勝敗", "return battle_result() == 'win'"],
	["戦闘で起きた合図", "return battle_signal('橋の崩落')"],
	["直前の戦闘で撤退", "return battle_withdrew()"],
	["直前の戦闘が時間切れ", "return battle_timed_out()"],
	["拠点の持ち主", "return base_owner('base_id') == faction_id()"],
	["人材の所在地", "return person_base('person_id') == 'base_id'"],
	["年と月", "return year() == 1 and month() == 4"],
	["季節", "return season_id() == 'spring'"],
]

# 地図とイベント画面で、一つの作品の保存状態を共有する。
class EditState:
	var saved_shots := {}
	var dirty_shots := {}
	var other_dirty := false

	# 演出の取り消しで、地図や会話の未保存の変更を消さない。
	func is_dirty() -> bool:
		return other_dirty or not dirty_shots.is_empty()

	# 作品の保存に成功したら、新しい比較元に切り替える。
	func mark_saved() -> void:
		saved_shots.clear()
		dirty_shots.clear()
		other_dirty = false

	# 削除後に同じIDで作られる場面へ、前の演出の保存状態を引き継がない。
	func forget_shot(event_id: String, node_id: String) -> void:
		var key := [event_id, node_id]
		saved_shots.erase(key)
		dirty_shots.erase(key)


var scenario := {}:
	set(value):
		scenario = value
		_choice_undo.clear()
		_reference_return = {}
var edit_state := EditState.new()
var event_index := -1
var _choice_undo: Array[Dictionary] = []  # 並べ替えの逆操作 {node, from, to, size}。追加・削除・切り替えで空にする
var node_index := -1
var _dialogue_index := 0
var _voice_preview: AudioStreamPlayer
var _voice_button: Button  # #1195：選んだ行の［試聴］。鳴っているあいだは［停止］と表示する
var _events: OptionButton
var _event_picker_badges := {}
var _nodes: ItemList
var _new_kind: OptionButton
var _duplicate_event_button: Button
var _delete_event_button: Button
var _preview_faction: OptionButton
var _play_button: Button
var _play_scene_button: Button
var _add_scene_button: Button
var _duplicate_scene_button: Button
var _copy_scene_event_button: Button
var _delete_scene_button: Button
var _settings_toggle: Button
var _settings_panel: ScrollContainer
var _fields: VBoxContainer
var _status: Label
var _shot: Shot
var _preview: Player
var _preview_relations: Array = []
var _preview_timed_truces: Array = []
var _preview_strategy: StrategyCore
var _reference_return: Dictionary = {}
var _preview_from_middle := false  # #1197：選んだ場面から始めた下見か（次章へ続けても札を出す）
# #1298：最近削除した場面。この画面を開いているあいだだけ持ち、作品ファイルには保存しない。
# 1件は {event（元のイベントそのもの）, event_name, node（消した場面の全内容）, index（元の並び順）, time}。古い順に並ぶ。
const DELETED_SCENES_MAX := 10
var _deleted_scenes: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#222832")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 12)
	add_child(frame)
	var layout := VBoxContainer.new()
	frame.add_child(layout)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	_label(bar, "戦略イベント", 23)
	_events = OptionButton.new()
	_events.custom_minimum_size.x = 225
	_events.item_selected.connect(_pick_event_from_list)
	bar.add_child(_events)
	_settings_toggle = Button.new()
	_settings_toggle.name = &"StoryEventSettingsToggle"
	_settings_toggle.toggle_mode = true
	_settings_toggle.add_theme_color_override("font_color", Color("#91e2ff"))
	_settings_toggle.toggled.connect(_show_event_settings)
	bar.add_child(_settings_toggle)
	_button(bar, "イベントを足す", add_event)
	_duplicate_event_button = _button(bar, "イベントを複製", duplicate_event)
	_duplicate_event_button.name = &"StoryDuplicateEvent"
	_delete_event_button = _button(bar, "イベントを削除…", _confirm_delete_event)
	_delete_event_button.name = &"StoryDeleteEvent"
	_button(bar, "Lua関数一覧…", func(): add_child(preload("lua_author_reference.gd").new()))
	_button(bar, "地図に戻る", func(): close_requested.emit())
	var preview_bar := HBoxContainer.new()
	layout.add_child(preview_bar)
	_label(preview_bar, "下見の勢力")
	_preview_faction = OptionButton.new()
	_preview_faction.name = &"PreviewFaction"
	preview_bar.add_child(_preview_faction)
	_preview_faction.item_selected.connect(func(_index: int):
		var result := _fields.find_child("ScenarioConditionResult", true, false) as Label
		if result != null:
			result.text = ""
		var trigger_result := _fields.find_child("ScenarioEventTriggerResult", true, false) as Label
		if trigger_result != null:
			trigger_result.text = "")
	for faction: Dictionary in scenario.get("factions", []):
		if not faction.get("neutral", false) and not faction.get("dormant", false):
			_preview_faction.add_item(faction.get("name", faction.id))
			_preview_faction.set_item_metadata(_preview_faction.item_count - 1, faction.id)
	if _preview_faction.item_count == 0:
		_preview_faction.add_item("勢力なし")
		_preview_faction.set_item_metadata(0, "")
	_play_button = _button(preview_bar, "冒頭から下見", _play)
	_play_scene_button = _button(preview_bar, "選んだ場面から下見", _play.bind(true))
	# #1197：途中から始めると、飛ばした場面の選択や戦闘の結果が入らないことをボタンの近くで知らせる。
	_play_scene_button.tooltip_text = MIDDLE_PREVIEW_NOTE
	var entry_hint := _label(preview_bar, "途中からの下見は、前の選択・戦闘の結果を引き継ぎません", 14)
	entry_hint.name = &"PreviewEntryHint"
	entry_hint.tooltip_text = MIDDLE_PREVIEW_NOTE
	entry_hint.mouse_filter = Control.MOUSE_FILTER_PASS
	entry_hint.add_theme_color_override("font_color", Color("#aeb8c4"))
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 270
	body.add_child(nav)
	_nodes = ItemList.new()
	_nodes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_nodes.item_selected.connect(select_node)
	nav.add_child(_nodes)
	_button(nav, "場面を検索…", _open_scene_finder).name = &"StoryFindSceneOpen"
	_button(nav, "台詞を見直す…", _open_event_text_review).name = &"StoryReviewEventTextOpen"
	var create := HBoxContainer.new()
	nav.add_child(create)
	_new_kind = OptionButton.new()
	for id: String in Flow.NODE_KINDS:
		_new_kind.add_item(Flow.NODE_KINDS[id])
		_new_kind.set_item_metadata(_new_kind.item_count - 1, id)
	create.add_child(_new_kind)
	_add_scene_button = _button(create, "場面を足す", func(): add_node(String(_new_kind.get_selected_metadata())))
	_duplicate_scene_button = _button(nav, "場面を複製", duplicate_scene)
	_duplicate_scene_button.name = &"StoryDuplicateScene"
	_copy_scene_event_button = _button(nav, "別イベントへ複製…", _offer_copy_scene_to_event)
	_copy_scene_event_button.name = &"StoryCopySceneToEvent"
	_delete_scene_button = _button(nav, "この場面を削除…", _confirm_delete)
	_button(nav, "最近削除した場面…", open_deleted_scenes).name = &"StoryRecentDeletedScenes"
	var detail := HSplitContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(detail)
	_settings_panel = ScrollContainer.new()
	_settings_panel.custom_minimum_size.x = 390
	_settings_panel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(_settings_panel)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_panel.add_child(_fields)
	_shot = Shot.new()
	_shot.saved_shots = edit_state.saved_shots
	_shot.edited.connect(_shot_changed)
	_shot.history_changed.connect(_discard_reference_return_after_switch)
	detail.add_child(_shot)
	_status = _label(layout, "", 16)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	select_event(0 if not scenario.get("events", []).is_empty() else -1)
	if edit_state.is_dirty():
		_update_edit_status()


func _show_event_settings(open: bool) -> void:
	_settings_toggle.text = ("▼ " if open else "▶ ") + "イベント設定"
	_settings_panel.visible = open or not _settings_toggle.visible


func _event() -> Dictionary:
	var events: Array = scenario.get("events", [])
	return events[event_index] if event_index >= 0 and event_index < events.size() else {}


func _node() -> Dictionary:
	var nodes: Array = _event().get("nodes", [])
	return nodes[node_index] if node_index >= 0 and node_index < nodes.size() else {}


# 一覧から実際の参照先へ移り、次の一覧操作で同じ親に戻った時だけ時刻を戻す。
func _pick_event_from_list(index: int) -> void:
	var from_event := _event()
	var from_node := _node()
	var returning := _reference_return
	var child_is_current := not returning.is_empty() and is_same(from_node.get("shot"), returning.child_shot) \
		and is_same(_shot.shot, returning.child_shot)
	_reference_return = {}
	var departing := _reference_departure(from_event, from_node) if returning.is_empty() else {}
	select_event(index)
	var event := _event()
	var node := _node()
	if not returning.is_empty():
		if not child_is_current or not is_same(scenario, returning.project) \
				or not is_same(from_event, returning.child_event) \
				or not is_same(from_node, returning.child_node) or not is_same(event, returning.event) \
				or not is_same(node, returning.node) or not is_same(_shot.shot, returning.shot):
			return
		var band := Composition.track_at_path(_shot.shot, [returning.band.id])
		var seconds: float = returning.time
		if is_same(band, returning.band) and not band.get("locked", false) \
				and band.get("shot_ref") == returning.target and seconds <= float(_shot.shot.duration):
			_shot.seek(seconds)
	elif not departing.is_empty() and event.get("id") == departing.target.event \
			and node.get("id") == departing.target.node and node.get("kind") == "shot" \
			and is_same(Composition.source_shot(scenario, departing.target), _shot.shot) \
			and is_same(_shot.shot, node.get("shot")):
		departing.child_event = event
		departing.child_node = node
		departing.child_shot = _shot.shot
		_reference_return = departing


func _reference_departure(event: Dictionary, node: Dictionary) -> Dictionary:
	if event.is_empty() or node.get("kind") != "shot" or _shot._playing \
			or is_instance_valid(_preview) or not is_same(_shot.shot, node.get("shot")):
		return {}
	var band := _shot._current()
	var target: Variant = band.get("shot_ref")
	var seconds: float = _shot.time
	if band.get("kind") != "composition" or band.has("shot") or band.get("locked", false) \
			or not band.get("id") is String or not target is Dictionary \
			or not target.get("event") is String or not target.get("node") is String \
			or target.event.is_empty() or target.node.is_empty() or target.event == event.id \
			or not is_finite(seconds) or seconds <= 0.0:
		return {}
	return {"project": scenario, "event": event, "node": node, "shot": _shot.shot,
		"band": band, "target": target.duplicate(), "time": seconds}


# 編集・Undoは同じ子のまま。別の編集面へ移ったことだけを理由に破棄する。
func _discard_reference_return_after_switch() -> void:
	if not _reference_return.is_empty() and (not is_same(_event(), _reference_return.child_event) \
			or not is_same(_node(), _reference_return.child_node) or not is_same(_shot.shot, _reference_return.child_shot)):
		_reference_return = {}


func select_event(i: int, scene := 0) -> void:
	_choice_undo.clear()
	var events: Array = scenario.get("events", [])
	event_index = i if i >= 0 and i < events.size() else -1
	var no_event := event_index < 0
	_duplicate_event_button.disabled = no_event
	_delete_event_button.disabled = no_event
	_preview_faction.disabled = no_event or _preview_faction.item_count <= 1
	_play_button.disabled = no_event
	_new_kind.disabled = no_event
	_add_scene_button.disabled = no_event
	_refresh_event_picker()
	select_node(scene if not no_event else -1)


# 項目の文字を名前のまま残し、標準の頭文字検索を変えない。
func _refresh_event_picker() -> void:
	_events.clear()
	var events: Array = scenario.get("events", [])
	var counts := {}
	for event: Dictionary in events:
		var label: String = event.get("name", event.id)
		counts[label] = int(counts.get(label, 0)) + 1
	var selected_tooltip := ""
	for index in events.size():
		var event: Dictionary = events[index]
		var id: String = event.id
		var label: String = event.get("name", id)
		_events.add_item(label)
		var full_label := _update_event_picker_badge(index, label, id, int(counts[label]) > 1)
		if index == event_index:
			selected_tooltip = full_label
	_events.select(event_index)
	_events.tooltip_text = selected_tooltip


# 改名では元の行を捨てず、名前が重なり得る旧・新の候補だけを更新する。
func _rename_event_picker_item(previous: String, current: String) -> void:
	if event_index < 0 or event_index >= _events.item_count:
		return
	_events.set_item_text(event_index, current)
	var events: Array = scenario.get("events", [])
	var counts := {previous: 0}
	counts[current] = 0
	var affected: Array[int] = []
	for index in events.size():
		var event: Dictionary = events[index]
		var label: String = event.get("name", event.id)
		if label == previous or label == current:
			affected.append(index)
			counts[label] += 1
	for index in affected:
		var event: Dictionary = events[index]
		var label: String = event.get("name", event.id)
		var full_label := _update_event_picker_badge(index, label, String(event.id), int(counts[label]) > 1)
		if index == event_index:
			_events.tooltip_text = full_label


func _update_event_picker_badge(index: int, label: String, id: String, same_name: bool) -> String:
	_events.set_item_icon(index, _event_picker_badge(index + 1) if same_name else null)
	var full_label := "%s（ID: %s）" % [label, id] if same_name else ""
	_events.get_popup().set_item_tooltip(index, full_label)
	return full_label


# 既存の項目アイコンに、小さい画面でも欠けない候補番号を載せる。
func _event_picker_badge(number: int) -> Texture2D:
	if _event_picker_badges.has(number):
		return _event_picker_badges[number]
	var digits := str(number)
	var glyphs := ["111101101101111", "010110010010111", "111001111100111", "111001111001111",
		"101101111001001", "111100111001111", "111100111101111", "111001010010010",
		"111101111101111", "111101111001111"]
	var image := Image.create(digits.length() * 8 + 4, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color("#1a5865"))
	for at in digits.length():
		var bits: String = glyphs[int(digits[at])]
		for cell in 15:
			if bits[cell] == "1":
				image.fill_rect(Rect2i(at * 8 + 3 + cell % 3 * 2, 3 + floori(float(cell) / 3.0) * 2, 2, 2), Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	_event_picker_badges[number] = texture
	return texture


func select_node(i: int) -> void:
	_choice_undo.clear()
	_dialogue_index = 0
	var nodes: Array = _event().get("nodes", [])
	node_index = i if i >= 0 and i < nodes.size() else -1
	_play_scene_button.disabled = node_index < 0
	_duplicate_scene_button.disabled = node_index < 0
	_copy_scene_event_button.disabled = _node().get("kind") != "shot" or scenario.get("events", []).size() < 2
	_delete_scene_button.disabled = node_index < 0
	_fill_node_list()
	_rebuild()


func focus_dialogue_line(index: int) -> void:
	if _node().get("kind") == "dialogue" and index >= 0 and index < Flow.dialogue_lines(_node()).size():
		_dialogue_index = index
		_rebuild()


# イベントの検査から、台詞か演出素材を選んだ状態にする。
func focus_shot_issue(issue: Dictionary) -> void:
	if issue.has("dialogue_line"):
		focus_dialogue_line(Authoring.Assets.dialogue_line_index(_node(), issue))
	if _node().get("kind") != "shot":
		return
	if issue.has("track_path"):
		_shot.focus_repair_track(issue.track_path)
	else:
		var index: int = issue.get("track", -1)
		if index >= 0 and index < _shot.shot.get("tracks", []).size():
			_shot.select_track(index)
	if float(issue.get("time", -1.0)) >= 0.0:
		_shot.seek(issue.time)


func _stop_dialogue_voice() -> void:
	if _voice_preview != null:
		_voice_preview.stop()
		_voice_preview.stream = null
	_show_voice_idle()


# #1195：試聴が止まったら、ボタンを押せば再生できる表示へ戻す。
func _show_voice_idle() -> void:
	if is_instance_valid(_voice_button):
		_voice_button.text = "試聴"
		_voice_button.tooltip_text = ""

# 場面の一覧を作り直す。最初の場面からたどれない場面には印を付ける（#854）。
# #1167：ほかの演出の部品として使われているだけの場面は ⚠ にせず ◇ を付け、説明で言い分ける。
func _fill_node_list() -> void:
	var event := _event()
	var nodes: Array = event.get("nodes", [])
	_nodes.clear()
	var reachable := reachable_ids(event)
	for node: Dictionary in nodes:
		var lost := not reachable.has(node.id)
		var part := lost and not Composition.referrer(scenario, event.id, node.id).is_empty()
		var mark := "◇ " if part else ("⚠ " if lost else "")
		_nodes.add_item("%s%s　%s" % [mark, Flow.NODE_KINDS[node.kind], node.get("title", node.id)])
		if lost:
			_nodes.set_item_tooltip(_nodes.item_count - 1, unreachable_note(event, node.id))
			if not part:
				_nodes.set_item_custom_fg_color(_nodes.item_count - 1, Color(1.0, 0.75, 0.45))
	if node_index >= 0:
		_nodes.select(node_index)
	_update_scene_route_note()


# 今開いている作品の場面だけを検索する。選ぶまで編集対象は変えない。
func _open_scene_finder() -> void:
	if get_node_or_null(^"StoryFindSceneDialog") != null:
		return
	var source := scenario
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryFindSceneDialog"
	dialog.title = "場面を検索"
	dialog.ok_button_text = "この場面を開く"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var query := LineEdit.new()
	query.name = &"StoryFindSceneQuery"
	query.placeholder_text = "イベント・場面の名前または ID"
	body.add_child(query)
	var results := ItemList.new()
	results.name = &"StoryFindSceneResults"
	results.custom_minimum_size = Vector2(560, 240)
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(results)
	var status := _label(body, "", 14)
	status.name = &"StoryFindSceneHint"
	var fill := func(_text: String) -> void:
		var term := query.text.strip_edges().to_lower()
		results.clear()
		for event: Dictionary in source.get("events", []):
			var event_id := String(event.id)
			var event_name := String(event.get("name", event_id))
			for node: Dictionary in event.get("nodes", []):
				var scene_id := String(node.id)
				var scene_name := String(node.get("title", scene_id))
				if not term.is_empty() and not [event_name, event_id, scene_name, scene_id].any(
						func(value: String) -> bool: return value.to_lower().contains(term)):
					continue
				var line := "%s [%s] ／ %s [%s]" % [event_name, event_id, scene_name, scene_id]
				results.add_item(line)
				var index := results.item_count - 1
				results.set_item_metadata(index, {"event": event_id, "scene": scene_id})
				results.set_item_tooltip(index, line)
		var found := results.item_count > 0
		dialog.get_ok_button().disabled = not found
		status.text = "%d件の場面" % results.item_count if found else "該当する場面はありません。"
		if found:
			results.select(0)
	var open_selected := func() -> void:
		var picked := results.get_selected_items()
		if picked.is_empty():
			return
		var target: Dictionary = results.get_item_metadata(picked[0])
		var index := _scene_finder_indices(target) if is_same(source, scenario) else Vector2i(-1, -1)
		if index.x < 0:
			status.text = "場面が見つかりません。閉じて検索し直してください。"
			return
		dialog.hide()
		dialog.queue_free()
		select_event(index.x, index.y)
	query.text_changed.connect(fill)
	query.text_submitted.connect(func(_text: String) -> void: open_selected.call())
	query.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_down") and results.item_count > 0:
			query.accept_event()
			results.grab_focus())
	results.item_activated.connect(func(_index: int) -> void: open_selected.call())
	dialog.confirmed.connect(open_selected)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	fill.call("")
	dialog.popup_centered(Vector2i(640, 375))
	query.grab_focus.call_deferred()


# 一覧に表示した時の行番号に頼らず、確定時点の作品で両方の ID を探す。
func _scene_finder_indices(target: Dictionary) -> Vector2i:
	var events: Array = scenario.get("events", [])
	for ei in events.size():
		var event: Dictionary = events[ei]
		if event.id != target.get("event"):
			continue
		var nodes: Array = event.get("nodes", [])
		for ni in nodes.size():
			if nodes[ni].id == target.get("scene"):
				return Vector2i(ei, ni)
		break
	return Vector2i(-1, -1)


# #1194：現在のイベントだけを読み返し、選んで開くまでは編集画面を切り替えない。
func _open_event_text_review() -> void:
	var event := _event()
	if event.is_empty() or is_instance_valid(_preview) or get_node_or_null(^"StoryReviewEventTextDialog") != null:
		return
	var source := scenario
	var groups := _event_text_review_groups(event)
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryReviewEventTextDialog"
	dialog.title = "イベントの台詞と字幕を見直す"
	dialog.ok_button_text = "この本文の場所を開く"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var scope := _label(body, "このイベントの場面別です（再生順ではありません）。参照先・埋め込みの子場面・Luaによる生成文は一覧に出ません。", 14)
	scope.name = &"StoryReviewEventTextScope"
	scope.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var query := LineEdit.new()
	query.name = &"StoryReviewEventTextQuery"
	query.placeholder_text = "本文・話し手・場面の名前や ID で絞り込む"
	body.add_child(query)
	var results := ItemList.new()
	results.name = &"StoryReviewEventTextRows"
	results.custom_minimum_size = Vector2(640, 260)
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(results)
	var sample := TextEdit.new()
	sample.name = &"StoryReviewEventTextBody"
	sample.editable = false
	sample.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	sample.custom_minimum_size.y = 92
	body.add_child(sample)
	var hint := _label(body, "", 14)
	hint.name = &"StoryReviewEventTextHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var selected_row := func() -> Dictionary:
		var selection := results.get_selected_items()
		if selection.is_empty():
			return {}
		var entry: Variant = results.get_item_metadata(selection[0])
		return entry if entry is Dictionary else {}
	var resolve := func(row: Dictionary) -> Dictionary:
		if not is_same(source, scenario) or not is_same(event, _event()):
			return {"reason": "対象のイベントが変わりました。閉じて開き直してください。"}
		return _event_text_review_target(event, row)
	var show_row := func() -> void:
		var row: Dictionary = selected_row.call()
		sample.text = str(row.get("text", ""))
		var target: Dictionary = resolve.call(row)
		hint.text = target.reason
		dialog.get_ok_button().disabled = not hint.text.is_empty()
	var fill := func(_changed_text: String) -> void:
		var term := query.text.strip_edges().to_lower()
		results.clear()
		var first := -1
		for group: Dictionary in groups:
			var heading := -1
			for row: Dictionary in group.rows:
				if not term.is_empty() and not String(row.searchable).contains(term):
					continue
				if heading < 0:
					heading = results.item_count
					results.add_item(group.label)
					results.set_item_selectable(heading, false)
					results.set_item_metadata(heading, {"kind": "group", "scene": group.scene})
				var index := results.item_count
				results.add_item(row.label)
				results.set_item_metadata(index, row)
				results.set_item_tooltip(index, row.label)
				if first < 0:
					first = index
		if first >= 0:
			results.select(first)
		show_row.call()
	var open_selected := func() -> void:
		if not dialog.visible or dialog.is_queued_for_deletion():
			return
		var row: Dictionary = selected_row.call()
		var target: Dictionary = resolve.call(row)
		if not String(target.reason).is_empty():
			dialog.get_ok_button().disabled = true
			hint.text = target.reason
			return
		dialog.hide()
		dialog.queue_free()
		if node_index != int(target.node):
			select_node(int(target.node))
		if row.kind == "dialogue":
			focus_dialogue_line(int(target.line))
		else:
			focus_shot_issue({"track_path": [row.track], "time": target.time})
	query.text_changed.connect(fill)
	query.text_submitted.connect(func(_text: String) -> void: open_selected.call())
	query.gui_input.connect(func(event_input: InputEvent) -> void:
		if event_input.is_action_pressed("ui_down") and not results.get_selected_items().is_empty():
			query.accept_event()
			results.grab_focus())
	results.item_selected.connect(func(_index: int) -> void: show_row.call())
	results.item_activated.connect(func(_index: int) -> void: open_selected.call())
	dialog.confirmed.connect(open_selected)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	fill.call("")
	dialog.popup_centered(Vector2i(718, 506))
	query.grab_focus.call_deferred()


func _event_text_review_groups(event: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var reachable := reachable_ids(event)
	for node: Dictionary in event.get("nodes", []):
		var group_rows: Array[Dictionary] = []
		var scene := String(node.id)
		var title := String(node.get("title", scene))
		var kind := String(node.get("kind", ""))
		var locator := {"scene": scene, "node_identity": Composition.UseIdentity.new(node)}
		if kind == "dialogue":
			var lines := Flow.dialogue_lines(node)
			var stored: Variant = node.get("lines")
			for i in lines.size():
				var line: Dictionary = lines[i]
				var words := String(line.get("text", ""))
				if Flow.is_blank_label(words):
					continue
				var person := Flow.dialogue_person(line, scenario)
				var speaker := String(person.get("name", line.get("speaker", "")))
				var identity: Composition.UseIdentity = Composition.UseIdentity.new(line) if stored is Array and not stored.is_empty() else null
				var display := "会話 %d行　%s" % [i + 1, speaker]
				group_rows.append(_event_text_review_row(locator.merged({"kind": "dialogue", "line": i, "line_identity": identity}), title, display, words))
		elif kind == "shot":
			var model: Dictionary = node.get("shot", {})
			for band: Dictionary in model.get("tracks", []):
				if band.get("kind") != "text":
					continue
				var words := String(band.get("properties", {}).get("text", ""))
				if Flow.is_blank_label(words):
					continue
				var id := String(band.id)
				var message := Cuts.Message.is_dialogue(band)
				var role := "メッセージ" if message else "字幕"
				var speaker := String(band.get("speaker", ""))
				var display := "%s　%.3f秒　[%s]　%s" % [role, float(band.get("start", 0.0)), id, speaker]
				group_rows.append(_event_text_review_row(locator.merged({"kind": "message" if message else "caption",
					"track": id, "track_identity": Composition.UseIdentity.new(band)}), title, display, words))
		if not group_rows.is_empty():
			var mark := "" if reachable.has(scene) else "　（未接続）"
			groups.append({"label": "%s [%s]%s" % [title, scene, mark], "scene": scene, "rows": group_rows})
	return groups


func _event_text_review_row(locator: Dictionary, title: String, display: String, words: String) -> Dictionary:
	var summary := words.get_slice("\n", 0).left(86)
	return locator.merged({"text": words, "label": "%s：%s" % [display, summary],
		"searchable": ("%s %s %s %s" % [title, locator.scene, display, words]).to_lower()})


# 同じIDの作り直し／並べ替えも判定し、今のデータで変わらず開ける場所だけを返す。
func _event_text_review_target(event: Dictionary, row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {"reason": "該当する台詞や字幕はありません。"}
	var missing := {"reason": "この本文の場所が見つかりません。閉じて開き直してください。"}
	var nodes: Array = event.get("nodes", [])
	var node_identity := row.get("node_identity") as Composition.UseIdentity
	for i in nodes.size():
		var node: Dictionary = nodes[i]
		if node.id != row.get("scene") or node_identity == null or not node_identity.matches(node):
			continue
		if row.get("kind") == "dialogue" and node.get("kind") == "dialogue":
			var line := Authoring.Assets.dialogue_line_index(node, {"dialogue_line": row.line, "line_identity": row.line_identity})
			var current := Flow.dialogue_lines(node)
			if line >= 0 and line < current.size() and current[line].get("text") == row.text:
				return {"reason": "", "node": i, "line": line}
		elif row.get("kind") in ["caption", "message"] and node.get("kind") == "shot":
			var model: Dictionary = node.get("shot", {})
			var changed := _event_text_review_shot_block(model)
			if not changed.is_empty():
				return {"reason": changed}
			var band_identity := row.get("track_identity") as Composition.UseIdentity
			for band: Dictionary in model.get("tracks", []):
				if band.id == row.get("track") and band_identity != null and band_identity.matches(band) \
						and band.get("kind") == "text" and band.get("properties", {}).get("text") == row.text:
					if bool(band.get("locked", false)):
						return {"reason": "この帯には鍵がかかっています。一覧では本文の閲覧だけできます。"}
					return {"reason": "", "node": i, "time": float(band.start)}
		break
	return missing


# 既存の演出を開く際の補完が必要なら、この一覧からは呼ばない。
func _event_text_review_shot_block(model: Dictionary) -> String:
	if not Cuts.validate(model).is_empty():
		return "この演出は一覧から開けません。本文の閲覧だけできます。"
	var needs_upgrade := not is_same(Cuts.upgrade_layer_order(model), model)
	if not needs_upgrade and Cuts.Layers.layered(model):
		needs_upgrade = Cuts.Layers.normalize(model.duplicate(true))
	return "旧形式の演出です。ここでは本文の閲覧だけできます。" if needs_upgrade else ""


# #1167：最初の場面からたどれない場面の説明。前の場面からのつながりがあるか、演出の部品として使われているかで言い分ける。
# 既にあるつながりを外させないよう、「どの場面の行き先にもなっていない」とは前の場面が本当に無いときだけ言う。
func unreachable_note(event: Dictionary, node_id: String) -> String:
	var note := "最初の場面からここまでたどれないので、冒頭から進めてもこの場面には来ません。"
	var from := scenes_leading_to(event, node_id)
	if from.is_empty():
		note += "どの場面の行き先にもなっていません。"
	else:
		note += "「%s」からはつながっていますが、その場面にも最初の場面から来られません。今のつながりは外さなくて構いません。" % "」「".join(from)
	var used := Composition.referrer(scenario, String(event.get("id", "")), node_id)
	if not used.is_empty():
		return note + "「%s」の演出が部品として使っています。部品として使うだけなら、このままで構いません。" % used
	if from.is_empty():
		return note + "遊べるようにするには、前の場面の行き先をこの場面にしてください。"
	return note + "遊べるようにするには、最初の場面から続く場面の行き先を、このつながりの先頭の場面にしてください。"


# この場面を行き先にしているほかの場面の名前（一覧の並び順）。自分自身へ戻る行き先は数えない。
static func scenes_leading_to(event: Dictionary, node_id: String) -> PackedStringArray:
	var names := PackedStringArray()
	for other: Variant in event.get("nodes", []):
		if other is Dictionary and other.get("id") != node_id and links_of(other).has(node_id):
			names.append(String(other.get("title", other.get("id", ""))))
	return names


func add_event() -> void:
	if not scenario.has("events"):
		scenario.events = []
	var id := _new_id("event", scenario.events)
	scenario.events.append({"id": id, "name": "新しいイベント", "start": "opening", "nodes": [
		{"id": "opening", "kind": "dialogue", "speaker": "", "text": "", "next": "ending"},
		{"id": "ending", "kind": "end", "text": ""}]})
	select_event(scenario.events.size() - 1)
	_changed()


# 分岐と開始場面は同じIDを使い、複製した演出内の同じイベントへの参照だけ移す。
func duplicate_event() -> void:
	_choice_undo.clear()
	var original := _event()
	if original.is_empty():
		return
	var copy := original.duplicate(true)
	var origin_id: String = original.id
	var copy_id := _new_id("event", scenario.events)
	copy.id = copy_id
	copy.name = "%s（複製）" % original.get("name", origin_id)
	# 自動開始の条件は引き継がない。残すと、元と複製が両方とも自動で始まって効果が二重になる（#1269）。
	var had_trigger := copy.has("trigger_lua")
	copy.erase("trigger_lua")
	copy.erase("trigger_priority")
	for node: Dictionary in copy.nodes:
		if node.kind == "shot":
			_move_local_shot_refs(node.shot, origin_id, copy_id, 0)
	var index := event_index + 1
	scenario.events.insert(index, copy)
	select_event(index, node_index)
	_changed()
	if had_trigger:
		_status.text = "複製には自動の開始条件を付けていません。必要なら［開始条件（Lua）］を設定してください。"


# 参照を外す手順を示し、削除できるイベントだけ確認窓を開く。
func _confirm_delete_event() -> void:
	var event := _event()
	if event.is_empty():
		return
	var event_id: String = event.id
	var reason := _event_delete_problem(event_id)
	if not reason.is_empty():
		_status.text = reason
		return
	var ask := ConfirmationDialog.new()
	ask.name = &"ConfirmDeleteEvent"
	ask.title = "イベントを削除"
	# #1250：同じ表示名のイベントも見分けられるよう、IDと一緒に消える場面の数を出す。
	ask.dialog_text = "次のイベントを削除しますか？\n\n「%s」\nID：%s\n場面：%d 個\n\nこのイベントに含まれる場面も削除します。" % [
		event.get("name", event_id), event_id, (event.get("nodes", []) as Array).size()]
	ask.get_ok_button().text = "削除"
	ask.get_cancel_button().text = "キャンセル"
	add_child(ask)
	ask.confirmed.connect(func():
		_delete_event(event_id)
		ask.queue_free())
	ask.canceled.connect(ask.queue_free)
	ask.popup_centered()


# 確認を開いたときのIDから行を探し直し、残った参照をもう一度確かめる。
func _delete_event(event_id: String) -> void:
	_choice_undo.clear()
	var events: Array = scenario.get("events", [])
	var at := events.find_custom(func(event: Dictionary) -> bool: return event.id == event_id)
	if at < 0:
		return
	var reason := _event_delete_problem(event_id)
	if not reason.is_empty():
		_status.text = reason
		return
	var removed: Dictionary = events.pop_at(at)
	select_event(mini(at, events.size() - 1))
	for node: Dictionary in removed.nodes:
		if node.kind == "shot":
			edit_state.forget_shot(event_id, node.id)
	_changed()


# イベントを削除しても残る参照だけを調べ、参照元と変更する項目を示す。
func _event_delete_problem(event_id: String) -> String:
	var intros: Dictionary = scenario.get("intro_events", {})
	for faction_id: String in intros:
		if intros[faction_id] != event_id:
			continue
		var title := faction_id
		for faction: Dictionary in scenario.get("factions", []):
			if faction.id == faction_id:
				title = faction.get("name", faction_id)
				break
		return "勢力「%s」の開始イベントです。「%s で始めたときに開く」を外してから削除してください。" % [title, title]
	# 本人として開始できる人材の「開始時の章」も同じように守る（#1268）。
	var person_intros: Dictionary = scenario.get("person_intro_events", {})
	for person_id: String in person_intros:
		if person_intros[person_id] != event_id:
			continue
		var person_name := person_id
		for person: Dictionary in scenario.get("persons", []):
			if person.id == person_id:
				person_name = person.get("name", person_id)
				break
		return "人材「%s」の開始時の章です。その人材の「開始時の章」を外すか付け替えてから削除してください。" % person_name
	for event: Dictionary in scenario.get("events", []):
		if event.id == event_id:
			continue
		var title: String = event.get("name", event.id)
		if event.get("next_event") == event_id:
			return "「%s」の次章です。「イベント共通の次章」を変更してから削除してください。" % title
		for node: Dictionary in event.get("nodes", []):
			if node.kind == "end" and node.get("next_event") == event_id:
				return "「%s ／ %s」の次章です。「この結末の次章」を変更してから削除してください。" % [title, node.get("title", node.id)]
	var referring := Composition.event_referrer(scenario, event_id)
	if not referring.is_empty():
		return "「%s」の演出が参照しています。「演出の参照」の行き先を変更するか、トラックを外してから削除してください。" % referring
	return ""


# 別イベントを指す演出はそのまま。帯に埋め込んだ演出の内側も調べる。
func _move_local_shot_refs(shot: Dictionary, origin: String, target: String, depth: int) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH:
		return
	for value: Variant in shot.get("tracks", []):
		if not value is Dictionary or value.get("kind") != Cuts.COMPOSITION:
			continue
		var ref: Variant = value.get("shot_ref")
		if ref is Dictionary and ref.get("event") == origin:
			ref.event = target
		var embedded: Variant = value.get("shot")
		if embedded is Dictionary:
			_move_local_shot_refs(embedded, origin, target, depth + 1)


# 置く順番だけを変え、元の場面に向かう選択肢や開始位置を付け替えない。
func duplicate_scene() -> void:
	_choice_undo.clear()
	var original := _node()
	if original.is_empty():
		return
	var event := _event()
	var copy := original.duplicate(true)
	copy.id = _new_id(original.kind, event.nodes)
	copy.title = "%s（複製）" % original.get("title", original.id)
	var index := node_index + 1
	event.nodes.insert(index, copy)
	select_node(index)
	_changed()
	# #1191：一覧ではすぐ下に並ぶが、元へ向かうつながりは変えていないことと、つなぐ欄を知らせる。
	var notice := "「%s」を作りました。元の場面へのつながりは変えていないので、まだどの場面からも複製へは進みません。" % copy.title
	var entrances := _entrances(event, String(original.id))
	if not entrances.is_empty():
		notice += "元の場面へは %s から進みます。" % "・".join(entrances)
	_status.text = notice + "複製を使うには、前の場面の［クリック後］や［選んだ先］などの行き先を複製に変えてください。"


# #1217：1場面だけを別イベントへ複製。進行先も、共用素材の参照先も付け替えない。
func _offer_copy_scene_to_event() -> void:
	var origin := _event()
	var original := _node()
	if original.get("kind") != "shot" or not original.get("shot") is Dictionary \
			or is_instance_valid(_preview) or get_node_or_null(^"StoryCopySceneDialog") != null:
		return
	var owner := scenario
	var available := {}
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryCopySceneDialog"
	dialog.title = "場面を別のイベントへ複製"
	dialog.ok_button_text = "複製"
	dialog.dialog_hide_on_ok = false
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 440
	dialog.add_child(box)
	var hint := _label(box, "同じ作品のコピー先を選びます。素材と参照先は共用し、コピーはどの場面にもつなぎません。")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var targets := ItemList.new()
	targets.name = &"StoryCopySceneTargets"
	targets.custom_minimum_size.y = 160
	box.add_child(targets)
	for event: Dictionary in owner.events:
		if is_same(event, origin):
			continue
		var id := String(event.get("id", ""))
		if id.is_empty() or _copy_scene_event_index(owner, id) < 0:
			continue
		available[id] = event
		targets.add_item("%s  [%s]" % [event.get("name", id), id])
		targets.set_item_metadata(targets.item_count - 1, id)
	var problem := _label(box, "")
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if targets.item_count == 0:
		problem.text = "同じ作品に別のコピー先イベントがありません。"
	dialog.get_ok_button().disabled = true
	targets.item_selected.connect(func(_i: int) -> void: dialog.get_ok_button().disabled = false)
	dialog.confirmed.connect(func() -> void:
		var selected := targets.get_selected_items()
		if selected.size() != 1:
			return
		var id := String(targets.get_item_metadata(selected[0]))
		var why := _copy_scene_to_existing_event(owner, origin, original, id, available[id])
		if not why.is_empty():
			problem.text = why
			return
		dialog.hide()
		dialog.queue_free())
	dialog.popup_centered()
	targets.grab_focus()


func _copy_scene_event_index(owner: Dictionary, id: String) -> int:
	var result := -1
	for i in owner.events.size():
		if owner.events[i].get("id") != id:
			continue
		if result >= 0:
			return -1
		result = i
	return result


func _copy_scene_to_existing_event(owner: Dictionary, origin: Dictionary, original: Dictionary,
		target_id: String, expected: Dictionary) -> String:
	if not is_same(owner, scenario) or not is_same(origin, _event()) or not is_same(original, _node()) \
			or original.get("kind") != "shot" or not original.get("shot") is Dictionary:
		return "元の場面が変わりました。閉じてから、もう一度選んでください。"
	var origin_id := String(origin.get("id", ""))
	if origin_id.is_empty() or target_id.is_empty() or origin_id == target_id \
			or _copy_scene_event_index(owner, origin_id) != event_index:
		return "元と異なる、同じ作品のイベントを選んでください。"
	var target_index := _copy_scene_event_index(owner, target_id)
	if target_index < 0 or not is_same(owner.events[target_index], expected) or not expected.get("nodes") is Array:
		return "コピー先を特定できません。閉じてから、もう一度選んでください。"
	var reserved: Array = expected.nodes.duplicate()
	for node: Variant in reserved:
		if not node is Dictionary or not node.get("id") is String:
			return "コピー先の場面IDを確認してください。"
	reserved.append({"id": String(original.id)})
	var fresh := _new_id("shot", reserved)
	# 未解決だった既存の行き先や参照に、偶然つながるIDは使わない。
	if not _entrances(expected, fresh).is_empty() or not Composition.referrer(owner, target_id, fresh).is_empty():
		return "コピー予定の場面IDが既存の未解決の行き先や参照に使われています。先に参照を確認してください。"
	var shot: Dictionary = original.shot.duplicate(true)
	var before := Composition.resolve(original.shot, owner, {"event": origin_id, "node": original.id})
	var after := Composition.resolve(shot, owner, {"event": target_id, "node": fresh})
	if not before.problem.is_empty() or not after.problem.is_empty() or before.shot != after.shot:
		return "同じ参照先で演出を開けません。元の場面の子演出と参照先を確認してください。"
	# コピーするのは演出の中身だけ。次の場面は作者が決める。
	var title := "%s（複製）" % original.get("title", original.id)
	expected.nodes.append({"id": fresh, "kind": "shot", "title": title, "next": "", "shot": shot})
	select_event(target_index, expected.nodes.size() - 1)
	_changed()
	_status.text = "「%s」を未接続で複製しました。必要なら前の場面の行き先と、この場面の［次の場面］を設定してください。" % title
	return ""


# #1191：この場面へ進む入口を「場面名の［欄の名前］」の形で並べる。イベントの最初の場面なら先頭に書く。
func _entrances(event: Dictionary, node_id: String) -> PackedStringArray:
	var found := PackedStringArray()
	if event.get("start") == node_id:
		found.append("イベントの［最初の場面］")
	for other: Variant in event.get("nodes", []):
		if not other is Dictionary or other.get("id") == node_id:
			continue
		var title := String(other.get("title", other.get("id", "")))
		var fields: Dictionary = LINK_TITLES.get(String(other.get("kind", "")), {})
		for key: String in fields:
			if other.get(key) == node_id:
				found.append("「%s」の［%s］" % [title, fields[key]])
		var options: Variant = other.get("options", [])
		if options is Array:
			for i in options.size():
				if options[i] is Dictionary and options[i].get("next") == node_id:
					found.append("「%s」の選択肢 %d の［選んだ先］" % [title, i + 1])
	return found


func add_node(kind: String) -> void:
	var event := _event()
	if event.is_empty():
		_status.text = "先にイベントを足してください。"
		return
	if kind == "battle" and scenario.bases.is_empty():
		_status.text = "先に出撃先の拠点を作ってください。"
		return
	var node := {"id": _new_id(kind, event.nodes), "kind": kind}
	var next: String = event.start
	for candidate: Dictionary in event.nodes:
		if candidate.kind == "end":
			next = candidate.id
			break
	# 選んでいる場面が「次」を1つだけ持つなら、その次に差し込む（#854）。
	var previous := _node()
	var insert_at: int = event.nodes.size()
	if not previous.is_empty() and previous.kind in SINGLE_NEXT_KINDS and String(previous.get("next", "")) != "":
		next = String(previous.next)
		insert_at = node_index + 1
	match kind:
		"shot": node.merge({"shot": {"duration": 4.0, "tracks": []}, "next": next})
		"dialogue": node.merge({"speaker": "", "text": "", "next": next})
		"choice": node.merge({"text": "", "options": [{"label":"進む", "value":"go", "next":next}]})
		"branch": node.merge({"lua": "return true", "yes": next, "no": next})
		"lua_effect": node.merge({"lua": "-- open_road('拠点ID', '拠点ID')", "next": next})
		"battle": node.merge({"base": scenario.bases[0].id, "win": next, "lose": next, "text": ""})
		"end": node["text"] = ""
	event.nodes.insert(insert_at, node)
	if insert_at < event.nodes.size() - 1:
		previous.next = node.id
	select_node(insert_at)
	_changed()


func _new_id(prefix: String, values: Array) -> String:
	var ids := values.map(func(item: Dictionary): return item.id)
	var count := 1
	while ("%s_%d" % [prefix, count]) in ids:
		count += 1
	return "%s_%d" % [prefix, count]


# #1168：選択肢の行（文・Lua値・行き先の1組）に［↑］［↓］を付ける。端では押せない。
func _choice_move_buttons(n: Dictionary, i: int) -> void:
	var row := HBoxContainer.new()
	row.name = "EventChoiceMove%d" % (i + 1)
	_fields.add_child(row)
	var up := _button(row, "↑", move_choice_option.bind(n, i, -1))
	up.name = &"Up"
	up.disabled = i == 0
	var down := _button(row, "↓", move_choice_option.bind(n, i, 1))
	down.name = &"Down"
	down.disabled = i >= n.options.size() - 1


# 選択肢 i を delta（-1 で上、+1 で下）だけ動かす。元の並びを取り消し用に残す。
func move_choice_option(n: Dictionary, i: int, delta: int) -> void:
	var options: Array = n.options
	var j: int = i + delta
	if j < 0 or j >= options.size():
		return
	_choice_undo.append({"node": n, "from": i, "to": j, "size": options.size()})
	var moved: Variant = options[i]
	options.remove_at(i)
	options.insert(j, moved)
	_rebuild()
	_changed()


# 直前の並べ替えを1回分戻す。戻せるものが無ければ何もしない。
func undo_choice_reorder() -> bool:
	if _choice_undo.is_empty():
		return false
	var entry: Dictionary = _choice_undo.pop_back()
	var n: Dictionary = entry.node
	var options: Array = n.get("options", [])
	if not is_same(n, _node()) or options.size() != int(entry.size):
		_choice_undo.clear()
		return false
	options.insert(int(entry.from), options.pop_at(int(entry.to)))
	_rebuild()
	_changed()
	return true


func _rebuild() -> void:
	_stop_dialogue_voice()
	for c in _fields.get_children():
		_fields.remove_child(c)
		c.queue_free()
	_shot.hide()
	var n := _node()
	_settings_toggle.visible = n.get("kind") == "shot"
	_show_event_settings(_settings_toggle.button_pressed)
	if n.get("kind") != "shot":
		_shot.end_edit_session()
	var event := _event()
	if event.is_empty():
		_label(_fields, "イベントを足して、会話や演出をつなぎます。", 16)
		return
	_text("イベント名", event.get("name", event.id), func(t: String):
		var previous: String = event.get("name", event.id)
		event.name = t
		_rename_event_picker_item(previous, t))
	_automatic_event_editor(event)
	var start_options := _node_options()
	_picker("最初の場面", start_options, event.start, _set_event_start.bind(event))
	var chapters := _chapter_options(event.id)
	_picker("イベント共通の次章", chapters, event.get("next_event", ""), func(id: String): event.next_event = id).name = &"EventNextEvent"
	for side: Dictionary in scenario.get("factions", []):
		if side.get("neutral", false) or side.get("dormant", false):
			continue
		var enabled := CheckBox.new()
		enabled.text = "%s で始めたときに開く" % side.name
		enabled.button_pressed = scenario.get("intro_events", {}).get(side.id) == event.id
		enabled.toggled.connect(func(on: bool):
			if not scenario.has("intro_events"):
				scenario.intro_events = {}
			if on:
				scenario.intro_events[side.id] = event.id
			else:
				scenario.intro_events.erase(side.id)
			_changed())
		_fields.add_child(enabled)
	_fields.add_child(HSeparator.new())
	if n.is_empty():
		return
	_label(_fields, Flow.NODE_KINDS[n.kind] + "　" + n.id, 20)
	_scene_route_note()
	_text("場面名", n.get("title", n.id), func(t: String):
		n.title = t
		_fill_node_list())
	match n.kind:
		"shot":
			_link(n, "次の場面", "next")
			_shot.show()
			_shot.edit_shot(n.shot, scenario, event.id, n.id)
		"dialogue":
			_dialogue_editor(n)
			_button(_fields, "会話を演出に複製…", _offer_dialogue_shot.bind(n))
			# #1177：複製した演出と元の会話は本文を別々に持つ。あとから開いても分かるように常に書いておく。
			var copy_note := _label(_fields, "演出に複製した場面とこの会話は、本文を別々に持ちます。片方を直しても、もう片方は変わりません。"
				+ "遊ぶときに使われるのは、前の場面や［最初の場面］からつながっている方です（場面名の上の案内で確かめられます）。", 14)
			copy_note.name = &"ScenarioDialogueCopyNote"
			copy_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_link(n, "クリック後", "next")
		"choice":
			_multiline("質問", n.text, func(t: String): n.text = t)
			for i in n.options.size():
				var option: Dictionary = n.options[i]
				var label_edit := _text("選択肢 %d" % (i + 1), option.label, func(t: String): option.label = t)
				label_edit.name = "EventChoiceLabel%d" % (i + 1)
				label_edit.placeholder_text = "プレイヤーに見せる文字（必須）"
				if Flow.is_blank_label(option.label):
					var warn := _label(_fields, "⚠ 空欄は本編に出ません。下見は空欄、配布は全行が空欄だと止まります。")
					warn.name = "EventChoiceEmpty%d" % (i + 1)
					warn.add_theme_color_override("font_color", Color("#f0b54a"))
				_text("Luaで使う値", option.value, func(t: String): option.value = t)
				var destination := _link(option, "選んだ先", "next", true)
				destination.name = "EventChoiceDestination%d" % (i + 1)
				if n.options.size() > 1:
					_choice_move_buttons(n, i)
					_button(_fields, "この選択肢を外す", func():
						_choice_undo.clear()
						n.options.remove_at(i)
						_rebuild()
						_changed())
			if not _choice_undo.is_empty() and is_same(_choice_undo.back().node, n):
				var undo_button := _button(_fields, "並べ替えを元に戻す", undo_choice_reorder)
				undo_button.name = &"EventChoiceUndo"
			_button(_fields, "選択肢を足す", func():
				_choice_undo.clear()
				n.options.append({"label": "", "value": "", "next": event.start})
				_rebuild()
				_changed())
		"branch":
			_condition_editor(n)
		"lua_effect":
			_effect_editor(n)
		"battle":
			_battle_destination(n)
			_multiline("出撃前に表示", n.get("text", ""), func(t: String): n.text = t)
			var objective := _text("出撃待ちの目標", n.get("objective", ""), func(t: String): n.objective = t)
			objective.name = &"BattleObjective"
			objective.max_length = Flow.BATTLE_OBJECTIVE_LENGTH
			objective.placeholder_text = "戦略地図の上に表示（空欄なら非表示）"
			_link(n, "勝った後", "win").name = BATTLE_FIELD_CONTROLS.win
			_link(n, "負けた後", "lose").name = BATTLE_FIELD_CONTROLS.lose
			_optional_battle_link(n, "retreat", "撤退した後", "負けた後と同じ")
			_optional_battle_link(n, "timeout", "時間切れの後", "通常の勝敗に従う")
		"end":
			_multiline("結末", n.get("text", ""), func(t: String): n.text = t)
			var endings := {null: "イベント共通の設定を使う", "": "この結末で終える"}
			for id: String in chapters:
				if not id.is_empty():
					endings[id] = chapters[id]
			_picker("この結末の次章", endings, n.get("next_event"), _set_ending_chapter.bind(n)).name = &"EndingNextEvent"


# #1191：選んだ場面が最初の場面からたどれないときは、一覧の印と同じ説明を編集欄の上にも出す。
# 別の場面へ移ってから戻っても、複製などがまだつながっていないことを確かめられる。
func _scene_route_note() -> void:
	var note := _label(_fields, "", 14)
	note.name = &"EventSceneRoute"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# #1177：冒頭からつながっている場面には、どこから進んでくるかを出す。元の会話と演出への複製のどちらが遊ぶ流れにあるか見分けられる。
	var entrances := _label(_fields, "", 14)
	entrances.name = &"EventSceneEntrances"
	entrances.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entrances.add_theme_color_override("font_color", Color("#9fd3a8"))
	_update_scene_route_note()


# 行き先を変えたら、選んでいる場面の説明も今のつながりに合わせる。
func _update_scene_route_note() -> void:
	var note := _fields.get_node_or_null(^"EventSceneRoute") as Label
	var node := _node()
	if note == null or node.is_empty():
		return
	var event := _event()
	var lost := not reachable_ids(event).has(node.id)
	var part := lost and not Composition.referrer(scenario, event.id, node.id).is_empty()
	note.visible = lost
	note.text = ("◇ " if part else "⚠ ") + unreachable_note(event, node.id) if lost else ""
	var entrances := _fields.get_node_or_null(^"EventSceneEntrances") as Label
	if entrances != null:
		entrances.visible = not lost
		entrances.text = "" if lost else "冒頭からつながっています。この場面へ進む入口：%s" % "・".join(_entrances(event, node.id))
	if part or not lost:
		note.remove_theme_color_override("font_color")
	else:
		note.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))


# 一場面の台詞を順に置き、選んだ一行だけを編集する。
func _dialogue_editor(node: Dictionary) -> void:
	var lines := Flow.dialogue_lines(node)
	_dialogue_index = clampi(_dialogue_index, 0, lines.size() - 1)
	var line: Dictionary = lines[_dialogue_index]
	var toolbar := HBoxContainer.new()
	_fields.add_child(toolbar)
	var order := OptionButton.new()
	order.name = &"ScenarioDialogueRows"
	order.fit_to_longest_item = false
	order.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	order.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in lines.size():
		order.add_item(_dialogue_row_name(lines[i], i))
		order.set_item_tooltip(i, String(lines[i].text))
	order.select(_dialogue_index)
	order.item_selected.connect(func(i: int):
		_dialogue_index = i
		_rebuild())
	toolbar.add_child(order)
	_button(toolbar, "上へ", _move_dialogue_line.bind(lines, -1)).disabled = _dialogue_index == 0
	_button(toolbar, "下へ", _move_dialogue_line.bind(lines, 1)).disabled = _dialogue_index == lines.size() - 1
	var people := {"": "自由に名前を入力"}
	for person: Dictionary in scenario.get("persons", []):
		people[person.id] = "%s（%s）" % [person.get("name", person.id), person.id]
	var selected := String(line.get("person", ""))
	if not people.has(selected):
		people[selected] = "見つからない人材（%s）" % selected
	var pick := _picker("話し手の選び方", people, selected, func(id: String):
		if id != line.get("person", ""):
			line.erase("expression")
		if id.is_empty():
			line.erase("person")
		else:
			line.person = id
			var person := Flow.dialogue_person(line, scenario)
			if person.has("name"):
				line.speaker = person.name
		node.lines = lines
		_rebuild())
	pick.name = &"ScenarioDialoguePerson"
	pick.fit_to_longest_item = false
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var person_ids := people.keys()
	for i in person_ids.size():
		pick.set_item_metadata(i, person_ids[i])
	if selected.is_empty():
		_text("話し手", line.get("speaker", ""), func(value: String):
			line.speaker = value
			order.set_item_text(_dialogue_index, _dialogue_row_name(line, _dialogue_index))
			if not node.has("lines"):
				node.speaker = value).name = &"ScenarioDialogueFreeName"
	_dialogue_portrait(line)
	_multiline("会話", line.text, func(value: String):
		line.text = value
		order.set_item_tooltip(_dialogue_index, value)
		if not node.has("lines"):
			node.text = value).name = &"ScenarioDialogueLineText"
	_dialogue_voice_editor(node, lines, line)
	var actions := HBoxContainer.new()
	_fields.add_child(actions)
	_button(actions, "台詞を足す", func():
		lines.append({"speaker": "", "text": ""})
		node.lines = lines
		_dialogue_index = lines.size() - 1
		_rebuild()
		_changed()
		_fields.find_child("ScenarioDialogueLineText", true, false).grab_focus())
	_button(actions, "この台詞を外す", func():
		lines.remove_at(_dialogue_index)
		_rebuild()
		_changed()).disabled = lines.size() <= 1


# 同じ台詞を演出の編集に持ち込めるよう、新しい場面として複製する。
func _offer_dialogue_shot(node: Dictionary) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "会話を演出に複製"
	dialog.transient = true
	dialog.exclusive = true
	dialog.dialog_text = "字幕・立ち絵・音声を編集できる演出を作ります。再生に使うには、前の場面か「最初の場面」からその演出を選んでください。"
	dialog.ok_button_text = "閉じる"
	dialog.add_button("顔の絵で複製", true, "face")
	dialog.add_button("骨の立ち絵で複製", true, "rig")
	dialog.custom_action.connect(func(choice: String):
		dialog.hide()
		dialog.queue_free()
		_copy_dialogue_shot(node, choice == "rig"))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(660, 0))


func _copy_dialogue_shot(node: Dictionary, prefer_rig: bool) -> void:
	var shot := DialogueShot.from_dialogue(node, scenario, prefer_rig)
	if shot.is_empty():
		_status.text = "この会話を演出に複製できません。台詞の数、長さ、参照素材を確認してください。"
		return
	var event := _event()
	var insert_at := node_index + 1
	var variant := "骨優先" if prefer_rig else "顔の絵"
	var copy := {"id": _new_id("shot", event.nodes), "kind": "shot", "shot": shot,
		"title": "%s（演出・%s）" % [node.get("title", node.id), variant], "next": node.next}
	event.nodes.insert(insert_at, copy)
	select_node(insert_at)
	_changed()
	var entrances := _entrances(event, String(node.id))
	var now := "今は %s から元の会話へ進みます。" % "・".join(entrances) if not entrances.is_empty() else ""
	_status.text = "演出に複製しました。%s再生に使うには、前の場面の［クリック後］などの行き先をこの演出に変えてください。" % now


# 音声の参照は台詞と一緒に保存し、選んだ行だけを試聴できる。
func _dialogue_voice_editor(node: Dictionary, lines: Array, line: Dictionary) -> void:
	var row := HBoxContainer.new()
	_fields.add_child(row)
	_label(row, "音声")
	var source := String(line.get("voice", ""))
	var file := _label(row, "未設定" if source.is_empty() else source.get_file())
	file.name = &"ScenarioDialogueVoiceFile"
	file.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	file.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	file.tooltip_text = source
	_button(row, "音声を選ぶ…", _choose_dialogue_voice.bind(node, lines, line))
	_voice_button = _button(row, "試聴", _listen_dialogue_voice.bind(source))
	_voice_button.name = &"ScenarioDialogueVoiceListen"
	_voice_button.disabled = source.is_empty()
	_button(row, "解除", func():
		line.erase("voice")
		_rebuild()
		_changed()).disabled = source.is_empty()


func _choose_dialogue_voice(node: Dictionary, lines: Array, line: Dictionary) -> void:
	var dialog := FileDialog.new()
	dialog.title = "台詞の音声を選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray([Canvas.audio_file_filter()])
	var source := String(line.get("voice", ""))
	dialog.current_dir = ProjectSettings.globalize_path("res://library/") if source.is_empty() \
		else ProjectSettings.globalize_path(MotionRig.image_path(Canvas.SOURCE_BASE, source)).get_base_dir()
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		var problem := Authoring.Assets.new().replacement_problem("audio", path)
		if not problem.is_empty():
			_status.text = problem
			return
		line.voice = ProjectSettings.localize_path(path)
		node.lines = lines
		_rebuild()
		_changed())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _listen_dialogue_voice(source: String) -> void:
	if _voice_preview != null and _voice_preview.playing:
		_stop_dialogue_voice()
		return
	var sample := Player.load_dialogue_voice(source)
	if sample == null:
		var path := MotionRig.image_path(Canvas.SOURCE_BASE, source)
		_status.text = Canvas.ExternalAudio.MISSING_PROBLEM if Canvas.missing_audio_decoder(path) \
			else "この音声を開けません。" + Authoring.Assets.AUDIO_REPLACEMENT_PROBLEM
		return
	if _voice_preview == null:
		_voice_preview = AudioStreamPlayer.new()
		_voice_preview.name = &"ScenarioDialogueVoicePreview"
		add_child(_voice_preview)
		# 最後まで流れたら［試聴］に戻す。
		_voice_preview.finished.connect(_show_voice_idle)
	_voice_preview.stream = sample
	_voice_preview.play()
	if _voice_preview.playing and is_instance_valid(_voice_button):
		_voice_button.text = "停止"
		_voice_button.tooltip_text = "もう一度押すと試聴を止めます。"


# 台詞から人材の顔を参照するので、配布作品にも同じ素材を一つだけ入れる。
func _dialogue_portrait(line: Dictionary) -> void:
	var person := Flow.dialogue_person(line, scenario)
	var portraits: Dictionary = person.get("portraits", {})
	if portraits.is_empty():
		return
	var options := {"": "基本"}
	var names := portraits.keys()
	names.sort()
	for key: String in names:
		if key != "default":
			options[key] = key
	var current := String(line.get("expression", ""))
	if not options.has(current):
		options[current] = "%s（未登録）" % current
	if options.size() > 1:
		_picker("表情", options, current, func(key: String):
			if key.is_empty():
				line.erase("expression")
			else:
				line.expression = key).name = &"ScenarioDialogueExpression"
	_picker("顔の位置", {"left": "左", "right": "右"}, line.get("portrait_side", "left"), func(side: String):
		if side == "left":
			line.erase("portrait_side")
		else:
			line.portrait_side = side).name = &"ScenarioDialoguePortraitSide"


func _dialogue_row_name(line: Dictionary, index: int) -> String:
	var person := Flow.dialogue_person(line, scenario)
	var speaker := String(person.get("name", line.get("speaker", ""))).strip_edges()
	if speaker.is_empty():
		return "台詞 %d" % (index + 1)
	var short_name := speaker.left(13) + ("…" if speaker.length() > 13 else "")
	return "%d　%s" % [index + 1, short_name]


func _move_dialogue_line(lines: Array, offset: int) -> void:
	var destination := _dialogue_index + offset
	var line: Dictionary = lines[_dialogue_index]
	lines.remove_at(_dialogue_index)
	lines.insert(destination, line)
	_dialogue_index = destination
	_rebuild()
	_changed()


# 出撃先をIDで選び、その拠点の戦場を戦略地図側で設定する。
func _battle_destination(node: Dictionary) -> void:
	var options := {}
	var name_counts := {}
	for base: Dictionary in scenario.bases:
		var label: String = base.get("name", base.id)
		options[base.id] = label
		name_counts[label] = int(name_counts.get(label, 0)) + 1
	for id: String in options:
		var label: String = options[id]
		if name_counts[label] > 1:
			options[id] = "%s（%s）" % [label, id]
	var settings := Button.new()
	settings.name = &"BattleMapSettings"
	settings.text = "出撃先の戦場設定…"
	settings.disabled = not options.has(node.get("base"))
	settings.pressed.connect(func(): battle_map_requested.emit(String(node.base)))
	_picker("出撃先", options, node.get("base", ""), func(id: String):
		node.base = id
		settings.disabled = false).name = BATTLE_FIELD_CONTROLS.base
	_fields.add_child(settings)


# 変更の記述と次の場面を設定する。実データには通常プレイで適用する。
func _effect_editor(node: Dictionary) -> void:
	var actions := HBoxContainer.new()
	_fields.add_child(actions)
	var pick := Button.new()
	pick.text = "地図からIDを選ぶ…"
	actions.add_child(pick)
	pick.name = &"ScenarioWorldPick"
	var try_change := _button(actions, "この変更を下見", _play.bind(true))
	try_change.name = &"ScenarioWorldTry"
	_label(_fields, "開通　open_road('拠点ID', '拠点ID')")
	_label(_fields, "道の新設　add_road('拠点ID', '拠点ID')")
	_label(_fields, "守備敗北時の撤退優先先　set_retreat_route('出発元ID', '撤退先ID', true / false)")
	_label(_fields, "再開発　redevelop_town('拠点ID', '新しい表示名', 'city')")
	_label(_fields, "外観　町 town ／ 市街 city ／ 砦 fort ／ 城 castle ／ 森 forest ／ 遺跡 ruin")
	_label(_fields, "指揮交代　set_faction_leader('勢力ID', '人材ID')")
	_label(_fields, "移管　transfer_base('拠点ID', '元の勢力ID', '移管先ID')")
	_label(_fields, "部隊移管　transfer_person('人材ID', '元の勢力ID', '移管先ID')")
	_label(_fields, "城の公開　reveal_fortress('城ID', '進軍元の拠点ID')")
	_label(_fields, "拠点の公開・非公開　set_base_visible('拠点ID', true / false)")
	_label(_fields, "部隊配置　move_person('人材ID', '配置元ID', '配置先ID')")
	_label(_fields, "勢力の関係　set_faction_relation('勢力ID', '勢力ID', 'allied')")
	var edit := CodeEdit.new()
	edit.name = &"ScenarioEffectLua"
	edit.custom_minimum_size.y = 160
	edit.gutters_draw_line_numbers = true
	edit.text = node.lua
	_fields.add_child(edit)
	pick.pressed.connect(_pick_world_reference.bind(edit))
	edit.text_changed.connect(func():
		node.lua = edit.text
		_changed())
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(_fields, edit, "world")
	_link(node, "変更した後", "next")


# 選んだ拠点と道路を文字で示し、作者の操作でLua欄へ挿入する。
func _pick_world_reference(code: CodeEdit) -> void:
	var dialog := AcceptDialog.new()
	dialog.name = &"ScenarioWorldPickerWindow"
	dialog.title = "拠点・道路のIDを選ぶ"
	dialog.ok_button_text = "閉じる"
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(760, 450)
	dialog.add_child(layout)
	_label(layout, "拠点は印、道路は線をクリックするとIDが表示されます。")
	var map := WorldMapPreview.new()
	map.name = &"ScenarioWorldPickerMap"
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(map)
	var field := LineEdit.new()
	field.name = &"ScenarioWorldReference"
	field.editable = false
	field.placeholder_text = "拠点IDまたは道路の両端"
	layout.add_child(field)
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	var insert := _button(actions, "Luaに挿入", func():
		if is_instance_valid(code):
			code.insert_text_at_caret(field.text)
			code.grab_focus.call_deferred()
		dialog.queue_free())
	insert.name = &"ScenarioWorldInsert"
	var copy := _button(actions, "コピー", func(): DisplayServer.clipboard_set(field.text))
	insert.disabled = true
	copy.disabled = true
	var set_reference := func(value: String):
		field.text = value
		insert.disabled = false
		copy.disabled = false
	map.base_picked.connect(func(id: String): set_reference.call(JSON.stringify(id)))
	map.road_picked.connect(func(a: String, b: String):
		set_reference.call("%s, %s" % [JSON.stringify(a), JSON.stringify(b)]))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	map.show_maps(_world_map_snapshot(null, true), {},
		StrategyData.map_texture(String(scenario.get("map_image", "strategy/world.png"))), true)
	dialog.size = Vector2i(920, 605)
	dialog.popup_centered()


# 絵に必要な値だけを写す。実戦と同じ通行・公開判定を使い、元の地図を変えない。
func _world_map_snapshot(strategy: StrategyCore, picking := false) -> Dictionary:
	var result := {"bases": [], "roads": [], "factions": [], "closed_roads": [], "directed_roads": []}
	var source_bases: Array = scenario.get("bases", []) if strategy == null else strategy.bases.values()
	for site: Dictionary in source_bases:
		result.bases.append({"id": site.id, "name": site.get("name", site.id), "owner": site.get("owner", ""),
			"x": site.get("x", 0), "y": site.get("y", 0), "kind": StrategyCore.base_appearance(site),
			"visible": StrategyCore._base_is_visible(site)})
	var source_factions: Array = scenario.get("factions", []) if strategy == null else strategy.factions
	for faction: Dictionary in source_factions:
		result.factions.append({"id": faction.id, "name": faction.get("name", faction.id),
			"color": faction.get("color", "#87939b")})
	var source_roads: Array = scenario.get("roads", []) if strategy == null else strategy.active_road_pairs
	for road: Array in source_roads:
		result.roads.append(road.duplicate())
		if strategy != null and not strategy.is_road_active(road[1], road[0]):
			result.directed_roads.append(road.duplicate())
	if picking:
		for road: Array in scenario.get("closed_roads", []):
			result.closed_roads.append(road.duplicate())
	return result


# 開始条件は場面ではなくイベントに属する。空欄の作品には自動起動がない。
func _automatic_event_editor(event: Dictionary) -> void:
	var section := FoldableContainer.new()
	section.name = &"ScenarioEventTrigger"
	section.title = "開始条件（Lua）"
	section.folded = String(event.get("trigger_lua", "")).is_empty()
	_fields.add_child(section)
	var fields := VBoxContainer.new()
	section.add_child(fields)
	_label(fields, "プレイヤーが操作できるときに、一度だけ開始します。空欄なら自動で開始しません。", 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lua := CodeEdit.new()
	lua.name = &"ScenarioEventTriggerLua"
	lua.custom_minimum_size.y = 92
	lua.gutters_draw_line_numbers = true
	lua.text = event.get("trigger_lua", "")
	var tools := HBoxContainer.new()
	fields.add_child(tools)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(tools, lua, "condition")
	_button(tools, "月を調べる例を挿入", func(): lua.insert_text_at_caret("return month() >= 6"))
	fields.add_child(lua)
	var priorities := HBoxContainer.new()
	fields.add_child(priorities)
	var caption := _label(priorities, "優先度")
	caption.tooltip_text = "複数が成立したら数字の大きい順。同じ数字ならイベント一覧の順です。"
	var priority := SpinBox.new()
	priority.name = &"ScenarioEventTriggerPriority"
	priority.min_value = -1000
	priority.max_value = 1000
	priority.step = 1
	priority.value = float(event.get("trigger_priority", 0))
	priority.tooltip_text = caption.tooltip_text
	priorities.add_child(priority)
	priority.value_changed.connect(func(value: float):
		if is_zero_approx(value):
			event.erase("trigger_priority")
		else:
			event.trigger_priority = int(value)
		_changed())
	var result := Label.new()
	result.name = &"ScenarioEventTriggerResult"
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lua.text_changed.connect(func():
		if lua.text.strip_edges().is_empty():
			event.erase("trigger_lua")
		else:
			event.trigger_lua = lua.text
		result.text = ""
		_changed())
	_button(fields, "開始条件を試す", func():
		if lua.text.strip_edges().is_empty():
			result.text = "開始条件が空欄です。"
			return
		var faction: String = _preview_faction.get_selected_metadata()
		var initial := _new_preview_strategy(faction)
		var world := _strategy_world(initial) if initial != null else _initial_condition_world()
		var decision: Variant = Flow.evaluate_condition(lua.text, {"faction": faction, "world": world})
		if decision is bool:
			result.text = "成立（作品の開始時）" if decision else "不成立（作品の開始時）"
		else:
			result.text = "Luaのエラー　" + String(decision))
	fields.add_child(result)


# 実際の進行と独立した入力で、選んだ場面のLuaだけを試す。
func _condition_editor(node: Dictionary) -> void:
	var heading := HBoxContainer.new()
	_fields.add_child(heading)
	var title := _label(heading, "Lua条件")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var examples := MenuButton.new()
	examples.name = &"ScenarioConditionExamples"
	examples.text = "関数と用例 ▾"
	examples.tooltip_text = "選んだ用例をカーソル位置や選択範囲に挿入します。"
	heading.add_child(examples)
	var popup := examples.get_popup()
	for i in CONDITION_EXAMPLES.size():
		var entry: Array = CONDITION_EXAMPLES[i]
		popup.add_item(entry[0], i)
		popup.set_item_tooltip(i, entry[1])
	var edit := CodeEdit.new()
	edit.name = &"ScenarioConditionLua"
	edit.custom_minimum_size.y = 116
	edit.gutters_draw_line_numbers = true
	edit.text = node.lua
	_fields.add_child(edit)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(heading, edit, "condition")
	popup.id_pressed.connect(func(i: int):
		edit.insert_text_at_caret(CONDITION_EXAMPLES[i][1])
		edit.grab_focus())
	var result := Label.new()
	result.name = &"ScenarioConditionResult"
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var invalidate := func(_value = null): result.text = ""
	edit.text_changed.connect(func():
		node.lua = edit.text
		invalidate.call()
		_changed())
	var destinations := _node_options()
	_picker("成立したとき", destinations, node.yes, func(id: String):
		node.yes = id
		invalidate.call())
	_picker("不成立のとき", destinations, node.no, func(id: String):
		node.no = id
		invalidate.call())

	var trial_fields := HBoxContainer.new()
	_fields.add_child(trial_fields)
	var choice_field := VBoxContainer.new()
	trial_fields.add_child(choice_field)
	choice_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(choice_field, "下見の選択肢の値")
	var choice := LineEdit.new()
	choice.name = &"ScenarioConditionChoice"
	choice.placeholder_text = "空欄は選択なし"
	choice_field.add_child(choice)
	choice.text_changed.connect(invalidate)
	var battle_field := VBoxContainer.new()
	trial_fields.add_child(battle_field)
	_label(battle_field, "下見の戦闘結果")
	var battle := OptionButton.new()
	battle.name = &"ScenarioConditionBattle"
	battle_field.add_child(battle)
	battle.add_item("戦闘なし")
	battle.set_item_metadata(0, "")
	battle.add_item("勝利（win）")
	battle.set_item_metadata(1, "win")
	battle.add_item("敗北（lose）")
	battle.set_item_metadata(2, "lose")
	battle.add_item("撤退")
	battle.set_item_metadata(3, "retreat")
	battle.add_item("時間切れ・守り側")
	battle.set_item_metadata(4, "timeout_win")
	battle.add_item("時間切れ・攻め側")
	battle.set_item_metadata(5, "timeout_lose")
	battle.item_selected.connect(invalidate)
	_label(_fields, "下見で起きた合図（1行に1つ）", 14)
	var signals := TextEdit.new()
	signals.name = &"ScenarioPreviewBattleSignals"
	signals.placeholder_text = "橋の崩落\n援軍の到着"
	signals.custom_minimum_size.y = 60
	signals.text_changed.connect(invalidate)
	_fields.add_child(signals)
	_label(_fields, "下見の拠点・人材・時期は作品の開始時の値を使います。", 14)
	# #1197：この欄の値は［冒頭から下見］［選んだ場面から下見］には渡らない。
	var trial_only := _label(_fields, "上の選択肢の値・戦闘結果・合図は［条件を試す］専用です。［冒頭から下見］［選んだ場面から下見］には渡りません。", 14)
	trial_only.name = &"ScenarioConditionTrialOnly"
	trial_only.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var trial := HBoxContainer.new()
	_fields.add_child(trial)
	_button(trial, "条件を試す", func():
		var outcome: String = battle.get_selected_metadata()
		var withdrew := outcome == "retreat"
		var timed_out := outcome.begins_with("timeout_")
		var verdict := "lose" if withdrew else outcome.trim_prefix("timeout_")
		var faction: String = _preview_faction.get_selected_metadata()
		var initial := _new_preview_strategy(faction)
		var world := _strategy_world(initial) if initial != null else _initial_condition_world()
		var recorded: Array = []
		for id: String in signals.text.split("\n", false):
			recorded.append(id.strip_edges())
		var facts := {"faction": faction, "choice": choice.text, "battle": verdict,
			"battle_withdrawn": withdrew, "battle_timed_out": timed_out, "battle_signals": recorded, "world": world}
		var decision: Variant = Flow.evaluate_condition(edit.text, facts)
		if decision is bool:
			var id: String = node.yes if decision else node.no
			result.text = "%s → %s" % ["成立" if decision else "不成立", destinations.get(id, id)]
		else:
			result.text = "Luaのエラー　" + String(decision)).name = &"ScenarioConditionCheck"
	trial.add_child(result)


# 最初の場面を変えたら、たどれる場面の印と説明も付け直す（#1191）。
func _set_event_start(id: String, event: Dictionary) -> void:
	event.start = id
	_fill_node_list()


# 共通を選んだ結末は設定自体を消し、終了を選んだ結末は空の行き先を保存する。
func _set_ending_chapter(id: Variant, node: Dictionary) -> void:
	if id == null:
		node.erase("next_event")
	else:
		node.next_event = id


# #1260：次章の候補（IDと表示名）。同じ表示名のイベントが並ぶときだけ、名前にIDを添えて見分けられるようにする。
# 「なし」など決まった項目と同じ名前のイベントにもIDを添える。値はIDのままなので、並び順を変えても接続先は変わらない。
func _chapter_options(current_id: String) -> Dictionary:
	var chapters := {"": "なし"}
	var name_counts := {"なし": 1, "イベント共通の設定を使う": 1, "この結末で終える": 1}
	for e: Dictionary in scenario.events:
		if e.id == current_id:
			continue
		var label: String = e.get("name", e.id)
		chapters[e.id] = label
		name_counts[label] = int(name_counts.get(label, 0)) + 1
	for id: String in chapters.keys():
		if not id.is_empty() and int(name_counts[chapters[id]]) > 1:
			chapters[id] = "%s（%s）" % [chapters[id], id]
	return chapters


func _node_options() -> Dictionary:
	var options := {}
	for node: Dictionary in _event().nodes:
		options[node.id] = Flow.NODE_KINDS[node.kind] + "　" + node.get("title", node.id)
	return options


func _link(node: Dictionary, title: String, key: String, distinguish_same_names := false) -> OptionButton:
	var options := _node_options()
	var full_labels := {}
	if distinguish_same_names:
		# 選択肢の行き先だけ、同名の候補を狭い欄でも先頭のIDで見分けられるようにする。
		var counts := {}
		for label: String in options.values():
			counts[label] = int(counts.get(label, 0)) + 1
		var ids := options.keys()
		for index in ids.size():
			var id: String = ids[index]
			var label: String = options[id]
			if int(counts[label]) <= 1:
				continue
			var display_id := id
			if id.length() > 32:
				# 長いIDは候補番号を付けて省略し、先頭と末尾が同じでも区別できるようにする。
				display_id = "%d:%s…%s" % [index + 1, id.left(12), id.right(10)]
				full_labels[index] = "[%s] %s" % [id, label]
			options[id] = "[%s] %s" % [display_id, label]
	var picker := _picker(title, options, node.get(key, ""), func(id: String):
		node[key] = id
		_fill_node_list())
	if not full_labels.is_empty():
		for index: int in full_labels:
			picker.get_popup().set_item_tooltip(index, full_labels[index])
		picker.tooltip_text = full_labels.get(picker.selected, "")
		picker.item_selected.connect(func(index: int): picker.tooltip_text = full_labels.get(index, ""))
	return picker


# 地図で変えた拠点名や設定を、同じ場面を開いたまま読み直す。
func refresh_battle_destination() -> void:
	_rebuild()
	focus_battle_field("base")


# 検査から移った場合に、必要な欄を表示範囲に入れて選ぶ。
func focus_battle_field(key: String) -> void:
	if not BATTLE_FIELD_CONTROLS.has(key):
		return
	_focus_link_picker(String(BATTLE_FIELD_CONTROLS[key]))


# 検査の再照合で確定した現在の選択肢の行き先を開く。
func focus_choice_destination(index: int) -> void:
	_focus_link_picker("EventChoiceDestination%d" % (index + 1))


# 編集欄をスクロールして入力できる状態にする。
func _focus_link_picker(control_name: String) -> void:
	var picker := _fields.get_node_or_null(NodePath(control_name)) as OptionButton
	if picker != null:
		var scroll := _fields.get_parent() as ScrollContainer
		scroll.ensure_control_visible.call_deferred(picker)
		picker.grab_focus.call_deferred()


# 保存された空文字は無効。未選択にして、修正として既定値を選べるようにする。
func _optional_battle_link(node: Dictionary, key: String, title: String, fallback: String) -> void:
	var options := {"": fallback}
	options.merge(_node_options())
	var current: Variant = node.get(key, "")
	if node.has(key) and current == "":
		current = null
	var picker := _picker(title, options, current, _set_optional_battle_link.bind(node, key))
	picker.name = BATTLE_FIELD_CONTROLS[key]


# 専用の場面を外した場合は、従来の勝敗分岐へ任せる。
func _set_optional_battle_link(id: String, node: Dictionary, key: String) -> void:
	if id.is_empty():
		node.erase(key)
	else:
		node[key] = id


func _confirm_delete() -> void:
	var event := _event()
	var n := _node()
	if n.is_empty():
		return
	if event.start == n.id:
		_status.text = "最初の場面を変更してから削除してください。"
		return
	if n.kind == "shot":
		var referring := Composition.referrer(scenario, event.id, n.id)
		if not referring.is_empty():
			_status.text = "「%s」から参照されています。参照を外してから削除してください。" % referring
			return
	for other: Dictionary in event.nodes:
		if other == n:
			continue
		for key in ["next", "yes", "no", "win", "lose", "retreat", "timeout"]:
			if other.get(key) == n.id:
				_status.text = "この場面に向かうつながりを変更してから削除してください。"
				return
		for option: Dictionary in other.get("options", []):
			if option.next == n.id:
				_status.text = "この場面に向かう選択肢を変更してから削除してください。"
				return
	# #1208：確認窓に消す場面の種類・名前・IDを出し、確定時は確認に出した場面だけを消す。
	var ask := ConfirmationDialog.new()
	ask.name = "EventDeleteNodeConfirm"
	ask.title = "場面を削除"
	ask.dialog_text = "次の場面を削除しますか？\n\n%s「%s」\nID：%s\n\n削除した場面は［最近削除した場面…］から戻せます（この作品の編集を終えるまで）。Ctrl+Z では戻りません。" % [
		Flow.NODE_KINDS.get(n.kind, n.kind), String(n.get("title", n.id)), n.id]
	ask.ok_button_text = "削除する"
	ask.cancel_button_text = "やめる"
	add_child(ask)
	var target_event := event
	var target_id: String = n.id
	ask.confirmed.connect(func():
		var at := -1
		for i in target_event.nodes.size():
			if target_event.nodes[i].id == target_id:
				at = i
		if at < 0 or not is_same(_event(), target_event) or target_event.start == target_id:
			_status.text = "確認しているあいだに場面が変わったので、削除しませんでした。"
			ask.queue_free()
			return
		_choice_undo.clear()
		var removed: Dictionary = target_event.nodes.pop_at(at)
		_remember_deleted_scene(target_event, removed, at)
		select_node(mini(at, target_event.nodes.size() - 1))
		if removed.kind == "shot":
			edit_state.forget_shot(target_event.id, removed.id)
		_changed()
		ask.queue_free())
	ask.canceled.connect(ask.queue_free)
	ask.popup_centered()


# #1298：削除した場面を「最近削除した場面」に入れる。上限を超えたら古いものから捨てる。
func _remember_deleted_scene(event: Dictionary, node: Dictionary, index: int) -> void:
	var now := Time.get_datetime_dict_from_system()
	_deleted_scenes.append({"event": event, "event_name": String(event.get("name", event.id)),
		"node": node, "index": index, "time": "%02d:%02d:%02d" % [now.hour, now.minute, now.second]})
	while _deleted_scenes.size() > DELETED_SCENES_MAX:
		_deleted_scenes.pop_front()


# #1319：持ち主（地図の画面）の保管場所をそのまま使う。画面を開き直しても候補が残る。
func share_deleted_scenes(storage: Array) -> void:
	_deleted_scenes = storage


# 最近削除した場面を新しい順に返す（一覧の表示と試験用）。
func deleted_scenes() -> Array:
	var newest_first := _deleted_scenes.duplicate()
	newest_first.reverse()
	return newest_first


# 元のイベントが今も作品にあるか。同じIDで作り直した別のイベントには戻さない。
func _event_position(event: Dictionary) -> int:
	var events: Array = scenario.get("events", [])
	for i in events.size():
		if is_same(events[i], event):
			return i
	return -1


# 一覧の窓を開く。各行に［戻す］を置き、空なら空と知らせる。
func open_deleted_scenes() -> AcceptDialog:
	var old := find_child("RecentDeletedScenes", false, false)
	if old != null:
		old.queue_free()
		remove_child(old)
	var dialog := AcceptDialog.new()
	dialog.name = &"RecentDeletedScenes"
	dialog.title = "最近削除した場面"
	dialog.ok_button_text = "閉じる"
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(720, 0)
	dialog.add_child(box)
	var note := Label.new()
	note.text = "この作品の編集を終える（別の作品を開く）と一覧は消えます（最大%d件。古いものから消えます）。" % DELETED_SCENES_MAX
	box.add_child(note)
	var list := deleted_scenes()
	if list.is_empty():
		var empty := Label.new()
		empty.name = &"RecentDeletedEmpty"
		empty.text = "削除した場面はありません"
		box.add_child(empty)
	for entry: Dictionary in list:
		var row := HBoxContainer.new()
		box.add_child(row)
		var node: Dictionary = entry.node
		var event_name: String = entry.event_name
		var at := _event_position(entry.event)
		if at >= 0:
			event_name = String(entry.event.get("name", entry.event.id))
		else:
			event_name += "（イベントは削除済み）"
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text = "%s　%s「%s」　イベント：%s" % [entry.time, Flow.NODE_KINDS.get(node.kind, node.kind),
			String(node.get("title", node.id)), event_name]
		row.add_child(label)
		var restore := Button.new()
		restore.text = "戻す"
		restore.pressed.connect(_restore_from_dialog.bind(entry, dialog))
		row.add_child(restore)
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
	return dialog


# 一覧の［戻す］：戻したら窓を閉じ、結果を下の案内に出す。
func _restore_from_dialog(entry: Dictionary, dialog: AcceptDialog) -> void:
	restore_deleted_scene(entry)
	dialog.queue_free()


# 削除した場面を元のイベント・元の並び順へ戻す。戻せたら true。
# IDが今ある場面と重なったら新しいIDにし、ほかの場面の行き先は付け替えない（黙って別の場面につなげない）。
func restore_deleted_scene(entry: Dictionary) -> bool:
	var slot := _deleted_scenes.find_custom(func(item: Dictionary) -> bool: return is_same(item, entry))
	if slot < 0:
		return false
	var event_at := _event_position(entry.event)
	if event_at < 0:
		_status.text = "元のイベント「%s」が削除されているので、この場面は戻せません。" % entry.event_name
		return false
	_deleted_scenes.remove_at(slot)
	var event: Dictionary = entry.event
	var node: Dictionary = (entry.node as Dictionary).duplicate(true)
	var old_id: String = node.id
	var ids := (event.nodes as Array).map(func(item: Dictionary) -> String: return item.id)
	if old_id in ids:
		node.id = _new_id(node.kind, event.nodes)
		# 自分自身へ戻る行き先だけは新しいIDに合わせる（同じIDの別の場面につなげない）。
		_relink_self(node, old_id, node.id)
	# 戻す場面の演出に、同じIDで作られた前の場面の保存の基準を引き継がない。
	edit_state.forget_shot(event.id, node.id)
	var index := clampi(int(entry.index), 0, event.nodes.size())
	event.nodes.insert(index, node)
	select_event(event_at, index)
	_changed()
	var notes: Array[String] = []
	if node.id != old_id:
		notes.append("ID「%s」はほかの場面が使っているので、「%s」として戻しました。" % [old_id, node.id])
	var missing: Array[String] = []
	for link: Variant in links_of(node):
		if not link is String or String(link).is_empty() or link == node.id or ids.has(link):
			continue
		var shown := "「%s」" % link
		if not missing.has(shown):
			missing.append(shown)
	if not missing.is_empty():
		notes.append("行き先 %s は今はありません。行き先を選び直してください（作品の検査でも知らせます）。" % "".join(missing))
	if not reachable_ids(event).has(node.id):
		notes.append(unreachable_note(event, node.id))
	_status.text = "場面「%s」を戻しました。%s" % [String(node.get("title", node.id)), "".join(notes)]
	return true


# 場面の行き先のうち、古い自分のIDを指すものを新しいIDへ置き換える。
func _relink_self(node: Dictionary, old_id: String, new_id: String) -> void:
	for key in ["next", "yes", "no", "win", "lose", "retreat", "timeout"]:
		if node.get(key) == old_id:
			node[key] = new_id
	for option: Variant in node.get("options", []):
		if option is Dictionary and option.get("next") == old_id:
			option.next = new_id


# 冒頭と選択中の場面のどちらからでも、下見用の勢力で再生する。
func _play(from_selected := false) -> void:
	var event := _event()
	if event.is_empty() or is_instance_valid(_preview) or (from_selected and _node().is_empty()):
		return
	var invalid := Flow.validate(event)
	if not invalid.is_empty():
		_status.text = invalid
		return
	var empty := Flow.empty_choice_rows(event)
	if not empty.is_empty():
		for i in event.nodes.size():
			if event.nodes[i].id == empty[0][0]:
				select_node(i)
		_status.text = "選択肢の場面「%s」の %d 行目の文字が空です。入力するか、その行を外してから下見してください。" % [empty[0][0], empty[0][1]]
		return
	_stop_dialogue_voice()
	_shot.pause()
	_preview_relations.clear()
	_preview_timed_truces.clear()
	var faction: String = _preview_faction.get_selected_metadata()
	_preview_strategy = _new_preview_strategy(faction)
	var entry: String = _node().id if from_selected else ""
	_preview_from_middle = from_selected
	_preview_chapter(event, {"faction": faction}, entry)


# 条件の試し書きと章の下見は同じ初月の戦略状態を使う。
func _new_preview_strategy(faction: String) -> StrategyCore:
	if not Authoring.validate(scenario, true).is_empty():
		return null
	var initial: StrategyCore = StrategyData.make_core(scenario)
	for side: Dictionary in initial.scenario["factions"]:
		side["player"] = side["id"] == faction
	initial.new_game(0)
	return initial


# 試し書きでも指定された作品の開始値から読める。
func _initial_condition_world(relations: Array = [], timed_truces: Array = []) -> Dictionary:
	var date: Dictionary = scenario.get("start", {})
	var month: Variant = date.get("month")
	var season: Variant = null
	if month is int or month is float:
		var initial := StrategyCore.new()
		initial.rules = Loader.load_json("res://data/strategy/rules.json")
		initial.month = int(month)
		season = initial.season().id
	return Flow.world_facts(scenario.get("bases", []), scenario.get("persons", []),
		{"year": int(date.year) if date.has("year") else null,
			"month": int(month) if month != null else null, "season": season}, scenario.get("factions", []), relations, timed_truces)


# 実際の物語と同じ次章へ下見をつなぐ。
func _preview_chapter(event: Dictionary, facts: Dictionary, entry := "") -> void:
	_preview = Player.new()
	_preview.project = scenario
	_preview.preview = true
	_preview.flow.world_state = _preview_condition_world
	_preview.flow.apply_world_changes = _preview_world_changes
	add_child(_preview)
	_preview.finished.connect(_continue_preview.bind(event))
	# 途中開始には再開用の一時状態を渡す。台本の開始点は本番と共有している。
	var previous := {"node": entry, "context": facts} if not entry.is_empty() else {}
	_preview.begin(event, facts, previous)
	if _preview_from_middle:
		_show_middle_preview_notice(event, entry)


# #1197：途中から始めた下見のあいだ、上の端に勢力・開始場面と、前の選択や勝敗を引き継いでいないことを出す。
# 次章へ続けても同じ下見なので、同じ札を出し続ける。
func _show_middle_preview_notice(event: Dictionary, entry: String) -> void:
	var start := "「%s」の冒頭" % event.get("name", event.id)
	for node: Dictionary in event.get("nodes", []):
		if node.id == entry:
			start = "「%s」" % node.get("title", node.id)
	var plate := PanelContainer.new()
	plate.name = &"PreviewFromMiddleNotice"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	plate.offset_left = 22.0
	plate.offset_right = -22.0
	plate.offset_top = 22.0
	var label := Label.new()
	label.text = "途中から下見中（勢力：%s／開始：%s）　前の選択肢の答えや戦闘の結果は引き継いでいません。" % [
		_preview_faction.get_item_text(_preview_faction.selected), start] \
		+ "前の選択や勝敗で分かれる場面は［冒頭から下見］で確かめてください。"
	label.add_theme_font_size_override("font_size", 16)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plate.add_child(label)
	_preview.add_child(plate)


# 前の場面で反映した土地・所属を条件から参照する。
func _preview_condition_world() -> Dictionary:
	if _preview_strategy == null:
		return _initial_condition_world(_preview_relations, _preview_timed_truces)
	return _strategy_world(_preview_strategy)


# 変更を反映した戦略状態のうち、条件から読める情報を取り出す。
func _strategy_world(strategy: StrategyCore) -> Dictionary:
	return Flow.world_facts(strategy.bases.values(), strategy.persons.values(),
		{"year": strategy.year, "month": strategy.month, "season": strategy.season().get("id"), "round": strategy.round_no},
		strategy.factions, strategy.faction_relations, strategy.timed_truces,
		Flow.road_facts(strategy.road_pairs(), strategy.roads), strategy.chapter_values, strategy.retreat_route_status())


# 変更を検査して下見に知らせる。作品の拠点や道は書き換えない。
func _preview_world_changes(changes: Dictionary) -> String:
	if _preview_strategy == null:
		for row: Array in changes.get("faction_changes", []):
			if row[0] == "union":
				return "勢力併合を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("economy", []).is_empty():
		return "資金・雇用の変更を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("person_forms", []).is_empty():
		return "人材の昇格を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("person_skill_changes", []).is_empty():
		return "人材の技を覚える・忘れる変更を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("chapter_value_changes", []).is_empty():
		return "章の記録を下見するには、先に作品の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("person_level_changes", []).is_empty():
		return "人材のレベル変更を下見するには、先に作品の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("person_battle_bonuses", []).is_empty():
		return "人材の能力補正を下見するには、先に作品の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("person_economy", []).is_empty():
		return "人材の所持金・戦功・信用の変更を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("base_economy", []).is_empty():
		return "拠点の収入を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("fortifications", []).is_empty():
		return "城壁・門の耐久を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("garrisons", []).is_empty():
		return "駐留上限を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("contracts", []).is_empty():
		return "傭兵契約を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and not changes.get("retreat_route_changes", []).is_empty():
		return "撤退優先先を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	if _preview_strategy == null and changes.get("road_access", []).size() > changes.get("roads", []).size():
		return "道の新設・開閉を下見するには、先に作品全体の検査で指摘された箇所を直してください。"
	var before_map := _world_map_snapshot(_preview_strategy) if _preview_strategy != null else {}
	var declared_roads: Array = _preview_strategy.road_pairs().duplicate() if _preview_strategy != null else []
	var problem := _preview_strategy.apply_world_changes(changes) if _preview_strategy != null \
		else StrategyCore.world_change_problem(scenario, scenario.get("bases", []), changes)
	if not problem.is_empty():
		return problem
	var lines := PackedStringArray()
	for row: Array in changes.get("road_access", []):
		var operation := ""
		if row[2] is String and row[2] == "create":
			var pair := [row[0], row[1]]
			if declared_roads.has(pair) or declared_roads.has([row[1], row[0]]):
				operation = "登録済み"
			else:
				operation = "新設"
				declared_roads.append(pair)
		else:
			operation = "開通" if row[2] else "封鎖"
		lines.append("道路の下見　%s・%s（%s）" % [
			_world_change_name("bases", row[0]), _world_change_name("bases", row[1]), operation])
	for row: Array in changes.get("retreat_route_changes", []):
		lines.append("撤退優先先の下見　%s → %s（%s）" % [
			_world_change_name("bases", row[0]), _world_change_name("bases", row[1]),
			"追加" if row[2] else "解除"])
	for row: Array in changes.get("battlefields", []):
		var variant: String = "通常の地図" if row[1].is_empty() else row[1]
		lines.append("戦場の下見　%s → %s" % [_world_change_name("bases", row[0]), variant])
	for town: Array in changes.towns:
		lines.append("再開発の下見　%s → %s（%s）" % [
			town[0], town[1].strip_edges(), StrategyCore.TOWN_APPEARANCES[town[2]]])
	for row: Array in changes.get("faction_changes", []):
		match row[0]:
			"union":
				lines.append("勢力併合の下見　%s → %s" % [
					_world_change_name("factions", row[2]), _world_change_name("factions", row[1])])
			"activate":
				lines.append("勢力登場の下見　%s（本拠地 %s）" % [
					_world_change_name("factions", row[1]), _world_change_name("bases", row[2])])
			"leader":
				lines.append("指揮交代の下見　%s → %s" % [
					_world_change_name("factions", row[1]), _world_change_name("persons", row[2])])
			"base", "person":
				var group := "bases" if row[0] == "base" else "persons"
				lines.append("移管の下見　%s → %s" % [
					_world_change_name(group, row[1]), _world_change_name("factions", row[3])])
	for row: Array in changes.get("fortress_changes", []):
		if row[0] == "reveal":
			lines.append("城の公開の下見　%s → %s" % [
				_world_change_name("bases", row[2]), _world_change_name("bases", row[1])])
		elif row[0] in ["show", "hide"]:
			lines.append("拠点の下見　%s → %s" % [
				_world_change_name("bases", row[1]), "公開" if row[0] == "show" else "非公開"])
		else:
			lines.append("部隊配置の下見　%s → %s" % [
				_world_change_name("persons", row[1]), _world_change_name("bases", row[3])])
	for row: Array in changes.get("relations", []):
		lines.append("関係変更の下見　%s・%s → %s" % [_world_change_name("factions", row[0]),
			_world_change_name("factions", row[1]), StrategyCore.RELATION_NAMES[row[2]]])
	var truces: Array = changes.get("timed_truces", [])
	for row: Array in truces:
		var duration := "解除" if row[2] == 0 else "%dか月" % int(row[2])
		lines.append("期限つき停戦の下見　%s %s %s（%s）" % [_world_change_name("factions", row[0]),
			"→" if row[3] else "↔", _world_change_name("factions", row[1]), duration])
	for row: Array in changes.get("economy", []):
		var faction_name := _world_change_name("factions", row[1])
		match row[0]:
			"set_money":
				lines.append("資金の下見　%s → %d 金" % [faction_name, int(row[2])])
			"add_money":
				lines.append("資金の下見　%s %+d 金" % [faction_name, int(row[2])])
			"hire":
				var modes := {"allow": "許可", "block": "禁止", "standard": "標準"}
				var unit_name := _preview_strategy.troop_name(row[2]) if _preview_strategy != null else String(row[2])
				lines.append("雇用の下見　%s・%s → %s" % [faction_name, unit_name, modes[row[3]]])
	var promoted_people := {}
	for row: Array in changes.get("person_forms", []):
		promoted_people[row[0]] = true
	var battle_skills: Dictionary = scenario.get("battle_skills", {})
	for id: String in promoted_people:
		var person: Dictionary = _preview_strategy.persons[id]
		var skill: String = person.get("battle_skill", "")
		var skill_name: String = battle_skills.get(skill, {}).get("name", skill) if not skill.is_empty() else "兵種の既定の技"
		lines.append("昇格の下見　%s → %s／%s" % [_world_change_name("persons", id), _preview_strategy.troop_name(person.leader), skill_name])
	for row: Array in changes.get("person_skill_changes", []):
		lines.append("技の下見　%s → %s「%s」" % [_world_change_name("persons", row[0]), "覚える" if row[2] else "忘れる",
			battle_skills.get(row[1], {}).get("name", row[1])])
	var changed_levels := {}
	for row: Array in changes.get("chapter_value_changes", []):
		var written := JSON.stringify(row[2]) if row[0] == "set" else "消去"
		lines.append("章の記録の下見　%s → %s" % [row[1], written])
	for row: Array in changes.get("person_level_changes", []):
		changed_levels[row[0]] = true
	for person_id: String in changed_levels:
		var person: Dictionary = _preview_strategy.persons[person_id]
		lines.append("レベルの下見　%s → Lv%d（配下の定員 %d人）" % [
			person.name, int(person.level), _preview_strategy.max_troops(person)])
	var changed_bonuses := {}
	for row: Array in changes.get("person_battle_bonuses", []):
		var stats: Dictionary = changed_bonuses.get_or_add(row[0], {})
		stats[row[1]] = true
	for person_id: String in changed_bonuses:
		var person: Dictionary = _preview_strategy.persons[person_id]
		var stats: Dictionary = person.get("battle_bonuses", {})
		for stat: String in changed_bonuses[person_id]:
			var amount := float(stats.get(stat, 0.0))
			var shown := ("+" if amount > 0 else "") + String.num(amount, 2) if amount != 0 else "補正なし"
			lines.append("能力補正の下見　%s・%s → %s" % [person.name, Equipment.BONUSES[stat][0], shown])
	var changed_person_values := {}
	for row: Array in changes.get("person_economy", []):
		var field: String = row[3] if row.size() == 4 else "money"
		var fields: Dictionary = changed_person_values.get_or_add(row[1], {})
		fields[field] = true
	for id: String in changed_person_values:
		var person: Dictionary = _preview_strategy.persons[id]
		for field: String in changed_person_values[id]:
			var label: String = StrategyCore.PERSON_ECONOMY_LABELS[field]
			var suffix := " 金" if field == "money" else ""
			lines.append("個人の%sの下見　%s → %d%s" % [label, person.name, int(person[field]), suffix])
	var income_sites := {}
	for row: Array in changes.get("base_economy", []):
		income_sites[row[1]] = true
	for site: String in income_sites:
		var base: Dictionary = _preview_strategy.bases[site]
		lines.append("拠点収入の下見　%s → %+d 金／月" % [base.name, int(base.income)])
	var fortified_sites := {}
	for row: Array in changes.get("fortifications", []):
		fortified_sites[row[0]] = true
	for site: String in fortified_sites:
		var base: Dictionary = _preview_strategy.bases[site]
		lines.append("城壁・門の耐久の下見　%s → %d%%" % [base.name, int(base.get("fortification_percent", 100))])
	var garrison_sites := {}
	for row: Array in changes.get("garrisons", []):
		garrison_sites[row[0]] = true
	for site: String in garrison_sites:
		var limit := _preview_strategy.garrison_capacity(site)
		var label := "無制限" if limit == 0 else "%d 部隊" % limit
		lines.append("駐留上限の下見　%s → %s" % [_preview_strategy.bases[site].name, label])
	for row: Array in changes.get("contracts", []):
		var duration := "解除" if row[2] == 0 else "%dか月" % int(row[2])
		lines.append("傭兵契約の下見　%s・%s（%s）" % [
			_world_change_name("persons", row[0]), _world_change_name("factions", row[1]), duration])
	if _preview_strategy == null:
		StrategyCore.apply_faction_relations(_preview_relations, changes.get("relations", []))
		StrategyCore.apply_timed_truces(_preview_timed_truces, truces, 0)
	_preview.world_change_preview = "\n".join(lines)
	if not before_map.is_empty():
		var after_map := _world_map_snapshot(_preview_strategy)
		var first: Dictionary = _preview.world_change_map.get("before", before_map)
		if first != after_map:
			_preview.world_change_map = {"before": first, "after": after_map}
		else:
			_preview.world_change_map.clear()
	return ""


# 下見には指定したIDに対応する作品内の名前を表示する。
func _world_change_name(group: String, id: String) -> String:
	for entry: Dictionary in scenario.get(group, []):
		if entry.id == id:
			return String(entry.get("name", id))
	return id


func _continue_preview(event: Dictionary) -> void:
	var exit := _preview.flow.chapter_exit(event)
	var next: String = exit.get("event", "")
	var facts: Dictionary = exit.get("facts", {})
	facts = facts.merged({"faction": _preview.flow.context.get("faction", "")})
	_close_preview()
	if next.is_empty():
		return
	for chapter: Dictionary in scenario.events:
		if chapter.id == next:
			_preview_chapter(chapter, facts)
			return
	_status.text = "次の章が見つかりません。"


func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(_preview) and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_preview()
		get_viewport().set_input_as_handled()


func _close_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
		_preview = null


# 地図で保存した内容を、開いている演出の基準にもする。
func mark_edit_saved() -> void:
	_shot.mark_edit_saved(false)
	if not _shot._origin.is_empty():
		edit_state.dirty_shots.erase([_shot._origin.event, _shot._origin.node])
	_update_edit_status()


# 場面をまたいでも、ほかの場面の未保存状態を保つ。
func _shot_changed() -> void:
	var key := [_shot._origin.event, _shot._origin.node]
	if _shot.is_edit_dirty():
		edit_state.dirty_shots[key] = true
	else:
		edit_state.dirty_shots.erase(key)
	_update_edit_status()
	edited.emit()


# 会話やイベント名など、演出の履歴に入らない変更を知らせる。
func _changed() -> void:
	edit_state.other_dirty = true
	_update_edit_status()
	edited.emit()


# 保存済みの内容に戻ったときは、保存を促す表示も消す。
func _update_edit_status() -> void:
	_status.text = "変更あり　地図に戻ってシナリオを保存" if edit_state.is_dirty() else "変更なし"


func _label(parent: Container, value: String, fs := 16) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", fs)
	parent.add_child(label)
	return label


func _button(parent: Container, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 34
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _text(label: String, value: String, callback: Callable) -> LineEdit:
	_label(_fields, label)
	var edit := LineEdit.new()
	edit.text = value
	edit.text_changed.connect(func(t: String):
		callback.call(t)
		_changed())
	_fields.add_child(edit)
	return edit


func _multiline(label: String, value: String, callback: Callable) -> TextEdit:
	_label(_fields, label)
	var edit := TextEdit.new()
	edit.custom_minimum_size.y = 108
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.text = value
	# 初期表示を取り消しの対象にせず、入力後の履歴だけを残す。
	edit.clear_undo_history()
	edit.text_changed.connect(func():
		callback.call(edit.text)
		_changed())
	_fields.add_child(edit)
	return edit


func _picker(label: String, values: Dictionary, current: Variant, callback: Callable) -> OptionButton:
	_label(_fields, label)
	var menu := OptionButton.new()
	var ids := values.keys()
	for id: Variant in ids:
		menu.add_item(values[id])
	menu.select(ids.find(current))
	menu.item_selected.connect(func(i: int):
		callback.call(ids[i])
		_changed())
	_fields.add_child(menu)
	return menu


# 最初の場面からたどれる場面の ID。たどれない場面は一覧で知らせる（#854）。
static func links_of(node: Dictionary) -> Array:
	match String(node.get("kind", "")):
		"shot", "dialogue", "lua_effect":
			return [node.get("next", "")]
		"choice":
			return (node.get("options", []) as Array).map(func(option): return option.get("next", "") if option is Dictionary else "")
		"branch":
			return [node.get("yes", ""), node.get("no", "")]
		"battle":
			return [node.get("win", ""), node.get("lose", ""), node.get("retreat", ""), node.get("timeout", "")]
	return []


static func reachable_ids(event: Dictionary) -> Dictionary:
	var by_id := {}
	for node in event.get("nodes", []):
		if node is Dictionary:
			by_id[String(node.get("id", ""))] = node
	var seen := {}
	var queue: Array = [String(event.get("start", ""))]
	while not queue.is_empty():
		var id: String = queue.pop_back()
		if seen.has(id) or not by_id.has(id):
			continue
		seen[id] = true
		for link in links_of(by_id[id]):
			if link is String and not link.is_empty():
				queue.append(link)
	return seen
