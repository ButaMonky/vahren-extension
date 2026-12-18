# #1174: 参照先を既存のイベント一覧で往復した場合に限り親の時刻を保つ。
extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const ART := "res://assets/illustrations/river_gate_twilight.png"
const PARENT_TIME := 2.25

var _passed := 0
var _failed := 0
var _edited := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		quit(3)
		return
	root.size = Vector2i(1920, 1080)
	var source := ProjectSettings.globalize_path("user://check-author-reference-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	var writer := Authoring.new()
	writer.data = _fixture()
	var reader := Authoring.new()
	if not _check(writer.save(source) == OK and reader.open(source) == OK,
			"厳格保存された隔離作品を読み直す " + writer.problem + reader.problem):
		_remove_source(source)
		_finish()
		return
	var saved_sha := FileAccess.get_sha256(source)
	var original := reader.data.duplicate(true)
	await _positive(await _open_editor(original))
	await _negative(await _open_editor(original), "south", false, "同名の別イベントと同じ場面ID")
	await _negative(await _open_editor(original), "unrelated", false, "無関係のイベント")
	await _negative(await _open_editor(original), "north", true, "子の別場面へ移ってから子の冒頭へ戻る")
	await _negative(await _open_editor(original), "north", false, "同じ子IDでも場面辞書を差し替えた場合", "link", true)
	var locked := original.duplicate(true)
	locked.events[0].nodes[0].shot.tracks[1].locked = true
	await _negative(await _open_editor(locked), "north", false, "施錠時の通常入力", "back")
	var missing := original.duplicate(true)
	missing.events[0].nodes[0].shot.tracks[1].shot_ref.node = "missing"
	await _negative(await _open_editor(missing), "north", false, "元の参照先が見つからない")
	var reopened := Authoring.new()
	_check(not saved_sha.is_empty() and FileAccess.get_sha256(source) == saved_sha
		and reopened.open(source) == OK and reopened.data == original, "元の保存データのSHAと厳格再読込は不変")
	_remove_source(source)
	_finish()


func _fixture() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.intro_events = {}
	var parent := {"duration": 4.0, "layer_order":"free", "tracks": [
		{"id":"back", "kind":"background", "source":ART, "start":0.0, "end":4.0, "layer":1},
		{"id":"link", "kind":"composition", "start":0.0, "end":4.0, "layer":2,
			"shot_ref":{"event":"north", "node":"shared"}}]}
	data.events = [
		_event("parent", "親", "main", parent),
		_event("north", "同じ門", "shared", _caption("北"), [{"id":"other", "title":"別の子", "kind":"shot", "next":"end", "shot":_caption("別")}]),
		_event("south", "同じ門", "shared", _caption("南")),
		_event("unrelated", "関係のない場面", "shared", _caption("別のイベント")),
	]
	return data


func _event(id: String, title: String, entry: String, shot: Dictionary, other: Array = []) -> Dictionary:
	return {"id":id, "name":title, "start":entry, "nodes":[
		{"id":entry, "title":"場面", "kind":"shot", "shot":shot, "next":"end"},
	] + other + [{"id":"end", "kind":"end", "text":"完"}]}


func _caption(body: String) -> Dictionary:
	return {"duration":4.0, "layer_order":"free", "tracks":[
		{"id":"caption", "kind":"text", "start":0.0, "end":4.0, "layer":1, "properties":{"text":body}}]}


func _open_editor(data: Dictionary) -> Editor:
	var editor := Editor.new()
	editor.scenario = data.duplicate(true)
	root.add_child(editor)
	editor.edited.connect(func(): _edited += 1)
	await process_frame
	await process_frame
	return editor


func _positive(editor: Editor) -> void:
	_check(_at(editor, "parent", "main") and is_zero_approx(editor._shot.time), "初回の親は0秒")
	if not _check(_add_text(editor) and editor._shot.can_undo_edit() and editor.edit_state.is_dirty(),
			"既存の帯追加を通し、親の未保存と履歴を用意") or not _park(editor, "link"):
		await _retire(editor)
		return
	await _cancel_picker(editor)
	var parent: Dictionary = editor._node().shot
	var parent_draft := parent.duplicate(true)
	var parent_ref: Dictionary = editor._shot.Composition.track_at_path(parent, ["link"]).shot_ref.duplicate(true)
	var before := _edited
	if not _check(_pick_event(editor, "north", "shared"), "通常一覧から同名の北をIDで開く"):
		await _retire(editor)
		return
	_check(is_zero_approx(editor._shot.time) and not editor._shot.can_undo_edit()
		and not editor._shot.can_redo_edit() and _edited == before, "初回の子は0秒、親の履歴や編集通知を引き継がない")
	var child: Dictionary = editor._node().shot
	var child_before := child.duplicate(true)
	_check(_add_text(editor) and child != child_before and editor._shot.can_undo_edit(),
		"子を既存の通常操作で編集し別の履歴を持つ")
	var child_draft := child.duplicate(true)
	before = _edited
	if _check(_pick_event(editor, "parent", "main") and is_same(editor._node().shot, parent), "既存一覧で同じ親実体に戻る"):
		await process_frame
		await process_frame
		print("AUTHOR_REF_RETURN_OBSERVED_TIME actual=%.2f expected=%.2f" % [editor._shot.time, PARENT_TIME])
		_check(is_equal_approx(editor._shot.time, PARENT_TIME), "AUTHOR_REF_RETURN_KEEPS_PARENT_TIME")
		_check(not editor._shot._playing and editor._shot._current().get("id") == "back"
			and not editor._shot.can_undo_edit() and not editor._shot.can_redo_edit(),
			"時刻以外の既存選択・停止と場面間の履歴境界を維持")
		_check(parent == parent_draft and child == child_draft
			and editor._shot.Composition.track_at_path(parent, ["link"]).get("shot_ref") == parent_ref
			and editor.edit_state.dirty_shots.has(["parent", "main"])
			and editor.edit_state.dirty_shots.has(["north", "shared"]) and _edited == before,
			"親子の未保存値・参照・未保存表示を保ち、戻るだけでは編集通知を書かない")
	await _retire(editor)


func _negative(editor: Editor, target: String, detour: bool, label: String,
		track_id := "link", replace_child_shot := false) -> void:
	if _park(editor, track_id) and _check(_pick_event(editor, target, "shared"), label + " の普通の一覧入口"):
		if detour:
			_check(_pick_node(editor, 1, "other") and _pick_node(editor, 0, "shared"), "既存場面一覧で途中の別場面を往復")
		if replace_child_shot:
			# 試験の故障注入：同じ場面・同値でも、履歴通知なしの新しい実体は元の子ではない。
			var child_node := editor._node()
			var previous: Dictionary = editor._shot.shot
			child_node.shot = previous.duplicate(true)
			_check(is_same(editor._node(), child_node) and child_node.id == "shared"
				and child_node.shot == previous and not is_same(child_node.shot, previous)
				and is_same(editor._shot.shot, previous), "同じ場面ID・同値の別実体を割り込みで用意")
		if _check(_pick_event(editor, "parent", "main"), label + " から元の親"):
			await process_frame
			_check(is_zero_approx(editor._shot.time) and not editor._shot._playing, label + " では従来の0秒")
	await _retire(editor)


func _park(editor: Editor, track_id: String) -> bool:
	var board := editor._shot
	var line: Control = board._timeline
	var index: int = board.KeyTools.track_index(board.shot, track_id)
	if not _check(line.is_visible_in_tree() and index >= 0 and line._band_slots.size() > index, "通常タイムラインの対象行 " + track_id):
		return false
	var slot: int = line._band_slots[index]
	var x: float = line.pixel(PARENT_TIME)
	_click(line, Vector2(x, 12))
	_click(line, Vector2(x, float(line.HEADER) + (slot + 0.5) * line.row_height))
	return _check(is_equal_approx(board.time, PARENT_TIME) and board._current().get("id") == track_id,
		"実タイムラインで2.25秒と対象帯に到達 " + track_id)


func _click(line: Control, at: Vector2) -> void:
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = at
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		mouse.pressed = down
		line._gui_input(mouse)


func _cancel_picker(editor: Editor) -> void:
	var board := editor._shot
	var button := board.find_child("StoryCompositionChange", true, false) as Button
	if button == null or not button.is_visible_in_tree():
		for section: Button in board.find_children("*", "Button", true, false):
			if section.is_visible_in_tree() and section.text.ends_with("素材と時間"):
				section.pressed.emit()
				break
		button = board.find_child("StoryCompositionChange", true, false) as Button
	if not _check(button != null and button.is_visible_in_tree() and not button.disabled, "既存の参照先を選び直す入口"):
		return
	button.pressed.emit()
	await process_frame
	var picker := board.find_child("StoryCompositionChoice", true, false) as OptionButton
	if not _check(picker != null and picker.get_selected_metadata() == {"event":"north", "node":"shared"},
			"同名でも既定の北が選ばれている"):
		return
	var window: Window = picker.get_window()
	var dialog := window as ConfirmationDialog
	if not _check(dialog != null and dialog.visible, "選び直しの既存確認窓"):
		return
	for i in picker.item_count:
		if picker.get_item_metadata(i) == {"event":"south", "node":"shared"}:
			picker.select(i)
			picker.item_selected.emit(i)
			break
	var edits_before := _edited
	var history: Dictionary = board.get_edit_history()
	_check(picker.get_selected_metadata() == {"event":"south", "node":"shared"}, "同名の南を通常の候補で仮選択")
	dialog.get_cancel_button().pressed.emit()
	await process_frame
	await process_frame
	_check(not is_instance_valid(dialog) and is_equal_approx(board.time, PARENT_TIME)
		and board._current().get("id") == "link" and board._current().shot_ref == {"event":"north", "node":"shared"}
		and board.get_edit_history() == history and _edited == edits_before,
		"既存の取り消しは時刻・元の帯と参照・履歴を変更しない")


func _add_text(editor: Editor) -> bool:
	var board := editor._shot
	var kinds := board.find_child("StoryTrackKind", true, false) as OptionButton
	var add := board.find_child("StoryTrackAdd", true, false) as Button
	if kinds == null or add == null or add.disabled:
		return false
	var before: int = board.shot.tracks.size()
	for i in kinds.item_count:
		if kinds.get_item_metadata(i) == "text" and not kinds.is_item_disabled(i):
			kinds.select(i)
			kinds.item_selected.emit(i)
			add.pressed.emit()
			return board.shot.tracks.size() == before + 1
	return false


func _pick_event(editor: Editor, id: String, node_id: String) -> bool:
	var picker: OptionButton = editor._events
	if not picker.is_visible_in_tree() or picker.disabled:
		return false
	for i in editor.scenario.events.size():
		if editor.scenario.events[i].id == id:
			picker.select(i)
			picker.item_selected.emit(i)
			return picker.selected == i and _at(editor, id, node_id)
	return false


func _pick_node(editor: Editor, index: int, id: String) -> bool:
	var nodes: ItemList = editor._nodes
	if not nodes.is_visible_in_tree() or index < 0 or index >= nodes.item_count:
		return false
	nodes.select(index)
	nodes.item_selected.emit(index)
	return editor._node().get("id") == id and is_same(editor._shot.shot, editor._node().get("shot"))


func _at(editor: Editor, event_id: String, node_id: String) -> bool:
	return editor._event().get("id") == event_id and editor._node().get("id") == node_id \
		and is_same(editor._shot.shot, editor._node().get("shot"))


func _retire(editor: Editor) -> void:
	editor._shot.end_edit_session()
	editor.queue_free()
	await process_frame
	await process_frame


func _remove_source(path: String) -> void:
	if FileAccess.file_exists(path):
		_check(DirAccess.remove_absolute(path) == OK, "試験自身の元ファイルだけを片付ける")


func _check(value: bool, label: String) -> bool:
	if value:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return value


func _finish() -> void:
	print("外部参照へ直接往復した親の下見時刻　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
