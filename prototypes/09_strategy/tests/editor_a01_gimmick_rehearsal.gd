# 三つの台本をマップギミック画面で作り、時間軸と保存を確かめる。
extends SceneTree

const FIXTURE := "res://data/maps/a01_gimmick_rehearsal.json"
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const NAMES := ["木柵裏の盛り土", "渡り場の踏み段", "東端の岩棚"]
const CELLS := [Vector2i(6, 5), Vector2i(12, 8), Vector2i(18, 11)]
const HEIGHTS := [12, 16, 20]
const TERRAIN := ["grass", "dirt", "rock"]
const BASE := [4, 4, 4]

var _editor
var _viewport_input := "--viewport-input" in OS.get_cmdline_user_args()
var _record_button_input := "--record-button-input" in OS.get_cmdline_user_args()
var _record_history_input := "--record-history-input" in OS.get_cmdline_user_args()
var _record_layers_input := "--record-layers-input" in OS.get_cmdline_user_args()
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var path := OS.get_temp_dir().path_join("vahren-a01-%d.work.json" % OS.get_process_id())
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	_editor = load("res://scenes/editor.tscn").instantiate()
	_editor.files.recent_path = OS.get_temp_dir().path_join("vahren-a01-recent-%d.json" % OS.get_process_id())
	root.add_child(_editor)
	await _settle()
	_editor._open_path(FIXTURE)
	_editor.set_mode("gimmick")
	await _settle()
	print("A01_DISPLAY ", DisplayServer.get_name(), " viewport=", root.get_visible_rect().size, " viewport_input=", _viewport_input)
	var tool = _editor.tools[_editor._tool_numbers.tool_gimmick]
	if _check(_names() == NAMES, "見本から埋め込んだ3イベントを表示"):
		await _ensemble(tool)

	fixture.erase("gimmicks")
	fixture.erase("gimmick_scripts")
	_editor._open_dict(fixture)
	_editor.set_mode("gimmick")
	await _settle()
	if _check(_names().is_empty(), "同じ地形を空のイベント一覧で開く"):
		for i in NAMES.size():
			if not await _create_event(tool, i):
				break
	if _check(_names() == NAMES and _tracks_match(), "作者の操作で3つの台本を独立して設定"):
		if _record_button_input:
			await _select_event(0)
			for screen in [Vector2i(1366, 768), Vector2i(960, 600)]:
				await _toolbar_case(tool, screen)
			root.size = Vector2i(1920, 1080)
			await _settle()
		if _record_history_input:
			await _select_event(0)
			for screen in [Vector2i(1366, 768), Vector2i(960, 600)]:
				await _terrain_history_case(tool, screen)
				await _terrain_history_clear_case(tool, screen)
			_temporary_history_budget()
			_temporary_history_full_clear()
			_terrain_record_reservation()
			root.size = Vector2i(1920, 1080)
			await _settle()
		if _record_layers_input:
			await _select_event(0)
			for screen in [Vector2i(1366, 768), Vector2i(960, 600)]:
				await _terrain_layer_record_case(tool, screen)
			_terrain_record_pending_state()
			root.size = Vector2i(1920, 1080)
			await _settle()
		await _individual(tool)
		await _ensemble(tool, true)
		_check(_heights() == HEIGHTS, "地形が変化した下見のまま")
		if _check(_editor._save(path), "作業ファイルを保存"):
			_editor.close_tab(_editor.doc_i, true)
			_editor._open_path(path)
			_editor.set_mode("gimmick")
			await _settle()
			_check(_names() == NAMES and _tracks_match() and _heights() == BASE, "保存を開くと元の地形と3イベントを維持")
			await _ensemble(tool)
	_editor.queue_free()
	await _settle()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(_editor_recent_path())
	print("三つのイベントの下見：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _editor_recent_path() -> String:
	return OS.get_temp_dir().path_join("vahren-a01-recent-%d.json" % OS.get_process_id())


# 画面にある新規・名前・開始秒・トラック追加・記録開始と決定のハンドラを使う。
func _create_event(tool, index: int) -> bool:
	var add := _editor.find_child("GimmickEventNew", true, false) as Button
	if not _check(add != null and not add.disabled, "新規イベントを追加できる"):
		return false
	add.pressed.emit()
	var name_field := _editor.find_child("GimmickEventName", true, false) as LineEdit
	name_field.text = NAMES[index]
	name_field.text_submitted.emit(name_field.text)
	var list := _editor.find_child("GimmickEventList", true, false) as ItemList
	var starts: Array[Node] = list.get_parent().find_children("*", "SpinBox", true, false)
	if not _check(starts.size() == 1, "選択中の台本に開始秒の欄がある"):
		return false
	(starts[0] as SpinBox).value = index * 3.0
	var type_index := Schema.TYPES.find(Schema.info("terrain"))
	tool._add_track.get_popup().id_pressed.emit(type_index)
	var record := _button(tool._props, "変化後の形を描く")
	if not _check(record != null, "地形の変化を記録するボタンがある"):
		return false
	record.pressed.emit()
	_editor.begin_edit()
	_editor.set_cell(CELLS[index], TERRAIN[index], HEIGHTS[index], -1)
	_editor.end_edit()
	var apply := _button(_editor._record_bar, "決定")
	apply.pressed.emit()
	await _settle()
	return _check(_heights() == BASE and tool.doc().name == NAMES[index] and tool.tracks()[0].cells.size() == 1,
		"%d件目の1マスの差だけが保存対象で、元の地形は戻る" % (index + 1))


func _individual(tool) -> void:
	for index in [0, 1, 2, 0]:
		if not await _select_event(index):
			return
		_check(is_zero_approx(tool.time) and _heights() == BASE, "別の台本を選ぶと個別の下見は0秒に戻る")
		var expected := BASE.duplicate()
		expected[index] = HEIGHTS[index]
		_check(await _drag(tool, 2.4) == expected, "個別の再生位置をドラッグ中に選んだ地形だけ変わる")
		_check(await _drag(tool, 0.1) == BASE, "同じ台本を逆方向にドラッグ中に地形が戻る")


func _ensemble(tool, keep_preview := false) -> void:
	var toggle := _editor.find_child("GimmickEnsemblePreview", true, false) as CheckButton
	if not _check(toggle != null and not toggle.disabled, "戦闘全体の下見を選べる"):
		return
	if tool.ensemble_preview:
		await _toggle(toggle)
	await _toggle(toggle)
	if not _check(tool.ensemble_preview, "戦闘全体の下見に切り替わる"):
		return
	_check(await _drag(tool, 2.4) == [12, 4, 4], "戦闘2.4秒では最初の台本だけ")
	_check(await _drag(tool, 5.4) == [12, 16, 4], "戦闘5.4秒では二つ目まで")
	_check(await _drag(tool, 8.6) == HEIGHTS, "戦闘8.6秒では三つの地形が変化")
	_check(_terrains() == TERRAIN, "高さと同じ時刻に地面の種類を変更")
	if await _select_event(1):
		_check(absf(tool.time - 8.6) < 0.02 and _heights() == HEIGHTS,
			"全体の下見で台本を選び直しても時刻と地形を保つ")
	_check(await _drag(tool, 0.1) == BASE and _terrains() == ["grass", "grass", "grass"],
		"後ろから巻き戻すと高さと地面の種類を同時に復元")
	if keep_preview:
		_check(await _drag(tool, 8.6) == HEIGHTS, "三つの変化が揃う時刻へもう一度進む")
		return
	await _toggle(toggle)
	_check(not tool.ensemble_preview and _heights() == BASE, "下見を終えると元の地形のまま")


func _select_event(index: int) -> bool:
	var list := _editor.find_child("GimmickEventList", true, false) as ItemList
	if not _check(list != null and list.item_count == NAMES.size(), "イベント一覧に3項目がある"):
		return false
	if _viewport_input:
		var at := list.get_global_transform_with_canvas() * list.get_item_rect(index).get_center()
		await _click(at)
	else:
		list.item_selected.emit(index)
		await _settle()
	return _check(list.is_selected(index), "一覧から台本「%s」を選ぶ" % NAMES[index])


# 同じビューポートに押下とドラッグを送り、離すより前に現在の地図を読む。
func _drag(tool, seconds: float) -> Array:
	var timeline: Control = tool._timeline
	timeline.fit_event()
	var origin := timeline.get_global_rect().position if _viewport_input else Vector2.ZERO
	origin.y += 10
	var before: Vector2 = origin + Vector2(timeline.t_to_x(maxf(0.08, tool.time)), 0)
	var after: Vector2 = origin + Vector2(timeline.t_to_x(seconds), 0)
	_send(_mouse(before, true), timeline)
	var drag := InputEventMouseMotion.new()
	drag.position = after
	drag.global_position = after
	drag.relative = after - before
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send(drag, timeline)
	var while_held := _heights()
	_check(absf(tool.time - seconds) < 0.02, "ドラッグ中に再生位置%.2f秒へ動く" % seconds)
	_send(_mouse(after, false), timeline)
	await _settle()
	return while_held


func _toggle(button: CheckButton) -> void:
	if _viewport_input:
		await _click(button.get_global_rect().get_center())
	else:
		button.button_pressed = not button.button_pressed
		await _settle()


func _click(at: Vector2) -> void:
	if DisplayServer.get_name() != "headless":
		root.warp_mouse(at)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	await process_frame
	root.push_input(_mouse(at, true), true)
	root.push_input(_mouse(at, false), true)
	await _settle()


func _send(event: InputEvent, timeline: Control) -> void:
	if _viewport_input:
		root.push_input(event, true)
	else:
		timeline._gui_input(event)


func _mouse(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	return event


func _settle() -> void:
	for frame in 3:
		await process_frame


func _button(parent: Node, caption: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption:
			return button
	return null


func _names() -> Array:
	return _editor.gimmick_docs.map(func(entry): return entry.data.name)


func _heights() -> Array:
	return CELLS.map(func(cell): return _editor.map.h_at(cell))


func _terrains() -> Array:
	return CELLS.map(func(cell): return _editor.map.terrain[_editor.map.idx(cell)])


func _tracks_match() -> bool:
	for i in NAMES.size():
		var doc: Dictionary = _editor.gimmick_docs[i].data
		if float(doc.start.t) != i * 3.0 or doc.tracks.size() != 1 or doc.tracks[0].type != "terrain":
			return false
		var cells: Array = doc.tracks[0].cells
		if cells.size() != 1 or Vector2i(int(cells[0][0]), int(cells[0][1])) != CELLS[i] \
			or int(cells[0][2]) != HEIGHTS[i] - BASE[i] or cells[0][3] != ("" if i == 0 else TERRAIN[i]):
			return false
	return true


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
		print("OK ", label)
	else:
		_failed += 1
		print("NG ", label)
	return condition

func _toolbar_case(tool, screen: Vector2i) -> void:
	root.size = screen
	tool.select(0)
	await _settle()
	var rec := _button(tool._props, "変化後の形を描く")
	rec.pressed.emit()
	await _settle()
	var cancel := _button(_editor._record_bar, "やめる")
	var confirm := _button(_editor._record_bar, "決定")
	_check(_editor.minimap.visible and cancel.is_visible_in_tree() and confirm.is_visible_in_tree(), "terrain toolbar and existing minimap are enabled")
	var current: Dictionary = tool.tracks()[0]
	var prior: Array = current.cells.duplicate(true)
	_editor.begin_edit()
	_editor.set_cell(CELLS[1], TERRAIN[1], HEIGHTS[1], -1)
	_editor.end_edit()
	await _click(cancel.get_global_rect().get_center())
	var canceled: bool = not _editor._record_bar.visible
	_check(canceled and _heights() == BASE and tool.tracks()[0].cells == prior, "%s cancel click restores the map and leaves the script unchanged" % screen)
	if not canceled:
		# Baseline failure: leave recording safely and still test the independent confirm click.
		cancel.pressed.emit()
	tool.select(0)
	rec = _button(tool._props, "変化後の形を描く")
	rec.pressed.emit()
	await _settle()
	_editor.begin_edit()
	_editor.set_cell(CELLS[1], TERRAIN[1], HEIGHTS[1], -1)
	_editor.end_edit()
	confirm = _button(_editor._record_bar, "決定")
	await _click(confirm.get_global_rect().get_center())
	var confirmed: bool = not _editor._record_bar.visible
	_check(confirmed and _heights() == BASE and tool.tracks()[0].cells.size() == 1
		and Vector2i(int(tool.tracks()[0].cells[0][0]), int(tool.tracks()[0].cells[0][1])) == CELLS[1],
		"%s confirm click moves only the recorded cell change into the script" % screen)
	if not confirmed:
		confirm.pressed.emit()
	# Isolate the two widths while leaving the editor on the same map and track.
	_editor.undo()
	await _settle()
	_check(_heights() == BASE and tool.tracks()[0].cells == prior and _editor.minimap.visible,
		"%s authoring Undo and the minimap remain available after recording" % screen)
	_check(root.size == screen, "%s physical test window is at the requested size" % screen)
	var camera_before: Vector2 = _editor.camera.position
	var minimap_rect: Rect2 = _editor.minimap.get_global_rect()
	await _click(minimap_rect.position + minimap_rect.size * Vector2(0.25, 0.65))
	_check(not _editor.camera.position.is_equal_approx(camera_before),
		"%s ordinary minimap click still moves the camera after recording" % screen)
	_editor.camera.position = camera_before

func _terrain_history_case(tool, screen: Vector2i) -> void:
	root.size = screen
	await _settle()
	var original: Array = tool.tracks()[0].cells.duplicate(true) if tool.selected >= 0 else []
	if original.is_empty():
		tool.select(0)
		original = tool.tracks()[0].cells.duplicate(true)
	for route: String in ["control", "empty-cancel", "paint-cancel", "paint-confirm"]:
		_editor.set_mode("height")
		_editor.begin_edit()
		_editor.set_cell(CELLS[2], TERRAIN[2], HEIGHTS[2], -1)
		_editor.end_edit()
		var past: int = _editor.history.undo_count() - 1
		await _history_key(KEY_Z)
		var redo: Button = _editor.redo_button
		if not _check(not redo.disabled and _heights() == BASE, "%s %s Ctrl+Z created a redo" % [screen, route]):
			return
		var retained: int = _editor.history.memory_bytes()
		if route != "control":
			_editor.set_mode("gimmick")
			tool.select(0)
			var reserved: int = _editor.history.estimate(_editor.layer_stack.layers)
			_button(tool._props, "変化後の形を描く").pressed.emit()
			await _settle()
			_check(_editor.history.undo_count() == 0 and _editor.history.redo_count() == 0
				and _editor.history.memory_bytes() == retained + reserved, "%s %s isolates and accounts for original and working history" % [screen, route])
			if route == "empty-cancel":
				await _history_key(KEY_Z)
				await _history_key(KEY_Y)
				_check(_heights() == BASE and _editor._record_bar.visible,
					"%s empty recording cannot replay the older terrain edit" % screen)
			if route.begins_with("paint"):
				_editor.begin_edit()
				_editor.set_cell(CELLS[1], TERRAIN[1], HEIGHTS[1], -1)
				_editor.end_edit()
				if route == "paint-cancel":
					await _history_key(KEY_Z)
					_check(_heights() == BASE, "%s recording undo affects only temporary paint" % screen)
					await _history_key(KEY_Y)
					_check(_heights() == [4, 16, 4], "%s recording redo replays only temporary paint" % screen)
			var caption := "決定" if route == "paint-confirm" else "やめる"
			await _click(_button(_editor._record_bar, caption).get_global_rect().get_center())
			_check(not _editor._record_bar.visible and _heights() == BASE,
				"%s %s click restores the base map" % [screen, route])
		if route == "paint-confirm":
			_check(redo.disabled and _editor.history.undo_count() == past + 1,
				"%s confirmed paint supersedes old redo with one edit" % screen)
			await _history_key(KEY_Z)
		else:
			_check(not redo.disabled and _editor.history.undo_count() == past
				and _editor.history.memory_bytes() == retained, "%s %s retains previous redo and undo order" % [screen, route])
			if not redo.disabled:
				await _history_key(KEY_Y)
				_check(_heights() == [4, 4, 20], "%s %s redo returns the earlier terrain only" % [screen, route])
				await _history_key(KEY_Z)
		_check(tool.tracks()[0].cells == original, "%s %s keeps original script after cancel or undo" % [screen, route])


func _history_key(code: Key) -> void:
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
	await _settle()


func _temporary_history_budget() -> void:
	var bounded := preload("res://scripts/editor/history.gd").new()
	var action := func() -> void: pass
	bounded.push("first", action, action)
	bounded.push("second", action, action)
	bounded.undo()
	var prior := bounded.memory_bytes()
	bounded.byte_limit = prior
	bounded.begin_temporary()
	bounded.push("temporary", action, action)
	_check(bounded.memory_bytes() == prior and bounded.undo_count() == 0,
		"temporary history honours the existing budget without evicting saved edits")
	bounded.end_temporary()
	_check(bounded.undo_count() == 1 and bounded.redo_count() == 1
		and bounded.undo_label() == "first" and bounded.redo_label() == "second"
		and bounded.memory_bytes() == prior, "held history survives budget pressure and preserves order")
func _terrain_history_clear_case(tool, screen: Vector2i) -> void:
	tool.select(0)
	var prior: Array = tool.tracks()[0].cells.duplicate(true)
	var reserved: int = _editor.history.estimate(_editor.layer_stack.layers)
	_button(tool._props, "変化後の形を描く").pressed.emit()
	await _settle()
	var history_panel: Control = _editor._height_ui.history_panel
	var tabs := history_panel.get_parent() as TabContainer
	var previous_tab := tabs.current_tab
	tabs.current_tab = tabs.get_tab_idx_from_control(history_panel)
	await _settle()
	var clear := _button(history_panel, "履歴を消す")
	_check(clear != null and clear.is_visible_in_tree(), "%s recording exposes normal history clear button" % screen)
	await _click(clear.get_global_rect().get_center())
	_check(_editor._record_bar.visible and _editor.history.memory_bytes() == reserved,
		"%s clear releases all history but keeps the active working layer reservation" % screen)
	await _click(_button(_editor._record_bar, "やめる").get_global_rect().get_center())
	_check(_editor.history.undo_count() == 0 and _editor.history.redo_count() == 0
		and _editor.history.memory_bytes() == 0 and tool.tracks()[0].cells == prior and _heights() == BASE,
		"%s cancel does not resurrect cleared history or change the map" % screen)
	tabs.current_tab = previous_tab
	tool.select(0)
	_button(tool._props, "変化後の形を描く").pressed.emit()
	await _settle()
	_check(_editor._record_bar.visible, "%s new recording can start after clear and cancel" % screen)
	await _click(_button(_editor._record_bar, "やめる").get_global_rect().get_center())


func _temporary_history_full_clear() -> void:
	var history := preload("res://scripts/editor/history.gd").new()
	var effect := func() -> void: pass
	history.push("old Undo", effect, effect)
	history.push("old Redo", effect, effect)
	history.undo()
	history.begin_temporary()
	history.push("temporary", effect, effect)
	history.clear()
	_check(history.memory_bytes() == 0 and history.undo_count() == 0 and history.redo_count() == 0,
		"full clear releases held and temporary entries")
	history.end_temporary()
	_check(history.undo_count() == 0 and history.redo_count() == 0,
		"ending after clear does not revive discarded history")
	_check(history.begin_temporary(), "a new temporary history may start after clear")
	history.push("new", effect, effect)
	_check(history.undo_count() == 1 and history.redo_count() == 0, "normal temporary logging after clear")
	history.end_temporary()
func _terrain_layer_record_case(tool, screen: Vector2i) -> void:
	root.size = screen
	await _settle()
	_editor.set_mode("height")
	_editor.layer_stack.add(_editor)
	_editor.layer_stack.add(_editor)
	var stack = _editor.layer_stack
	var bottom: Dictionary = stack.layers[0]
	var sibling: Dictionary = stack.layers[1]
	var editable: Dictionary = stack.layers[2]
	var cell: int = stack.local_index(editable, CELLS[1])
	var initial: Array = [editable.heights[cell], editable.terrain[cell], editable.influence[cell]]
	var prior: Array = tool.tracks()[0].cells.duplicate(true)
	_editor.begin_edit()
	_editor.set_cell(CELLS[2], TERRAIN[2], HEIGHTS[2], -1)
	_editor.end_edit()
	_editor.set_mode("gimmick")
	tool.select(0)
	var history = _editor.history
	var prior_history: Array = [history.undo_count(), history.redo_count(), history.memory_bytes()]
	var limit: int = history.byte_limit
	history.byte_limit = history.memory_bytes() + history.estimate(stack.layers) - 1
	_button(tool._props, "変化後の形を描く").pressed.emit()
	_check(not _editor._record_bar.visible and _heights() == [4, 4, 20] and is_same(editable, stack.layers[2])
		and tool.tracks()[0].cells == prior and [history.undo_count(), history.redo_count(), history.memory_bytes()] == prior_history,
		"%s budget refusal leaves visible map, layer references and history unchanged" % screen)
	history.byte_limit = limit
	for caption in ["やめる", "決定"]:
		tool.select(0)
		_button(tool._props, "変化後の形を描く").pressed.emit()
		await _settle()
		_check(not is_same(editable, stack.layers[2]) and (initial == [editable.heights[cell], editable.terrain[cell], editable.influence[cell]]),
			"%s %s recording isolates original layers before and during paint" % [screen, caption])
		_editor.begin_edit()
		_editor.set_cell(CELLS[1], TERRAIN[1], HEIGHTS[1], -1)
		_editor.end_edit()
		_check(_heights() == [4, 16, 20] and initial == [editable.heights[cell], editable.terrain[cell], editable.influence[cell]],
			"%s %s temporary result visible without changing earlier layer data" % [screen, caption])
		await _click(_button(_editor._record_bar, caption).get_global_rect().get_center())
		_check(_heights() == [4, 4, 20] and is_same(bottom, stack.layers[0]) and is_same(sibling, stack.layers[1])
			and is_same(editable, stack.layers[2]) and stack.selected == 2,
			"%s %s restores same layer identities and prior visible terrain" % [screen, caption])
		_editor.set_mode("height")
		_editor._height_ui.panels.set_state("right", "normal", false)
		var panel = _editor._height_ui.layer_panel
		var tabs := panel.get_parent() as TabContainer
		tabs.current_tab = tabs.get_tab_idx_from_control(panel)
		await _settle()
		await _record_layer_eye(panel, 2)
		_check(not editable.visible and _heights() == BASE, "%s %s layer eye off shows the lower layers" % [screen, caption])
		await _record_layer_eye(panel, 2)
		_check(editable.visible and _heights() == [4, 4, 20] and _terrains()[1] == "grass",
			"%s %s layer eye on cannot revive recorded terrain" % [screen, caption])
		_editor.undo()
		_editor.undo()
		if caption == "決定":
			_check(tool.tracks()[0].cells.size() == 1 and tool.tracks()[0].cells[0].slice(0, 4) == [12, 8, 12, "dirt"],
				"%s decision puts the delta in the script only" % screen)
			_editor.undo()
		_check(tool.tracks()[0].cells == prior, "%s %s prior track after cancellation or Undo" % [screen, caption])
		_editor.set_mode("gimmick")
	_editor.undo()
	_check(_heights() == BASE and _terrains()[2] == "grass", "%s previous map Undo still targets its original layer" % screen)
	_editor.redo()
	_check(_heights() == [4, 4, 20] and _terrains()[2] == "rock", "%s previous map Redo still targets its original layer" % screen)
	_editor.undo()
	stack.remove(_editor, 2)
	stack.remove(_editor, 1)


func _record_layer_eye(panel, row: int) -> void:
	var rect: Rect2 = panel.tree.get_item_area_rect(panel._rows[row], 0)
	await _click(panel.tree.global_position + rect.get_center())
func _terrain_record_reservation() -> void:
	var history := preload("res://scripts/editor/history.gd").new()
	var effect := func() -> void: pass
	history.push("past", effect, effect)
	history.push("future", effect, effect)
	history.undo()
	var before := history.memory_bytes()
	history.byte_limit = before + 512
	_check(history.reserve_temporary_bytes(512) and history.begin_temporary(),
		"exact working-layer budget admits temporary recording")
	history.push("temporary", effect, effect)
	_check(history.memory_bytes() == history.byte_limit and history.undo_count() == 0,
		"temporary edit at the limit cannot evict the reserved layer copy or prior history")
	history.release_temporary_bytes()
	history.end_temporary()
	_check(history.memory_bytes() == before and history.undo_label() == "past" and history.redo_label() == "future",
		"release returns exactly the old history and its targets")


func _terrain_record_pending_state() -> void:
	var stack := preload("res://scripts/editor/layer_stack.gd").new()
	stack.layers.assign([stack.sheet("background", Vector2i(4, 4), true), stack.sheet("upper", Vector2i(4, 4))])
	var prior_layer := stack.layers[1]
	stack.groups.editing = prior_layer
	stack.groups.showing = true
	var prior_touch := {3: [4.0, "grass", 0.0]}
	var prior_rect := Rect2i(3, 0, 1, 1)
	stack.touched = prior_touch
	stack.pending_rect = prior_rect
	stack.pending_terrain = true
	stack.begin_terrain_record()
	_check(stack.touched.is_empty() and not stack.pending_rect.has_area() and not stack.pending_terrain
		and stack.groups.showing and is_same(stack.groups.editing, stack.layers[1]) and not is_same(stack.groups.editing, prior_layer),
		"recording isolates pending work and rebinds the shown group to its working layer")
	stack.touched[4] = [6.0, "dirt", 1.0]
	stack.pending_rect = Rect2i(0, 1, 1, 1)
	stack.end_terrain_record(null, Rect2i())
	_check(is_same(stack.touched, prior_touch) and stack.touched.size() == 1 and stack.pending_rect == prior_rect
		and stack.pending_terrain and stack.groups.showing and is_same(stack.groups.editing, prior_layer),
		"ending restores untouched pending layer data, rectangle and group reference")